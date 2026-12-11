mod common;

use axum::http::StatusCode;

use common::{admin_token, app, app_with_pool, send, student_token};

#[tokio::test]
async fn admin_can_create_list_get_update_and_delete_activity_types() {
    let app = app().await;
    let admin = admin_token(&app).await;

    let created = send(
        &app,
        "POST",
        "/activity-types",
        Some(&admin),
        Some(r#"{"id":"excursion"}"#),
    )
    .await;
    assert_eq!(created.status(), StatusCode::CREATED);
    let created: serde_json::Value =
        serde_json::from_str(&common::response_text(created).await).unwrap();
    assert_eq!(created["id"], "excursion");

    let list = send(&app, "GET", "/activity-types", Some(&admin), None).await;
    assert_eq!(list.status(), StatusCode::OK);
    let list: serde_json::Value = serde_json::from_str(&common::response_text(list).await).unwrap();
    assert!(
        list.as_array()
            .unwrap()
            .iter()
            .any(|activity_type| activity_type["id"] == "excursion")
    );

    let detail = send(&app, "GET", "/activity-types/excursion", Some(&admin), None).await;
    assert_eq!(detail.status(), StatusCode::OK);
    let detail: serde_json::Value =
        serde_json::from_str(&common::response_text(detail).await).unwrap();
    assert_eq!(detail["id"], "excursion");

    assert_eq!(
        send(
            &app,
            "POST",
            "/activity-types/excursion",
            Some(&admin),
            Some(r#"{"id":"salida"}"#)
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        send(&app, "GET", "/activity-types/excursion", Some(&admin), None)
            .await
            .status(),
        StatusCode::NOT_FOUND
    );

    assert_eq!(
        send(
            &app,
            "POST",
            "/activity-types/salida",
            Some(&admin),
            Some(r#"{"id":"visita-guiada"}"#)
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        send(
            &app,
            "GET",
            "/activity-types/visita-guiada",
            Some(&admin),
            None
        )
        .await
        .status(),
        StatusCode::OK
    );

    assert_eq!(
        send(
            &app,
            "DELETE",
            "/activity-types/visita-guiada",
            Some(&admin),
            None
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        send(
            &app,
            "GET",
            "/activity-types/visita-guiada",
            Some(&admin),
            None
        )
        .await
        .status(),
        StatusCode::NOT_FOUND
    );
}

#[tokio::test]
async fn activity_type_requests_validate_ids_and_permissions() {
    let app = app().await;
    let admin = admin_token(&app).await;
    let student = student_token(&app).await;

    assert_eq!(
        send(&app, "GET", "/activity-types", None, None)
            .await
            .status(),
        StatusCode::UNAUTHORIZED
    );
    assert_eq!(
        send(&app, "GET", "/activity-types", Some(&student), None)
            .await
            .status(),
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        send(
            &app,
            "POST",
            "/activity-types",
            Some(&student),
            Some(r#"{"id":"otro"}"#)
        )
        .await
        .status(),
        StatusCode::FORBIDDEN
    );

    assert_eq!(
        send(
            &app,
            "POST",
            "/activity-types",
            Some(&admin),
            Some(r#"{"id":"  "}"#)
        )
        .await
        .status(),
        StatusCode::BAD_REQUEST
    );
    assert_eq!(
        send(
            &app,
            "POST",
            "/activity-types",
            Some(&admin),
            Some(r#"{"id":"personal"}"#)
        )
        .await
        .status(),
        StatusCode::CONFLICT
    );
    assert_eq!(
        send(
            &app,
            "POST",
            "/activity-types/missing",
            Some(&admin),
            Some(r#"{"id":"otro"}"#)
        )
        .await
        .status(),
        StatusCode::NOT_FOUND
    );
    assert_eq!(
        send(
            &app,
            "POST",
            "/activity-types/personal",
            Some(&admin),
            Some(r#"{"id":"comedor"}"#)
        )
        .await
        .status(),
        StatusCode::CONFLICT
    );
    assert_eq!(
        send(
            &app,
            "DELETE",
            "/activity-types/missing",
            Some(&admin),
            None
        )
        .await
        .status(),
        StatusCode::NOT_FOUND
    );
}

#[tokio::test]
async fn activity_types_in_use_cannot_be_deleted_and_are_updated_on_rename() {
    let (app, pool) = app_with_pool().await;
    let admin = admin_token(&app).await;
    sqlx::query(
        "INSERT INTO Actividad (idTipo, FechaInicio, FechaFin)
         VALUES ('personal', '2026-01-01T10:00:00', '2026-01-01T11:00:00')",
    )
    .execute(&pool)
    .await
    .expect("activity should be inserted");

    assert_eq!(
        send(
            &app,
            "DELETE",
            "/activity-types/personal",
            Some(&admin),
            None
        )
        .await
        .status(),
        StatusCode::CONFLICT
    );
    assert_eq!(
        send(
            &app,
            "POST",
            "/activity-types/personal",
            Some(&admin),
            Some(r#"{"id":"personalizado"}"#)
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );

    let activity_type: String = sqlx::query_scalar("SELECT idTipo FROM Actividad")
        .fetch_one(&pool)
        .await
        .expect("activity should be queryable");
    assert_eq!(activity_type, "personalizado");
}
