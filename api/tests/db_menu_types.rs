mod common;

use api::db::comedor::types::{
    MenuTypeDbError, create_menu_type, delete_menu_type, get_menu_type, list_menu_types,
    rename_menu_type,
};
use common::database;

async fn add_student(pool: &sqlx::SqlitePool, id: &str) {
    sqlx::query("INSERT INTO Usuario (uuid, Usuario, Contrasena) VALUES (?, ?, 'hash')")
        .bind(id)
        .bind(id)
        .execute(pool)
        .await
        .expect("student user should be inserted");
    sqlx::query("INSERT INTO Alumno (idAlum, Usuario) VALUES (?, ?)")
        .bind(id)
        .bind(id)
        .execute(pool)
        .await
        .expect("student should be inserted");
}

#[tokio::test]
async fn menu_types_support_crud_and_duplicate_checks() {
    let pool = database().await;

    let initial = list_menu_types(&pool)
        .await
        .expect("seeded menu types should be listed");
    assert!(initial.iter().any(|menu_type| menu_type.id == "basica"));

    assert_eq!(
        get_menu_type(&pool, "basica")
            .await
            .expect("menu type should be queryable")
            .expect("seeded menu type should exist")
            .id,
        "basica"
    );
    assert!(
        get_menu_type(&pool, "missing")
            .await
            .expect("missing menu type query should succeed")
            .is_none()
    );

    let created = create_menu_type(&pool, "vegetariana")
        .await
        .expect("menu type should be created");
    assert_eq!(created.id, "vegetariana");
    assert!(matches!(
        create_menu_type(&pool, "vegetariana").await,
        Err(MenuTypeDbError::AlreadyExists)
    ));

    rename_menu_type(&pool, "vegetariana", "vegana")
        .await
        .expect("menu type should be renamed");
    assert!(
        get_menu_type(&pool, "vegetariana")
            .await
            .expect("old menu type query should succeed")
            .is_none()
    );
    assert_eq!(
        get_menu_type(&pool, "vegana")
            .await
            .expect("new menu type query should succeed")
            .expect("renamed menu type should exist")
            .id,
        "vegana"
    );

    delete_menu_type(&pool, "vegana")
        .await
        .expect("unused menu type should be deleted");
    assert!(
        get_menu_type(&pool, "vegana")
            .await
            .expect("deleted menu type query should succeed")
            .is_none()
    );
    assert!(matches!(
        delete_menu_type(&pool, "vegana").await,
        Err(MenuTypeDbError::NotFound)
    ));
}

#[tokio::test]
async fn renaming_a_menu_type_keeps_student_references() {
    let pool = database().await;
    add_student(&pool, "student").await;
    sqlx::query("INSERT INTO Alumno_Menu (idAlum, idMenu) VALUES ('student', 'basica')")
        .execute(&pool)
        .await
        .expect("student menu should be inserted");

    rename_menu_type(&pool, "basica", "basica especial")
        .await
        .expect("in-use menu type should be renamed");

    let menu_type: String = sqlx::query_scalar("SELECT idMenu FROM Alumno_Menu")
        .fetch_one(&pool)
        .await
        .expect("student menu should be queryable");
    assert_eq!(menu_type, "basica especial");
    assert!(
        get_menu_type(&pool, "basica")
            .await
            .expect("old menu type query should succeed")
            .is_none()
    );
}

#[tokio::test]
async fn menu_type_renames_and_deletions_validate_their_target() {
    let pool = database().await;

    assert!(matches!(
        rename_menu_type(&pool, "missing", "otro").await,
        Err(MenuTypeDbError::NotFound)
    ));
    assert!(matches!(
        rename_menu_type(&pool, "basica", "triturada").await,
        Err(MenuTypeDbError::AlreadyExists)
    ));
    rename_menu_type(&pool, "basica", "basica")
        .await
        .expect("renaming to the same identifier should be a no-op");

    add_student(&pool, "student").await;
    sqlx::query("INSERT INTO Alumno_Menu (idAlum, idMenu) VALUES ('student', 'basica')")
        .execute(&pool)
        .await
        .expect("student menu should be inserted");
    assert!(matches!(
        delete_menu_type(&pool, "basica").await,
        Err(MenuTypeDbError::InUse)
    ));
}
