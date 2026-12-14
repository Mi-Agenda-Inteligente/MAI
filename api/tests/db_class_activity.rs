mod common;

use api::{
    alum::activities::ActivityRequest,
    db::activity::{
        ActivityDbError, create, create_for_class, delete_for_class, get, get_for_class,
        list_for_class, update_for_class,
    },
};
use common::database;
use time::{Duration, PlainDateTime, macros::datetime};

async fn add_class(pool: &sqlx::SqlitePool, id: i64, nombre: &str) {
    sqlx::query("INSERT INTO Clase (idClase, nombre) VALUES (?, ?)")
        .bind(id)
        .bind(nombre)
        .execute(pool)
        .await
        .expect("class should be inserted");
}

fn activity(fecha_inicio: PlainDateTime, descripcion: Option<&str>) -> ActivityRequest {
    ActivityRequest {
        tipo: None,
        fecha_inicio,
        fecha_fin: fecha_inicio + Duration::hours(1),
        descripcion: descripcion.map(str::to_owned),
        planb_id: None,
        pictogramas: vec![],
    }
}

#[tokio::test]
async fn class_activity_crud_is_associated_with_the_class() {
    let pool = database().await;
    add_class(&pool, 1, "Primero").await;
    add_class(&pool, 2, "Segundo").await;

    let created = create_for_class(
        &pool,
        1,
        &activity(datetime!(2026-11-02 10:00), Some("clase")),
    )
    .await
    .expect("class activity should be created");
    assert!(!created.completa);
    assert_eq!(created.tipo.as_deref(), Some("personal"));

    let links: Vec<(i64, i64)> =
        sqlx::query_as("SELECT idClase, idActividad FROM Clase_Tiene_Actividad")
            .fetch_all(&pool)
            .await
            .expect("class activity link should be stored");
    assert_eq!(links, vec![(1, created.id)]);

    let listed = list_for_class(&pool, 1, None, None)
        .await
        .expect("class activity list should succeed");
    assert_eq!(listed.len(), 1);
    assert_eq!(listed[0].id, created.id);
    assert_eq!(listed[0].descripcion.as_deref(), Some("clase"));
    assert!(
        list_for_class(&pool, 2, None, None)
            .await
            .expect("other class activity list should succeed")
            .is_empty()
    );

    let fetched = get_for_class(&pool, 1, created.id)
        .await
        .expect("class activity should be queryable");
    assert_eq!(fetched.fecha_inicio, datetime!(2026-11-02 10:00));

    let updated = update_for_class(
        &pool,
        1,
        created.id,
        &activity(datetime!(2026-11-03 10:00), Some("actualizada")),
    )
    .await
    .expect("class activity should be updated");
    assert_eq!(updated.fecha_inicio, datetime!(2026-11-03 10:00));
    assert_eq!(updated.descripcion.as_deref(), Some("actualizada"));

    delete_for_class(&pool, 1, created.id)
        .await
        .expect("class activity should be deleted");
    assert!(matches!(
        get_for_class(&pool, 1, created.id).await,
        Err(ActivityDbError::ActivityNotFound)
    ));
    let activities: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM Actividad")
        .fetch_one(&pool)
        .await
        .expect("activity count should be available");
    assert_eq!(activities, 0);
}

#[tokio::test]
async fn deleting_a_class_link_keeps_the_activity_assigned_to_a_student() {
    let pool = database().await;
    add_class(&pool, 1, "Primero").await;
    sqlx::query(
        "INSERT INTO Usuario (uuid, Usuario, Contrasena) VALUES ('student', 'student', 'hash')",
    )
    .execute(&pool)
    .await
    .expect("student user should be inserted");
    sqlx::query("INSERT INTO Alumno (idAlum, Usuario) VALUES ('student', 'student')")
        .execute(&pool)
        .await
        .expect("student should be inserted");

    let created = create(
        &pool,
        "student",
        &activity(datetime!(2026-11-01 10:00), Some("compartida")),
    )
    .await
    .expect("student activity should be created");
    sqlx::query("INSERT INTO Clase_Tiene_Actividad (idClase, idActividad) VALUES (1, ?)")
        .bind(created.id)
        .execute(&pool)
        .await
        .expect("class link should be inserted");

    delete_for_class(&pool, 1, created.id)
        .await
        .expect("class link should be removed");

    assert!(matches!(
        get_for_class(&pool, 1, created.id).await,
        Err(ActivityDbError::ActivityNotFound)
    ));
    assert_eq!(
        get(&pool, "student", created.id)
            .await
            .expect("student activity should remain")
            .descripcion
            .as_deref(),
        Some("compartida")
    );
    let activities: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM Actividad")
        .fetch_one(&pool)
        .await
        .expect("activity count should be available");
    assert_eq!(activities, 1);
}

#[tokio::test]
async fn class_activity_list_filters_by_inclusive_date_range() {
    let pool = database().await;
    add_class(&pool, 1, "Primero").await;

    let first = create_for_class(&pool, 1, &activity(datetime!(2026-11-01 10:00), None))
        .await
        .expect("class activity should be created");
    let second = create_for_class(&pool, 1, &activity(datetime!(2026-11-02 10:00), None))
        .await
        .expect("class activity should be created");
    let third = create_for_class(&pool, 1, &activity(datetime!(2026-11-03 10:00), None))
        .await
        .expect("class activity should be created");

    let ids = |activities: Vec<api::alum::activities::ActivityResponse>| {
        activities
            .into_iter()
            .map(|activity| activity.id)
            .collect::<Vec<_>>()
    };

    let from = list_for_class(&pool, 1, Some(datetime!(2026-11-02 10:00)), None)
        .await
        .expect("class activity list should be filtered");
    assert_eq!(ids(from), vec![second.id, third.id]);

    let until = list_for_class(&pool, 1, None, Some(datetime!(2026-11-02 11:00)))
        .await
        .expect("class activity list should be filtered");
    assert_eq!(ids(until), vec![first.id, second.id]);

    let between = list_for_class(
        &pool,
        1,
        Some(datetime!(2026-11-01 10:00)),
        Some(datetime!(2026-11-02 11:00)),
    )
    .await
    .expect("class activity list should be filtered");
    assert_eq!(ids(between), vec![first.id, second.id]);
}

#[tokio::test]
async fn class_activity_operations_report_missing_classes_and_links() {
    let pool = database().await;

    assert!(matches!(
        create_for_class(&pool, 999, &activity(datetime!(2026-11-01 10:00), None)).await,
        Err(ActivityDbError::ClassNotFound)
    ));
    assert!(matches!(
        get_for_class(&pool, 999, 1).await,
        Err(ActivityDbError::ActivityNotFound)
    ));
    assert!(matches!(
        update_for_class(&pool, 999, 1, &activity(datetime!(2026-11-01 10:00), None)).await,
        Err(ActivityDbError::ActivityNotFound)
    ));
    assert!(matches!(
        delete_for_class(&pool, 999, 1).await,
        Err(ActivityDbError::ActivityNotFound)
    ));
}
