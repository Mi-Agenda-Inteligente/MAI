mod common;

use api::{
    alum::activities::ActivityRequest,
    db::activity::{
        ActivityDbError, create, delete, get, get_for_class, list, set_completion, update,
    },
};
use common::database;
use time::{Duration, PlainDateTime, macros::datetime};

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
async fn activity_crud_preserves_optional_description_and_orders_results() {
    let pool = database().await;
    add_student(&pool, "student").await;
    assert!(
        list(&pool, "student", None, None)
            .await
            .expect("empty list should succeed")
            .is_empty()
    );

    let later = create(
        &pool,
        "student",
        &activity(datetime!(2026-11-02 10:00), None),
    )
    .await
    .expect("activity should be created");
    let earlier = create(
        &pool,
        "student",
        &activity(datetime!(2026-11-01 10:00), Some("inicio")),
    )
    .await
    .expect("activity should be created");
    assert_eq!(later.descripcion, None);
    assert_eq!(earlier.descripcion.as_deref(), Some("inicio"));
    let stored: (String, String) =
        sqlx::query_as("SELECT FechaInicio, FechaFin FROM Actividad WHERE idActividad = ?")
            .bind(later.id)
            .fetch_one(&pool)
            .await
            .expect("activity dates should be stored");
    assert_eq!(
        stored,
        (
            "2026-11-02T10:00:00".to_owned(),
            "2026-11-02T11:00:00".to_owned()
        )
    );

    let listed = list(&pool, "student", None, None)
        .await
        .expect("activity list should succeed");
    assert_eq!(listed.len(), 2);
    assert_eq!(listed[0].id, earlier.id);
    assert_eq!(listed[1].id, later.id);

    let updated = update(
        &pool,
        "student",
        later.id,
        &activity(datetime!(2026-11-03 10:00), Some("actualizada")),
    )
    .await
    .expect("activity should be updated");
    assert_eq!(updated.fecha_inicio, datetime!(2026-11-03 10:00));
    assert_eq!(updated.descripcion.as_deref(), Some("actualizada"));
    assert_eq!(
        get(&pool, "student", later.id)
            .await
            .expect("activity should be queryable")
            .descripcion
            .as_deref(),
        Some("actualizada")
    );

    delete(&pool, "student", later.id)
        .await
        .expect("activity should be deleted");
    assert!(matches!(
        get(&pool, "student", later.id).await,
        Err(ActivityDbError::ActivityNotFound)
    ));
}

#[tokio::test]
async fn activity_list_filters_by_inclusive_date_range() {
    let pool = database().await;
    add_student(&pool, "student").await;

    let first = create(
        &pool,
        "student",
        &activity(datetime!(2026-11-01 10:00), None),
    )
    .await
    .expect("activity should be created");
    let second = create(
        &pool,
        "student",
        &activity(datetime!(2026-11-02 10:00), None),
    )
    .await
    .expect("activity should be created");
    let third = create(
        &pool,
        "student",
        &activity(datetime!(2026-11-03 10:00), None),
    )
    .await
    .expect("activity should be created");

    let ids = |activities: Vec<api::alum::activities::ActivityResponse>| {
        activities
            .into_iter()
            .map(|activity| activity.id)
            .collect::<Vec<_>>()
    };

    let from = list(&pool, "student", Some(datetime!(2026-11-02 10:00)), None)
        .await
        .expect("activity list should be filtered");
    assert_eq!(ids(from), vec![second.id, third.id]);

    let until = list(&pool, "student", None, Some(datetime!(2026-11-02 11:00)))
        .await
        .expect("activity list should be filtered");
    assert_eq!(ids(until), vec![first.id, second.id]);

    let between = list(
        &pool,
        "student",
        Some(datetime!(2026-11-01 10:00)),
        Some(datetime!(2026-11-02 11:00)),
    )
    .await
    .expect("activity list should be filtered");
    assert_eq!(ids(between), vec![first.id, second.id]);

    let empty = list(
        &pool,
        "student",
        Some(datetime!(2026-11-04 10:00)),
        Some(datetime!(2026-11-05 11:00)),
    )
    .await
    .expect("activity list should be filtered");
    assert!(empty.is_empty());
}

#[tokio::test]
async fn activity_completion_is_separate_from_crud_and_starts_false() {
    let pool = database().await;
    add_student(&pool, "student").await;

    let created = create(
        &pool,
        "student",
        &activity(datetime!(2026-11-01 10:00), None),
    )
    .await
    .expect("activity should be created");
    assert!(!created.completa, "creation starts as not completed");
    assert!(
        !get(&pool, "student", created.id)
            .await
            .expect("activity should be queryable")
            .completa
    );
    assert!(
        !list(&pool, "student", None, None)
            .await
            .expect("activity list should succeed")[0]
            .completa
    );

    let updated = update(
        &pool,
        "student",
        created.id,
        &activity(datetime!(2026-11-02 10:00), None),
    )
    .await
    .expect("activity should be updated");
    assert!(
        !updated.completa,
        "editing the activity keeps its completion state"
    );

    let completed = set_completion(&pool, "student", created.id, true)
        .await
        .expect("activity should be marked as completed");
    assert!(completed.completa);
    assert!(
        get(&pool, "student", created.id)
            .await
            .expect("activity should be queryable")
            .completa
    );

    let updated = update(
        &pool,
        "student",
        created.id,
        &activity(datetime!(2026-11-03 10:00), Some("sigue hecha")),
    )
    .await
    .expect("activity should be updated");
    assert!(
        updated.completa,
        "editing the activity does not reset completion"
    );

    let pending = set_completion(&pool, "student", created.id, false)
        .await
        .expect("activity should be marked as pending");
    assert!(!pending.completa);
}

#[tokio::test]
async fn activity_operations_report_missing_students_and_activity_links() {
    let pool = database().await;
    assert!(matches!(
        create(
            &pool,
            "missing",
            &activity(datetime!(2026-11-01 10:00), None)
        )
        .await,
        Err(ActivityDbError::StudentNotFound)
    ));
    assert!(
        list(&pool, "missing", None, None)
            .await
            .expect("listing a missing student should be empty")
            .is_empty()
    );
    assert!(matches!(
        get(&pool, "missing", 1).await,
        Err(ActivityDbError::ActivityNotFound)
    ));
    assert!(matches!(
        update(
            &pool,
            "missing",
            1,
            &activity(datetime!(2026-11-01 10:00), None)
        )
        .await,
        Err(ActivityDbError::ActivityNotFound)
    ));
    assert!(matches!(
        set_completion(&pool, "missing", 1, true).await,
        Err(ActivityDbError::ActivityNotFound)
    ));
    assert!(matches!(
        delete(&pool, "missing", 1).await,
        Err(ActivityDbError::ActivityNotFound)
    ));
}

#[tokio::test]
async fn deleting_one_students_link_keeps_activity_used_by_another_student() {
    let pool = database().await;
    add_student(&pool, "student-one").await;
    add_student(&pool, "student-two").await;
    let created = create(
        &pool,
        "student-one",
        &activity(datetime!(2026-11-01 10:00), None),
    )
    .await
    .expect("activity should be created");
    sqlx::query(
        "INSERT INTO Alumno_Completa_Actividad (idAlum, idActividad, completa)
         VALUES ('student-two', ?, FALSE)",
    )
    .bind(created.id)
    .execute(&pool)
    .await
    .expect("second student should share the activity");

    delete(&pool, "student-one", created.id)
        .await
        .expect("first assignment should be removed");
    assert_eq!(
        get(&pool, "student-two", created.id)
            .await
            .expect("shared activity should remain")
            .id,
        created.id
    );
    assert!(matches!(
        get(&pool, "student-one", created.id).await,
        Err(ActivityDbError::ActivityNotFound)
    ));
}

#[tokio::test]
async fn deleting_a_student_activity_unassigns_it_from_its_class() {
    let pool = database().await;
    add_student(&pool, "student").await;
    sqlx::query("INSERT INTO Clase (idClase, nombre) VALUES (1, 'Primero')")
        .execute(&pool)
        .await
        .expect("class should be inserted");

    let mut request = activity(datetime!(2026-11-01 10:00), Some("compartida"));
    request.pictogramas = vec![1];
    let created = create(&pool, "student", &request)
        .await
        .expect("activity should be created");
    sqlx::query("INSERT INTO Clase_Tiene_Actividad (idClase, idActividad) VALUES (1, ?)")
        .bind(created.id)
        .execute(&pool)
        .await
        .expect("class link should be inserted");

    delete(&pool, "student", created.id)
        .await
        .expect("activity should be deleted");

    assert!(matches!(
        get(&pool, "student", created.id).await,
        Err(ActivityDbError::ActivityNotFound)
    ));
    assert!(matches!(
        get_for_class(&pool, 1, created.id).await,
        Err(ActivityDbError::ActivityNotFound)
    ));
    let activities: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM Actividad")
        .fetch_one(&pool)
        .await
        .expect("activity count should be available");
    assert_eq!(activities, 0);
    let class_links: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM Clase_Tiene_Actividad")
        .fetch_one(&pool)
        .await
        .expect("class link count should be available");
    assert_eq!(class_links, 0);
    let pictograms: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM Actividad_Tiene_Picto")
        .fetch_one(&pool)
        .await
        .expect("pictogram count should be available");
    assert_eq!(pictograms, 0);
}

#[tokio::test]
async fn activity_repository_propagates_schema_errors() {
    let pool = database().await;
    add_student(&pool, "student").await;
    sqlx::query("DROP TABLE Actividad")
        .execute(&pool)
        .await
        .expect("activity table should be dropped");
    sqlx::query("DROP TABLE Alumno_Completa_Actividad")
        .execute(&pool)
        .await
        .expect("activity relationship table should be dropped");
    let value = activity(datetime!(2026-11-01 10:00), None);

    assert!(matches!(
        list(&pool, "student", None, None).await,
        Err(ActivityDbError::Database(_))
    ));
    assert!(matches!(
        create(&pool, "student", &value).await,
        Err(ActivityDbError::Database(_))
    ));
    assert!(matches!(
        get(&pool, "student", 1).await,
        Err(ActivityDbError::Database(_))
    ));
    assert!(matches!(
        update(&pool, "student", 1, &value).await,
        Err(ActivityDbError::Database(_))
    ));
    assert!(matches!(
        set_completion(&pool, "student", 1, true).await,
        Err(ActivityDbError::Database(_))
    ));
    assert!(matches!(
        delete(&pool, "student", 1).await,
        Err(ActivityDbError::Database(_))
    ));
}

#[tokio::test]
async fn activities_default_to_personal_and_can_change_type() {
    let pool = database().await;
    add_student(&pool, "student").await;

    let created = create(
        &pool,
        "student",
        &activity(datetime!(2026-11-01 10:00), None),
    )
    .await
    .expect("activity should be created");
    assert_eq!(created.tipo.as_deref(), Some("personal"));
    let stored: Option<String> =
        sqlx::query_scalar("SELECT idTipo FROM Actividad WHERE idActividad = ?")
            .bind(created.id)
            .fetch_one(&pool)
            .await
            .expect("activity type should be queryable");
    assert_eq!(stored.as_deref(), Some("personal"));

    let mut typed_request = activity(datetime!(2026-11-02 10:00), None);
    typed_request.tipo = Some("comedor".to_owned());
    let typed = create(&pool, "student", &typed_request)
        .await
        .expect("typed activity should be created");
    assert_eq!(typed.tipo.as_deref(), Some("comedor"));

    let mut update_request = activity(datetime!(2026-11-03 10:00), None);
    update_request.tipo = Some("visita".to_owned());
    let updated = update(&pool, "student", typed.id, &update_request)
        .await
        .expect("activity type should be updated");
    assert_eq!(updated.tipo.as_deref(), Some("visita"));

    let kept = update(
        &pool,
        "student",
        typed.id,
        &activity(datetime!(2026-11-04 10:00), None),
    )
    .await
    .expect("activity should be updated without changing its type");
    assert_eq!(kept.tipo.as_deref(), Some("visita"));
}

#[tokio::test]
async fn activities_reject_unknown_activity_types() {
    let pool = database().await;
    add_student(&pool, "student").await;
    let mut request = activity(datetime!(2026-11-01 10:00), None);
    request.tipo = Some("missing".to_owned());

    assert!(matches!(
        create(&pool, "student", &request).await,
        Err(ActivityDbError::ActivityTypeNotFound)
    ));
}

#[tokio::test]
async fn activity_plan_b_is_optional_and_can_be_cleared() {
    let pool = database().await;
    add_student(&pool, "student").await;
    let plan_id: i64 = sqlx::query_scalar(
        "INSERT INTO PlanB (descripcion, Nombre)
         VALUES ('Plan de respaldo', 'Plan')
         RETURNING idPlan",
    )
    .fetch_one(&pool)
    .await
    .expect("plan should be inserted");

    let mut request = activity(datetime!(2026-11-01 10:00), None);
    request.planb_id = Some(plan_id);
    let created = create(&pool, "student", &request)
        .await
        .expect("activity with a plan should be created");
    assert_eq!(created.planb_id, Some(plan_id));
    assert_eq!(
        get(&pool, "student", created.id)
            .await
            .expect("activity should be queryable")
            .planb_id,
        Some(plan_id)
    );
    assert_eq!(
        list(&pool, "student", None, None)
            .await
            .expect("activity list should succeed")[0]
            .planb_id,
        Some(plan_id)
    );

    let cleared = update(
        &pool,
        "student",
        created.id,
        &activity(datetime!(2026-11-02 10:00), None),
    )
    .await
    .expect("activity should be updated without a plan");
    assert_eq!(cleared.planb_id, None);

    let mut invalid = activity(datetime!(2026-11-03 10:00), None);
    invalid.planb_id = Some(999);
    assert!(matches!(
        create(&pool, "student", &invalid).await,
        Err(ActivityDbError::PlanBNotFound)
    ));
}
