mod common;

use api::alum::OpcionesAccesibilidad;
use api::db::alum::{
    AlumDbError, assign_student, get_accessibility_options, get_students, is_tutor_of,
    set_accessibility_options,
};
use common::database;

async fn add_tutor(pool: &sqlx::SqlitePool, id: &str, username: &str) {
    sqlx::query("INSERT INTO Usuario (uuid, Usuario, Contrasena) VALUES (?, ?, 'hash')")
        .bind(id)
        .bind(username)
        .execute(pool)
        .await
        .expect("tutor user should be inserted");
    sqlx::query("INSERT INTO Tutor (idTutor, Usuario) VALUES (?, ?)")
        .bind(id)
        .bind(username)
        .execute(pool)
        .await
        .expect("tutor should be inserted");
}

async fn add_student(pool: &sqlx::SqlitePool, id: &str, username: &str) {
    sqlx::query("INSERT INTO Usuario (uuid, Usuario, Contrasena) VALUES (?, ?, 'hash')")
        .bind(id)
        .bind(username)
        .execute(pool)
        .await
        .expect("student user should be inserted");
    sqlx::query("INSERT INTO Alumno (idAlum, Usuario) VALUES (?, ?)")
        .bind(id)
        .bind(username)
        .execute(pool)
        .await
        .expect("student should be inserted");
}

#[tokio::test]
async fn student_assignment_is_idempotent_and_reports_missing_records() {
    let pool = database().await;
    add_tutor(&pool, "tutor", "tutor").await;
    add_student(&pool, "student", "student").await;

    assert!(matches!(
        assign_student(&pool, "missing", "student").await,
        Err(AlumDbError::TutorNotFound)
    ));
    assert!(matches!(
        assign_student(&pool, "tutor", "missing").await,
        Err(AlumDbError::StudentNotFound)
    ));
    assign_student(&pool, "tutor", "student")
        .await
        .expect("assignment should succeed");
    assign_student(&pool, "tutor", "student")
        .await
        .expect("duplicate assignment should be idempotent");

    let assignments: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM Tutoria")
        .fetch_one(&pool)
        .await
        .expect("assignment count should be queryable");
    assert_eq!(assignments, 1);
}

#[tokio::test]
async fn tutor_queries_return_only_assigned_students_in_username_order() {
    let pool = database().await;
    add_tutor(&pool, "tutor", "tutor").await;
    add_student(&pool, "student-b", "b-student").await;
    add_student(&pool, "student-a", "a-student").await;
    add_student(&pool, "unassigned", "unassigned").await;
    sqlx::query("INSERT INTO Clase (idClase, nombre) VALUES (1, 'Primero')")
        .execute(&pool)
        .await
        .expect("class should be inserted");
    sqlx::query("INSERT INTO Clase_Tiene_Alumno (idClase, idAlum) VALUES (1, 'student-a')")
        .execute(&pool)
        .await
        .expect("class relationship should be inserted");
    assign_student(&pool, "tutor", "student-b")
        .await
        .expect("assignment should succeed");
    assign_student(&pool, "tutor", "student-a")
        .await
        .expect("assignment should succeed");

    assert!(
        is_tutor_of(&pool, "tutor", "student-a")
            .await
            .expect("relationship query should succeed")
    );
    assert!(
        !is_tutor_of(&pool, "tutor", "unassigned")
            .await
            .expect("relationship query should succeed")
    );

    let students = get_students(&pool, "tutor")
        .await
        .expect("student query should succeed");
    assert_eq!(students.len(), 2);
    assert_eq!(students[0].username, "a-student");
    assert_eq!(students[0].class.as_deref(), Some("Primero"));
    assert_eq!(students[1].username, "b-student");
    assert_eq!(students[1].class, None);
    assert!(
        get_students(&pool, "missing")
            .await
            .expect("unknown tutor should return an empty list")
            .is_empty()
    );
}

#[tokio::test]
async fn tutor_repository_propagates_schema_errors() {
    let pool = database().await;
    sqlx::query("DROP TABLE Tutoria")
        .execute(&pool)
        .await
        .expect("relationship table should be dropped");
    sqlx::query("DROP TABLE Tutor")
        .execute(&pool)
        .await
        .expect("tutor table should be dropped");

    assert!(matches!(
        get_students(&pool, "tutor").await,
        Err(AlumDbError::Database(_))
    ));
    assert!(matches!(
        assign_student(&pool, "tutor", "student").await,
        Err(AlumDbError::Database(_))
    ));
    assert!(matches!(
        is_tutor_of(&pool, "tutor", "student").await,
        Err(AlumDbError::Database(_))
    ));
}

#[tokio::test]
async fn accessibility_options_crud_and_validation() {
    let pool = database().await;
    add_student(&pool, "student", "student").await;

    // Student without options table entry returns None
    assert_eq!(
        get_accessibility_options(&pool, "student")
            .await
            .expect("query should succeed"),
        None
    );

    // Missing student returns StudentNotFound
    assert!(matches!(
        get_accessibility_options(&pool, "missing").await,
        Err(AlumDbError::StudentNotFound)
    ));
    assert!(matches!(
        set_accessibility_options(&pool, "missing", OpcionesAccesibilidad::default()).await,
        Err(AlumDbError::StudentNotFound)
    ));

    // Set accessibility options
    let custom = OpcionesAccesibilidad {
        independencia: true,
        menos_estimulos: true,
        alumno_pictogramas: true,
        alumno_texto: false,
        contraste_alto: true,
        transiciones_lentas: true,
    };
    set_accessibility_options(&pool, "student", custom)
        .await
        .expect("set options should succeed");

    assert_eq!(
        get_accessibility_options(&pool, "student")
            .await
            .expect("query should succeed"),
        Some(custom)
    );

    // Update options
    let updated = OpcionesAccesibilidad {
        independencia: false,
        menos_estimulos: false,
        alumno_pictogramas: false,
        alumno_texto: true,
        contraste_alto: false,
        transiciones_lentas: false,
    };
    set_accessibility_options(&pool, "student", updated)
        .await
        .expect("update options should succeed");

    assert_eq!(
        get_accessibility_options(&pool, "student")
            .await
            .expect("query should succeed"),
        Some(updated)
    );
}
