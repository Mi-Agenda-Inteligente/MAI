mod common;

use api::db::{
    activity::student_has_activity_type,
    comedor::{StudentMenuDbError, assign_student_menu, list_student_menus},
};
use common::database;

async fn add_student(pool: &sqlx::SqlitePool, id: &str, username: &str, alias: Option<&str>) {
    sqlx::query("INSERT INTO Usuario (uuid, Usuario, Contrasena) VALUES (?, ?, 'hash')")
        .bind(id)
        .bind(username)
        .execute(pool)
        .await
        .expect("student user should be inserted");
    sqlx::query("INSERT INTO Alumno (idAlum, alias, Usuario) VALUES (?, ?, ?)")
        .bind(id)
        .bind(alias)
        .bind(username)
        .execute(pool)
        .await
        .expect("student should be inserted");
}

#[tokio::test]
async fn student_menus_include_alias_or_fall_back_to_username() {
    let pool = database().await;
    add_student(&pool, "alice", "alice-user", Some("Alicia")).await;
    add_student(&pool, "bob", "bob-user", None).await;
    add_student(&pool, "carol", "carol-user", Some("")).await;
    add_student(&pool, "dave", "dave-user", Some("David")).await;
    for (student, menu) in [
        ("alice", "sin gluten"),
        ("bob", "basica"),
        ("carol", "triturada"),
    ] {
        sqlx::query("INSERT INTO Alumno_Menu (idAlum, idMenu) VALUES (?, ?)")
            .bind(student)
            .bind(menu)
            .execute(&pool)
            .await
            .expect("student menu should be inserted");
    }

    let menus = list_student_menus(&pool, None)
        .await
        .expect("student menus should be listed");
    assert_eq!(menus.len(), 4);
    assert_eq!(menus[0].id_alum, "alice");
    assert_eq!(menus[0].id_menu.as_deref(), Some("sin gluten"));
    assert_eq!(menus[0].alias, "Alicia");
    assert_eq!(menus[1].id_alum, "bob");
    assert_eq!(menus[1].id_menu.as_deref(), Some("basica"));
    assert_eq!(menus[1].alias, "bob-user");
    assert_eq!(menus[2].id_alum, "carol");
    assert_eq!(menus[2].id_menu.as_deref(), Some("triturada"));
    assert_eq!(menus[2].alias, "carol-user");
    assert_eq!(menus[3].id_alum, "dave");
    assert_eq!(menus[3].id_menu, None);
    assert_eq!(menus[3].alias, "David");
}

#[tokio::test]
async fn assign_student_menu_creates_updates_and_validates() {
    let pool = database().await;
    add_student(&pool, "student", "student-user", None).await;

    assert!(matches!(
        assign_student_menu(&pool, "missing", "basica").await,
        Err(StudentMenuDbError::StudentNotFound)
    ));
    assert!(matches!(
        assign_student_menu(&pool, "student", "missing").await,
        Err(StudentMenuDbError::MenuTypeNotFound)
    ));

    assign_student_menu(&pool, "student", "basica")
        .await
        .expect("student menu should be assigned");
    let menus = list_student_menus(&pool, None)
        .await
        .expect("student menus should be listed");
    assert_eq!(menus.len(), 1);
    assert_eq!(menus[0].id_menu.as_deref(), Some("basica"));

    assign_student_menu(&pool, "student", "sin gluten")
        .await
        .expect("student menu should be updated");
    let menus = list_student_menus(&pool, None)
        .await
        .expect("student menus should be listed");
    assert_eq!(menus.len(), 1);
    assert_eq!(menus[0].id_menu.as_deref(), Some("sin gluten"));
}

#[tokio::test]
async fn comedor_activity_check_only_matches_assigned_comedor_activities() {
    let pool = database().await;
    add_student(&pool, "student", "student-user", None).await;
    add_student(&pool, "other", "other-user", None).await;

    assert!(
        !student_has_activity_type(&pool, "student", "comedor")
            .await
            .expect("check should succeed")
    );

    let personal = sqlx::query(
        "INSERT INTO Actividad (idTipo, FechaInicio, FechaFin)
         VALUES ('personal', '2026-12-01T10:00:00', '2026-12-01T11:00:00')",
    )
    .execute(&pool)
    .await
    .expect("activity should be inserted")
    .last_insert_rowid();
    sqlx::query(
        "INSERT INTO Alumno_Completa_Actividad (idAlum, idActividad, completa)
         VALUES ('student', ?, FALSE)",
    )
    .bind(personal)
    .execute(&pool)
    .await
    .expect("activity link should be inserted");
    assert!(
        !student_has_activity_type(&pool, "student", "comedor")
            .await
            .expect("check should succeed")
    );

    let comedor = sqlx::query(
        "INSERT INTO Actividad (idTipo, FechaInicio, FechaFin)
         VALUES ('comedor', '2026-12-02T10:00:00', '2026-12-02T11:00:00')",
    )
    .execute(&pool)
    .await
    .expect("activity should be inserted")
    .last_insert_rowid();
    sqlx::query(
        "INSERT INTO Alumno_Completa_Actividad (idAlum, idActividad, completa)
         VALUES ('other', ?, FALSE)",
    )
    .bind(comedor)
    .execute(&pool)
    .await
    .expect("activity link should be inserted");
    assert!(
        !student_has_activity_type(&pool, "student", "comedor")
            .await
            .expect("check should succeed")
    );

    sqlx::query(
        "INSERT INTO Alumno_Completa_Actividad (idAlum, idActividad, completa)
         VALUES ('student', ?, FALSE)",
    )
    .bind(comedor)
    .execute(&pool)
    .await
    .expect("activity link should be inserted");
    assert!(
        student_has_activity_type(&pool, "student", "comedor")
            .await
            .expect("check should succeed")
    );
}

#[tokio::test]
async fn menu_activity_check_only_matches_assigned_menu_activities() {
    let pool = database().await;
    add_student(&pool, "student", "student-user", None).await;
    add_student(&pool, "other", "other-user", None).await;

    assert!(
        !student_has_activity_type(&pool, "student", "menu")
            .await
            .expect("check should succeed")
    );

    for (activity_type, assigned_to) in [("comedor", "student"), ("menu", "other")] {
        let activity = sqlx::query(
            "INSERT INTO Actividad (idTipo, FechaInicio, FechaFin)
             VALUES (?, '2026-12-01T10:00:00', '2026-12-01T11:00:00')",
        )
        .bind(activity_type)
        .execute(&pool)
        .await
        .expect("activity should be inserted")
        .last_insert_rowid();
        sqlx::query(
            "INSERT INTO Alumno_Completa_Actividad (idAlum, idActividad, completa)
             VALUES (?, ?, FALSE)",
        )
        .bind(assigned_to)
        .bind(activity)
        .execute(&pool)
        .await
        .expect("activity link should be inserted");
        assert!(
            !student_has_activity_type(&pool, "student", "menu")
                .await
                .expect("check should succeed")
        );
    }

    let menu = sqlx::query(
        "INSERT INTO Actividad (idTipo, FechaInicio, FechaFin)
         VALUES ('menu', '2026-12-02T10:00:00', '2026-12-02T11:00:00')",
    )
    .execute(&pool)
    .await
    .expect("activity should be inserted")
    .last_insert_rowid();
    sqlx::query(
        "INSERT INTO Alumno_Completa_Actividad (idAlum, idActividad, completa)
         VALUES ('student', ?, FALSE)",
    )
    .bind(menu)
    .execute(&pool)
    .await
    .expect("activity link should be inserted");
    assert!(
        student_has_activity_type(&pool, "student", "menu")
            .await
            .expect("check should succeed")
    );
    assert!(
        student_has_activity_type(&pool, "student", "comedor")
            .await
            .expect("check should succeed")
    );
}

#[tokio::test]
async fn student_menus_can_be_filtered_by_class() {
    let pool = database().await;
    add_student(&pool, "alice", "alice-user", None).await;
    add_student(&pool, "bob", "bob-user", None).await;
    add_student(&pool, "carol", "carol-user", None).await;
    for (class_id, name) in [(1, "Clase 1"), (2, "Clase 2")] {
        sqlx::query("INSERT INTO Clase (idClase, nombre) VALUES (?, ?)")
            .bind(class_id)
            .bind(name)
            .execute(&pool)
            .await
            .expect("class should exist");
    }
    for (class_id, student_id) in [(1, "alice"), (1, "bob"), (2, "carol")] {
        sqlx::query("INSERT INTO Clase_Tiene_Alumno (idClase, idAlum) VALUES (?, ?)")
            .bind(class_id)
            .bind(student_id)
            .execute(&pool)
            .await
            .expect("class membership should be inserted");
    }
    sqlx::query("INSERT INTO Alumno_Menu (idAlum, idMenu) VALUES ('alice', 'basica')")
        .execute(&pool)
        .await
        .expect("student menu should be inserted");

    let class_one = list_student_menus(&pool, Some(1))
        .await
        .expect("class menus should be listed");
    assert_eq!(
        class_one
            .iter()
            .map(|menu| (menu.id_alum.as_str(), menu.id_menu.as_deref()))
            .collect::<Vec<_>>(),
        vec![("alice", Some("basica")), ("bob", None)]
    );

    let class_two = list_student_menus(&pool, Some(2))
        .await
        .expect("class menus should be listed");
    assert_eq!(
        class_two
            .iter()
            .map(|menu| menu.id_alum.as_str())
            .collect::<Vec<_>>(),
        vec!["carol"]
    );

    assert!(
        list_student_menus(&pool, Some(999))
            .await
            .expect("missing class filter should succeed")
            .is_empty()
    );
}
