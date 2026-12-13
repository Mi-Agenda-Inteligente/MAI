mod common;

use api::db::activity::types::{
    ActivityTypeDbError, create_activity_type, delete_activity_type, get_activity_type,
    list_activity_types, rename_activity_type,
};
use common::database;

#[tokio::test]
async fn activity_types_support_crud_and_duplicate_checks() {
    let pool = database().await;

    let initial = list_activity_types(&pool)
        .await
        .expect("seeded activity types should be listed");
    assert!(
        initial
            .iter()
            .any(|activity_type| activity_type.id == "personal")
    );

    assert_eq!(
        get_activity_type(&pool, "personal")
            .await
            .expect("activity type should be queryable")
            .expect("seeded activity type should exist")
            .id,
        "personal"
    );
    assert!(
        get_activity_type(&pool, "missing")
            .await
            .expect("missing activity type query should succeed")
            .is_none()
    );

    let created = create_activity_type(&pool, "excursion")
        .await
        .expect("activity type should be created");
    assert_eq!(created.id, "excursion");
    assert!(matches!(
        create_activity_type(&pool, "excursion").await,
        Err(ActivityTypeDbError::AlreadyExists)
    ));

    rename_activity_type(&pool, "excursion", "salida")
        .await
        .expect("activity type should be renamed");
    assert!(
        get_activity_type(&pool, "excursion")
            .await
            .expect("old activity type query should succeed")
            .is_none()
    );
    assert_eq!(
        get_activity_type(&pool, "salida")
            .await
            .expect("new activity type query should succeed")
            .expect("renamed activity type should exist")
            .id,
        "salida"
    );

    delete_activity_type(&pool, "salida")
        .await
        .expect("unused activity type should be deleted");
    assert!(
        get_activity_type(&pool, "salida")
            .await
            .expect("deleted activity type query should succeed")
            .is_none()
    );
    assert!(matches!(
        delete_activity_type(&pool, "salida").await,
        Err(ActivityTypeDbError::NotFound)
    ));
}

#[tokio::test]
async fn renaming_an_activity_type_keeps_activity_references() {
    let pool = database().await;
    sqlx::query(
        "INSERT INTO Actividad (idTipo, FechaInicio, FechaFin)
         VALUES ('personal', '2026-01-01T10:00:00', '2026-01-01T11:00:00')",
    )
    .execute(&pool)
    .await
    .expect("activity should be inserted");

    rename_activity_type(&pool, "personal", "personalizado")
        .await
        .expect("in-use activity type should be renamed");

    let activity_type: String = sqlx::query_scalar("SELECT idTipo FROM Actividad")
        .fetch_one(&pool)
        .await
        .expect("activity should be queryable");
    assert_eq!(activity_type, "personalizado");
    assert!(
        get_activity_type(&pool, "personal")
            .await
            .expect("old activity type query should succeed")
            .is_none()
    );
}

#[tokio::test]
async fn activity_type_renames_and_deletions_validate_their_target() {
    let pool = database().await;

    assert!(matches!(
        rename_activity_type(&pool, "missing", "otro").await,
        Err(ActivityTypeDbError::NotFound)
    ));
    assert!(matches!(
        rename_activity_type(&pool, "personal", "comedor").await,
        Err(ActivityTypeDbError::AlreadyExists)
    ));
    rename_activity_type(&pool, "personal", "personal")
        .await
        .expect("renaming to the same identifier should be a no-op");

    sqlx::query(
        "INSERT INTO Actividad (idTipo, FechaInicio, FechaFin)
         VALUES ('personal', '2026-01-01T10:00:00', '2026-01-01T11:00:00')",
    )
    .execute(&pool)
    .await
    .expect("activity should be inserted");
    assert!(matches!(
        delete_activity_type(&pool, "personal").await,
        Err(ActivityTypeDbError::InUse)
    ));
}
