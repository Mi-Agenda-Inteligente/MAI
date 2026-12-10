mod common;

use api::{
    auth::UserRole,
    db::auth::has_role,
    db::users::{
        AdminDbError, DeleteUserError, UpdateRoleError, create_user, delete_user, get_user,
        get_users, update_password, update_role, update_user,
    },
};
use common::database;

async fn insert_user(pool: &sqlx::SqlitePool, id: &str, username: &str) {
    sqlx::query("INSERT INTO Usuario (uuid, Usuario, Contrasena) VALUES (?, ?, ?)")
        .bind(id)
        .bind(username)
        .bind("stored-hash")
        .execute(pool)
        .await
        .expect("user should be inserted");
}

#[tokio::test]
async fn create_user_inserts_each_role_and_optional_tutor_relationship() {
    let pool = database().await;
    create_user(
        &pool,
        "teacher",
        "hash",
        None,
        UserRole::Profesor,
        None,
        None,
    )
    .await
    .expect("teacher should be created");
    let teacher_id: String =
        sqlx::query_scalar("SELECT uuid FROM Usuario WHERE Usuario = 'teacher'")
            .fetch_one(&pool)
            .await
            .expect("teacher id should be queryable");
    create_user(
        &pool,
        "student",
        "hash",
        Some(vec![1, 2, 3]),
        UserRole::Alumno,
        Some(&teacher_id),
        None,
    )
    .await
    .expect("student should be created");
    for (username, role) in [("family", UserRole::Familiar), ("admin", UserRole::Admin)] {
        create_user(&pool, username, "hash", None, role, None, None)
            .await
            .expect("user should be created");
    }

    let role_counts: (i64, i64, i64, i64, i64) = sqlx::query_as(
        "SELECT
            (SELECT COUNT(*) FROM Usuario),
            (SELECT COUNT(*) FROM Alumno),
            (SELECT COUNT(*) FROM Profesor),
            (SELECT COUNT(*) FROM Familiar),
            (SELECT COUNT(*) FROM Administrador)",
    )
    .fetch_one(&pool)
    .await
    .expect("role counts should be queryable");
    assert_eq!(role_counts, (4, 1, 1, 1, 1));
    let tutored_students: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM Tutoria")
        .fetch_one(&pool)
        .await
        .expect("tutoria should be queryable");
    assert_eq!(tutored_students, 1);
    let users = get_users(&pool, None, None)
        .await
        .expect("all roles should map to user records");
    let roles = users
        .into_iter()
        .map(|user| (user.username, user.role))
        .collect::<std::collections::HashMap<_, _>>();
    for (username, role) in [
        ("admin", UserRole::Admin),
        ("teacher", UserRole::Profesor),
        ("family", UserRole::Familiar),
        ("student", UserRole::Alumno),
    ] {
        assert_eq!(
            roles.get(username).map(ToString::to_string),
            Some(role.to_string())
        );
    }
}

#[tokio::test]
async fn duplicate_create_rolls_back_without_orphan_role_records() {
    let pool = database().await;
    create_user(&pool, "same", "hash", None, UserRole::Admin, None, None)
        .await
        .expect("initial user should be created");
    let error = create_user(&pool, "same", "hash", None, UserRole::Alumno, None, None)
        .await
        .expect_err("duplicate name should fail");
    assert!(matches!(
        error,
        AdminDbError::Database(sqlx::Error::Database(ref error)) if error.is_unique_violation()
    ));

    let counts: (i64, i64, i64) = sqlx::query_as(
        "SELECT (SELECT COUNT(*) FROM Usuario),
                (SELECT COUNT(*) FROM Alumno),
                (SELECT COUNT(*) FROM Tutor)",
    )
    .fetch_one(&pool)
    .await
    .expect("record counts should be queryable");
    assert_eq!(counts, (1, 0, 1));
}

#[tokio::test]
async fn user_queries_filter_by_partial_name_and_role_and_report_unknown_roles() {
    let pool = database().await;
    create_user(
        &pool,
        "student-one",
        "hash",
        None,
        UserRole::Alumno,
        None,
        None,
    )
    .await
    .expect("student should be created");
    create_user(
        &pool,
        "teacher-one",
        "hash",
        None,
        UserRole::Profesor,
        None,
        None,
    )
    .await
    .expect("teacher should be created");
    let students = get_users(&pool, Some("dent"), Some(UserRole::Alumno))
        .await
        .expect("filters should succeed");
    assert_eq!(students.len(), 1);
    assert_eq!(students[0].username, "student-one");
    assert!(matches!(students[0].role, UserRole::Alumno));
    assert!(
        get_users(&pool, Some("absent"), None)
            .await
            .expect("no-match query should succeed")
            .is_empty()
    );

    insert_user(&pool, "roleless", "roleless").await;
    assert!(matches!(
        get_users(&pool, None, None).await,
        Err(AdminDbError::UnknownRole { user_id }) if user_id == "roleless"
    ));
    assert!(matches!(
        get_user(&pool, "roleless").await,
        Err(AdminDbError::UnknownRole { user_id }) if user_id == "roleless"
    ));
    assert!(
        get_user(&pool, "missing")
            .await
            .expect("unknown id query should succeed")
            .is_none()
    );
}

#[tokio::test]
async fn get_user_returns_photo_and_multiple_classes_for_student() {
    let pool = database().await;
    insert_user(&pool, "student", "student").await;
    sqlx::query("INSERT INTO Alumno (idAlum, Usuario) VALUES ('student', 'student')")
        .execute(&pool)
        .await
        .expect("student role should be inserted");
    sqlx::query("UPDATE Usuario SET foto = ? WHERE uuid = 'student'")
        .bind(vec![1_u8, 2, 3])
        .execute(&pool)
        .await
        .expect("photo should be stored");
    sqlx::query("INSERT INTO Clase (idClase, nombre) VALUES (1, 'Primero')")
        .execute(&pool)
        .await
        .expect("class should be inserted");
    sqlx::query("INSERT INTO Clase (idClase, nombre) VALUES (2, 'Segundo')")
        .execute(&pool)
        .await
        .expect("second class should be inserted");
    sqlx::query("INSERT INTO Clase_Tiene_Alumno (idClase, idAlum) VALUES (1, 'student')")
        .execute(&pool)
        .await
        .expect("student class should be inserted");
    sqlx::query("INSERT INTO Clase_Tiene_Alumno (idClase, idAlum) VALUES (2, 'student')")
        .execute(&pool)
        .await
        .expect("second student class should be inserted");

    let user = get_user(&pool, "student")
        .await
        .expect("user query should succeed")
        .expect("user should exist");
    assert_eq!(user.foto, Some(vec![1, 2, 3]));
    assert_eq!(user.classes, vec!["Primero", "Segundo"]);
}

#[tokio::test]
async fn update_user_and_password_persist_changes_without_changing_classes() {
    let pool = database().await;
    insert_user(&pool, "student", "student").await;
    sqlx::query("INSERT INTO Alumno (idAlum, Usuario) VALUES ('student', 'student')")
        .execute(&pool)
        .await
        .expect("student role should be inserted");
    sqlx::query("INSERT INTO Clase (idClase, nombre) VALUES (1, 'Primero')")
        .execute(&pool)
        .await
        .expect("class should be inserted");
    sqlx::query("INSERT INTO Clase (idClase, nombre) VALUES (2, 'Segundo')")
        .execute(&pool)
        .await
        .expect("class should be inserted");
    sqlx::query("INSERT INTO Clase_Tiene_Alumno (idClase, idAlum) VALUES (1, 'student')")
        .execute(&pool)
        .await
        .expect("student class should be inserted");
    update_user(
        &pool,
        "student",
        Some("renamed"),
        Some(&[9, 8, 7]),
        None,
        UserRole::Alumno,
    )
    .await
    .expect("valid update should succeed");

    let user = get_user(&pool, "student")
        .await
        .expect("user query should succeed")
        .expect("user should exist");
    assert_eq!(user.username, "renamed");
    assert_eq!(user.foto, Some(vec![9, 8, 7]));
    assert_eq!(user.classes, vec!["Primero"]);
    let relation_username: String =
        sqlx::query_scalar("SELECT Usuario FROM Alumno WHERE idAlum = 'student'")
            .fetch_one(&pool)
            .await
            .expect("role username should be updated");
    assert_eq!(relation_username, "renamed");

    update_password(&pool, "student", "new-hash")
        .await
        .expect("password update should succeed");
    let password: String =
        sqlx::query_scalar("SELECT Contrasena FROM Usuario WHERE uuid = 'student'")
            .fetch_one(&pool)
            .await
            .expect("password should be queryable");
    assert_eq!(password, "new-hash");
}

#[tokio::test]
async fn role_change_handles_missing_user_last_admin_and_transitions() {
    let pool = database().await;
    create_user(
        &pool,
        "sole-admin",
        "hash",
        None,
        UserRole::Admin,
        None,
        None,
    )
    .await
    .expect("admin should be created");
    let admin_id: String =
        sqlx::query_scalar("SELECT uuid FROM Usuario WHERE Usuario = 'sole-admin'")
            .fetch_one(&pool)
            .await
            .expect("admin id should be queryable");

    assert!(matches!(
        update_role(&pool, "missing", UserRole::Profesor).await,
        Err(UpdateRoleError::UserNotFound)
    ));
    assert!(matches!(
        update_role(&pool, &admin_id, UserRole::Familiar).await,
        Err(UpdateRoleError::LastAdministrator)
    ));
    assert!(
        has_role(&pool, &admin_id, UserRole::Admin)
            .await
            .expect("role query should succeed")
    );

    create_user(&pool, "student", "hash", None, UserRole::Alumno, None, None)
        .await
        .expect("student should be created");
    let student_id: String =
        sqlx::query_scalar("SELECT uuid FROM Usuario WHERE Usuario = 'student'")
            .fetch_one(&pool)
            .await
            .expect("student id should be queryable");
    update_role(&pool, &student_id, UserRole::Profesor)
        .await
        .expect("promotion should succeed");
    assert!(
        has_role(&pool, &student_id, UserRole::Profesor)
            .await
            .expect("role query should succeed")
    );
    assert!(
        !has_role(&pool, &student_id, UserRole::Alumno)
            .await
            .expect("role query should succeed")
    );
    update_role(&pool, &student_id, UserRole::Familiar)
        .await
        .expect("role transition should succeed");
    assert!(
        has_role(&pool, &student_id, UserRole::Familiar)
            .await
            .expect("role query should succeed")
    );
    update_role(&pool, &student_id, UserRole::Admin)
        .await
        .expect("second administrator should be allowed");
    update_role(&pool, &student_id, UserRole::Alumno)
        .await
        .expect("non-last administrator should be demotable");
    assert!(
        has_role(&pool, &student_id, UserRole::Alumno)
            .await
            .expect("role query should succeed")
    );
}

#[tokio::test]
async fn user_repository_methods_propagate_schema_errors() {
    let pool = database().await;
    sqlx::query("DROP TABLE Usuario")
        .execute(&pool)
        .await
        .expect("user table should be dropped");

    assert!(matches!(
        create_user(&pool, "name", "hash", None, UserRole::Alumno, None, None).await,
        Err(AdminDbError::Database(_))
    ));
    assert!(matches!(
        get_users(&pool, None, None).await,
        Err(AdminDbError::Database(_))
    ));
    assert!(matches!(
        get_user(&pool, "id").await,
        Err(AdminDbError::Database(_))
    ));
    assert!(matches!(
        update_user(&pool, "id", Some("new-name"), None, None, UserRole::Alumno).await,
        Err(AdminDbError::Database(_))
    ));
    assert!(matches!(
        update_password(&pool, "id", "hash").await,
        Err(AdminDbError::Database(_))
    ));
    assert!(matches!(
        update_role(&pool, "id", UserRole::Profesor).await,
        Err(UpdateRoleError::Database(_))
    ));
    assert!(matches!(
        delete_user(&pool, "id").await,
        Err(DeleteUserError::Database(_))
    ));
}

#[tokio::test]
async fn delete_user_removes_account_role_links_plans_and_keeps_activities() {
    let pool = database().await;
    create_user(&pool, "admin", "hash", None, UserRole::Admin, None, None)
        .await
        .expect("admin should be created");
    create_user(
        &pool,
        "teacher",
        "hash",
        None,
        UserRole::Profesor,
        None,
        None,
    )
    .await
    .expect("teacher should be created");
    let teacher_id: String =
        sqlx::query_scalar("SELECT uuid FROM Usuario WHERE Usuario = 'teacher'")
            .fetch_one(&pool)
            .await
            .expect("teacher id should be queryable");
    create_user(
        &pool,
        "student",
        "hash",
        None,
        UserRole::Alumno,
        Some(&teacher_id),
        None,
    )
    .await
    .expect("student should be created");
    let student_id: String =
        sqlx::query_scalar("SELECT uuid FROM Usuario WHERE Usuario = 'student'")
            .fetch_one(&pool)
            .await
            .expect("student id should be queryable");

    sqlx::query("INSERT INTO Clase (idClase, nombre) VALUES (1, 'Primero')")
        .execute(&pool)
        .await
        .expect("class should be inserted");
    sqlx::query("INSERT INTO Clase_Tiene_Alumno (idClase, idAlum) VALUES (1, ?)")
        .bind(&student_id)
        .execute(&pool)
        .await
        .expect("student class should be inserted");
    let activity_id: i64 = sqlx::query_scalar(
        "INSERT INTO Actividad (FechaInicio, FechaFin)
         VALUES ('2026-11-03T10:00:00', '2026-11-03T11:00:00')
         RETURNING idActividad",
    )
    .fetch_one(&pool)
    .await
    .expect("activity should be inserted");
    sqlx::query(
        "INSERT INTO Alumno_Completa_Actividad (idAlum, idActividad, completa)
         VALUES (?, ?, FALSE)",
    )
    .bind(&student_id)
    .bind(activity_id)
    .execute(&pool)
    .await
    .expect("completion should be inserted");
    let plan_id: i64 = sqlx::query_scalar(
        "INSERT INTO PlanB (descripcion, idTutor, Nombre)
         VALUES ('plan', ?, 'Plan del tutor')
         RETURNING idPlan",
    )
    .bind(&teacher_id)
    .fetch_one(&pool)
    .await
    .expect("plan should be inserted");
    sqlx::query("UPDATE Actividad SET idPlan = ? WHERE idActividad = ?")
        .bind(plan_id)
        .bind(activity_id)
        .execute(&pool)
        .await
        .expect("activity should reference the plan");

    delete_user(&pool, &student_id)
        .await
        .expect("student should be deleted");
    assert_eq!(
        sqlx::query_scalar::<_, i64>("SELECT COUNT(*) FROM Usuario WHERE uuid = ?")
            .bind(&student_id)
            .fetch_one(&pool)
            .await
            .expect("users should be queryable"),
        0
    );
    assert_eq!(
        sqlx::query_scalar::<_, i64>("SELECT COUNT(*) FROM Alumno WHERE idAlum = ?")
            .bind(&student_id)
            .fetch_one(&pool)
            .await
            .expect("students should be queryable"),
        0
    );
    assert_eq!(
        sqlx::query_scalar::<_, i64>(
            "SELECT COUNT(*) FROM Alumno_Completa_Actividad WHERE idAlum = ?"
        )
        .bind(&student_id)
        .fetch_one(&pool)
        .await
        .expect("completion links should be queryable"),
        0
    );

    delete_user(&pool, &teacher_id)
        .await
        .expect("teacher should be deleted");
    assert_eq!(
        sqlx::query_scalar::<_, i64>("SELECT COUNT(*) FROM Tutor WHERE idTutor = ?")
            .bind(&teacher_id)
            .fetch_one(&pool)
            .await
            .expect("tutors should be queryable"),
        0
    );
    assert_eq!(
        sqlx::query_scalar::<_, i64>("SELECT COUNT(*) FROM PlanB WHERE idPlan = ?")
            .bind(plan_id)
            .fetch_one(&pool)
            .await
            .expect("plans should be queryable"),
        0
    );
    let activity_plan: Option<i64> =
        sqlx::query_scalar("SELECT idPlan FROM Actividad WHERE idActividad = ?")
            .bind(activity_id)
            .fetch_one(&pool)
            .await
            .expect("activity should still exist");
    assert_eq!(activity_plan, None, "the activity is kept without a plan");
}

#[tokio::test]
async fn delete_user_reports_missing_users_and_protects_the_last_admin() {
    let pool = database().await;
    assert!(matches!(
        delete_user(&pool, "missing").await,
        Err(DeleteUserError::UserNotFound)
    ));

    create_user(
        &pool,
        "sole-admin",
        "hash",
        None,
        UserRole::Admin,
        None,
        None,
    )
    .await
    .expect("admin should be created");
    let admin_id: String =
        sqlx::query_scalar("SELECT uuid FROM Usuario WHERE Usuario = 'sole-admin'")
            .fetch_one(&pool)
            .await
            .expect("admin id should be queryable");
    assert!(matches!(
        delete_user(&pool, &admin_id).await,
        Err(DeleteUserError::LastAdministrator)
    ));
    assert!(
        get_user(&pool, &admin_id)
            .await
            .expect("user query should succeed")
            .is_some()
    );

    create_user(
        &pool,
        "other-admin",
        "hash",
        None,
        UserRole::Admin,
        None,
        None,
    )
    .await
    .expect("second admin should be created");
    delete_user(&pool, &admin_id)
        .await
        .expect("a non-last admin can be deleted");
    assert!(
        get_user(&pool, &admin_id)
            .await
            .expect("user query should succeed")
            .is_none()
    );
}

#[tokio::test]
async fn student_accessibility_options_defaults_and_updates_in_db() {
    let pool = database().await;

    // Default trait implementation check
    let default_options = api::alum::OpcionesAccesibilidad::default();
    assert!(!default_options.independencia);

    // Creating student with None options uses default
    create_user(
        &pool,
        "default-student",
        "hash",
        None,
        UserRole::Alumno,
        None,
        None,
    )
    .await
    .expect("student should be created");
    let student_id: String =
        sqlx::query_scalar("SELECT uuid FROM Usuario WHERE Usuario = 'default-student'")
            .fetch_one(&pool)
            .await
            .expect("id query should succeed");

    let detail = get_user(&pool, &student_id)
        .await
        .expect("get user should succeed")
        .expect("user should exist");
    assert_eq!(
        detail.opciones_accesibilidad,
        Some(api::alum::OpcionesAccesibilidad {
            independencia: false,
            ..Default::default()
        })
    );

    // Creating student with explicit options
    create_user(
        &pool,
        "custom-student",
        "hash",
        None,
        UserRole::Alumno,
        None,
        Some(api::alum::OpcionesAccesibilidad {
            independencia: true,
            ..Default::default()
        }),
    )
    .await
    .expect("custom student should be created");
    let custom_id: String =
        sqlx::query_scalar("SELECT uuid FROM Usuario WHERE Usuario = 'custom-student'")
            .fetch_one(&pool)
            .await
            .expect("id query should succeed");

    let detail_custom = get_user(&pool, &custom_id)
        .await
        .expect("get user should succeed")
        .expect("user should exist");
    assert_eq!(
        detail_custom.opciones_accesibilidad,
        Some(api::alum::OpcionesAccesibilidad {
            independencia: true,
            ..Default::default()
        })
    );

    // Modifying student with None preserves existing options
    update_user(
        &pool,
        &custom_id,
        Some("custom-renamed"),
        None,
        None,
        UserRole::Alumno,
    )
    .await
    .expect("update should succeed");

    let preserved = get_user(&pool, &custom_id)
        .await
        .expect("get user should succeed")
        .expect("user should exist");
    assert_eq!(
        preserved.opciones_accesibilidad,
        Some(api::alum::OpcionesAccesibilidad {
            independencia: true,
            ..Default::default()
        })
    );

    // Modifying student with Some updates options
    update_user(
        &pool,
        &custom_id,
        None,
        None,
        Some(api::alum::OpcionesAccesibilidad {
            independencia: false,
            ..Default::default()
        }),
        UserRole::Alumno,
    )
    .await
    .expect("update should succeed");

    let updated = get_user(&pool, &custom_id)
        .await
        .expect("get user should succeed")
        .expect("user should exist");
    assert_eq!(
        updated.opciones_accesibilidad,
        Some(api::alum::OpcionesAccesibilidad {
            independencia: false,
            ..Default::default()
        })
    );
}
