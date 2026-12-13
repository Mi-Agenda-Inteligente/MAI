mod common;

use axum::http::StatusCode;

use common::{admin_token, app, app_with_pool, response_text, send, student_token};

#[tokio::test]
async fn anyone_can_consult_menu_types() {
    let app = app().await;

    let list = send(&app, "GET", "/act/menu/types", None, None).await;
    assert_eq!(list.status(), StatusCode::OK);
    let list: serde_json::Value = serde_json::from_str(&response_text(list).await).unwrap();
    assert!(
        list.as_array()
            .unwrap()
            .iter()
            .any(|menu_type| menu_type["id"] == "basica")
    );

    let student = student_token(&app).await;
    assert_eq!(
        send(&app, "GET", "/act/menu/types", Some(&student), None)
            .await
            .status(),
        StatusCode::OK
    );
}

#[tokio::test]
async fn admin_can_create_update_and_delete_menu_types() {
    let app = app().await;
    let admin = admin_token(&app).await;

    let created = send(
        &app,
        "POST",
        "/act/menu/types",
        Some(&admin),
        Some(r#"{"id":" vegetariana "}"#),
    )
    .await;
    assert_eq!(created.status(), StatusCode::CREATED);
    let created: serde_json::Value = serde_json::from_str(&response_text(created).await).unwrap();
    assert_eq!(created["id"], "vegetariana");

    assert_eq!(
        send(
            &app,
            "POST",
            "/act/menu/types/vegetariana",
            Some(&admin),
            Some(r#"{"id":"vegana"}"#)
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );
    let list = send(&app, "GET", "/act/menu/types", None, None).await;
    let list: serde_json::Value = serde_json::from_str(&response_text(list).await).unwrap();
    let ids: Vec<&str> = list
        .as_array()
        .unwrap()
        .iter()
        .map(|menu_type| menu_type["id"].as_str().unwrap())
        .collect();
    assert!(!ids.contains(&"vegetariana"));
    assert!(ids.contains(&"vegana"));

    assert_eq!(
        send(&app, "DELETE", "/act/menu/types/vegana", Some(&admin), None)
            .await
            .status(),
        StatusCode::NO_CONTENT
    );
    let list = send(&app, "GET", "/act/menu/types", None, None).await;
    let list: serde_json::Value = serde_json::from_str(&response_text(list).await).unwrap();
    assert!(
        !list
            .as_array()
            .unwrap()
            .iter()
            .any(|menu_type| menu_type["id"] == "vegana")
    );
}

#[tokio::test]
async fn menu_type_writes_require_admin_and_validate_ids() {
    let app = app().await;
    let admin = admin_token(&app).await;
    let student = student_token(&app).await;

    for token in [None, Some(&student)] {
        let token = token.map(String::as_str);
        let expected = if token.is_none() {
            StatusCode::UNAUTHORIZED
        } else {
            StatusCode::FORBIDDEN
        };
        assert_eq!(
            send(
                &app,
                "POST",
                "/act/menu/types",
                token,
                Some(r#"{"id":"otro"}"#)
            )
            .await
            .status(),
            expected
        );
        assert_eq!(
            send(
                &app,
                "POST",
                "/act/menu/types/basica",
                token,
                Some(r#"{"id":"otro"}"#)
            )
            .await
            .status(),
            expected
        );
        assert_eq!(
            send(&app, "DELETE", "/act/menu/types/basica", token, None)
                .await
                .status(),
            expected
        );
    }

    assert_eq!(
        send(
            &app,
            "POST",
            "/act/menu/types",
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
            "/act/menu/types/basica",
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
            "/act/menu/types",
            Some(&admin),
            Some(r#"{"id":"basica"}"#)
        )
        .await
        .status(),
        StatusCode::CONFLICT
    );
    assert_eq!(
        send(
            &app,
            "POST",
            "/act/menu/types/missing",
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
            "/act/menu/types/basica",
            Some(&admin),
            Some(r#"{"id":"triturada"}"#)
        )
        .await
        .status(),
        StatusCode::CONFLICT
    );
    assert_eq!(
        send(
            &app,
            "DELETE",
            "/act/menu/types/missing",
            Some(&admin),
            None
        )
        .await
        .status(),
        StatusCode::NOT_FOUND
    );
}

#[tokio::test]
async fn menu_types_in_use_cannot_be_deleted_and_are_updated_on_rename() {
    let (app, pool) = app_with_pool().await;
    let admin = admin_token(&app).await;
    sqlx::query("INSERT INTO Alumno_Menu (idAlum, idMenu) VALUES ('student-user', 'basica')")
        .execute(&pool)
        .await
        .expect("student menu should be inserted");

    assert_eq!(
        send(&app, "DELETE", "/act/menu/types/basica", Some(&admin), None)
            .await
            .status(),
        StatusCode::CONFLICT
    );
    assert_eq!(
        send(
            &app,
            "POST",
            "/act/menu/types/basica",
            Some(&admin),
            Some(r#"{"id":"basica especial"}"#)
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );

    let menu_type: String = sqlx::query_scalar("SELECT idMenu FROM Alumno_Menu")
        .fetch_one(&pool)
        .await
        .expect("student menu should be queryable");
    assert_eq!(menu_type, "basica especial");
}
