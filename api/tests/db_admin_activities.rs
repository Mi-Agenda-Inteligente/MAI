mod common;

use api::{
    activities::AdminActivityRequest,
    db::activity::{ActivityDbError, create_unassigned, list_all},
};
use common::database;
use time::{Duration, PlainDateTime, macros::datetime};

fn activity(tipo: &str, fecha_inicio: PlainDateTime) -> AdminActivityRequest {
    AdminActivityRequest {
        tipo: tipo.to_owned(),
        fecha_inicio,
        fecha_fin: fecha_inicio + Duration::hours(1),
        descripcion: Some(format!("Actividad {tipo}")),
        planb_id: None,
        pictogramas: vec![1, 3],
    }
}

#[tokio::test]
async fn admin_activities_are_created_unassigned_and_filtered_by_type() {
    let pool = database().await;

    let personal = create_unassigned(&pool, &activity("personal", datetime!(2026-11-02 10:00)))
        .await
        .expect("activity should be created");
    let comedor = create_unassigned(&pool, &activity("comedor", datetime!(2026-11-01 10:00)))
        .await
        .expect("activity should be created");
    assert_eq!(personal.tipo.as_deref(), Some("personal"));
    assert_eq!(personal.pictogramas, vec![1, 3]);

    let assignments: (i64, i64) = sqlx::query_as(
        "SELECT
            (SELECT COUNT(*) FROM Alumno_Completa_Actividad),
            (SELECT COUNT(*) FROM Clase_Tiene_Actividad)",
    )
    .fetch_one(&pool)
    .await
    .expect("assignments should be queryable");
    assert_eq!(assignments, (0, 0));

    let all = list_all(&pool, None)
        .await
        .expect("activities should be listed");
    assert_eq!(
        all.iter().map(|activity| activity.id).collect::<Vec<_>>(),
        vec![comedor.id, personal.id]
    );

    let filtered = list_all(&pool, Some("personal"))
        .await
        .expect("activities should be filtered");
    assert_eq!(filtered.len(), 1);
    assert_eq!(filtered[0].id, personal.id);
    assert_eq!(filtered[0].tipo.as_deref(), Some("personal"));
    assert_eq!(filtered[0].pictogramas, vec![1, 3]);

    assert!(
        list_all(&pool, Some("visita"))
            .await
            .expect("empty filter should succeed")
            .is_empty()
    );
}

#[tokio::test]
async fn unassigned_activities_require_an_existing_type() {
    let pool = database().await;

    assert!(matches!(
        create_unassigned(&pool, &activity("missing", datetime!(2026-11-02 10:00))).await,
        Err(ActivityDbError::ActivityTypeNotFound)
    ));
    let stored: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM Actividad")
        .fetch_one(&pool)
        .await
        .expect("activities should be queryable");
    assert_eq!(stored, 0);
}
