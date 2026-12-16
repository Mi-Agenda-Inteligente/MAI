mod common;

use api::db::menu::delivered::{DeliveredMenuDbError, list_delivered_menus, set_delivered_menu};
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
async fn delivered_menus_include_status_alias_or_fall_back_to_username() {
    let pool = database().await;
    add_student(&pool, "alice", "alice-user", Some("Alicia")).await;
    add_student(&pool, "bob", "bob-user", None).await;
    add_student(&pool, "carol", "carol-user", Some("")).await;
    add_student(&pool, "dave", "dave-user", Some("David")).await;
    set_delivered_menu(&pool, "alice", true)
        .await
        .expect("alice delivery should be stored");
    set_delivered_menu(&pool, "bob", false)
        .await
        .expect("bob delivery should be stored");

    let menus = list_delivered_menus(&pool, None)
        .await
        .expect("delivered menus should be listed");
    assert_eq!(
        menus
            .iter()
            .map(|menu| (menu.id_alum.as_str(), menu.entregado, menu.alias.as_str()))
            .collect::<Vec<_>>(),
        vec![
            ("alice", Some(true), "Alicia"),
            ("bob", Some(false), "bob-user"),
            ("carol", None, "carol-user"),
            ("dave", None, "David"),
        ]
    );
}

#[tokio::test]
async fn set_delivered_menu_creates_updates_and_validates_student() {
    let pool = database().await;
    add_student(&pool, "student", "student-user", None).await;

    assert!(matches!(
        set_delivered_menu(&pool, "missing", true).await,
        Err(DeliveredMenuDbError::StudentNotFound)
    ));

    set_delivered_menu(&pool, "student", true)
        .await
        .expect("delivery status should be created");
    let menus = list_delivered_menus(&pool, None)
        .await
        .expect("delivered menus should be listed");
    assert_eq!(menus.len(), 1);
    assert_eq!(menus[0].entregado, Some(true));

    set_delivered_menu(&pool, "student", false)
        .await
        .expect("delivery status should be updated");
    let menus = list_delivered_menus(&pool, None)
        .await
        .expect("delivered menus should be listed");
    assert_eq!(menus.len(), 1);
    assert_eq!(menus[0].entregado, Some(false));

    let stored_rows: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM Menu_entregado")
        .fetch_one(&pool)
        .await
        .expect("delivered menu rows should be countable");
    assert_eq!(stored_rows, 1);
}

#[tokio::test]
async fn delivered_menus_can_be_filtered_by_class() {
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
    set_delivered_menu(&pool, "alice", true)
        .await
        .expect("alice delivery should be stored");

    let class_one = list_delivered_menus(&pool, Some(1))
        .await
        .expect("class delivered menus should be listed");
    assert_eq!(
        class_one
            .iter()
            .map(|menu| (menu.id_alum.as_str(), menu.entregado))
            .collect::<Vec<_>>(),
        vec![("alice", Some(true)), ("bob", None)]
    );

    let class_two = list_delivered_menus(&pool, Some(2))
        .await
        .expect("class delivered menus should be listed");
    assert_eq!(
        class_two
            .iter()
            .map(|menu| menu.id_alum.as_str())
            .collect::<Vec<_>>(),
        vec!["carol"]
    );

    assert!(
        list_delivered_menus(&pool, Some(999))
            .await
            .expect("missing class filter should succeed")
            .is_empty()
    );
}
