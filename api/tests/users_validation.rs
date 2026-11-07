mod common;

use axum::http::StatusCode;

use common::{admin_token, app, send, send_with_content_type};

#[tokio::test]
async fn every_user_route_requires_authentication() {
    let app = app().await;
    for (method, uri, body) in [
        ("GET", "/users", None),
        ("POST", "/users", Some(r#"{"username":"x","password":"x"}"#)),
        ("GET", "/users/student-user", None),
        ("POST", "/users/student-user", Some("{}")),
        (
            "POST",
            "/users/student-user/password",
            Some(r#"{"new_password":"x"}"#),
        ),
        (
            "POST",
            "/users/student-user/role",
            Some(r#"{"role":"Alumno"}"#),
        ),
    ] {
        assert_eq!(
            send(&app, method, uri, None, body).await.status(),
            StatusCode::UNAUTHORIZED,
            "{method} {uri} should require authentication"
        );
    }
}

#[tokio::test]
async fn create_user_rejects_missing_required_fields() {
    let app = app().await;
    let admin = admin_token(&app).await;

    assert_eq!(
        send(
            &app,
            "POST",
            "/users",
            Some(&admin),
            Some(r#"{"username":"incomplete"}"#)
        )
        .await
        .status(),
        StatusCode::UNPROCESSABLE_ENTITY
    );
}

#[tokio::test]
async fn create_user_rejects_invalid_json_and_empty_bodies() {
    let app = app().await;
    let admin = admin_token(&app).await;

    for body in ["{", ""] {
        assert_eq!(
            send(&app, "POST", "/users", Some(&admin), Some(body))
                .await
                .status(),
            StatusCode::BAD_REQUEST
        );
    }
}

#[tokio::test]
async fn create_user_requires_json_content_type() {
    let app = app().await;
    let admin = admin_token(&app).await;

    assert_eq!(
        send_with_content_type(
            &app,
            "POST",
            "/users",
            Some(&admin),
            Some(r#"{"username":"new-user","password":"secret"}"#),
            "text/plain"
        )
        .await
        .status(),
        StatusCode::UNSUPPORTED_MEDIA_TYPE
    );
}

#[tokio::test]
async fn create_user_rejects_unknown_roles_and_invalid_base64_photos() {
    let app = app().await;
    let admin = admin_token(&app).await;

    for body in [
        r#"{"username":"new-user","password":"secret","role":"Unknown"}"#,
        r#"{"username":"new-user","password":"secret","foto":"%%%"}"#,
    ] {
        assert_eq!(
            send(&app, "POST", "/users", Some(&admin), Some(body))
                .await
                .status(),
            StatusCode::UNPROCESSABLE_ENTITY
        );
    }
}

#[tokio::test]
async fn user_mutations_reject_blank_names_and_empty_passwords() {
    let app = app().await;
    let admin = admin_token(&app).await;

    for body in [
        r#"{"username":"","password":"secret"}"#,
        r#"{"username":"   ","password":"secret"}"#,
        r#"{"username":"valid","password":""}"#,
    ] {
        assert_eq!(
            send(&app, "POST", "/users", Some(&admin), Some(body))
                .await
                .status(),
            StatusCode::BAD_REQUEST
        );
    }

    assert_eq!(
        send(
            &app,
            "POST",
            "/users/student-user",
            Some(&admin),
            Some(r#"{"username":"  "}"#)
        )
        .await
        .status(),
        StatusCode::BAD_REQUEST
    );
    assert_eq!(
        send(
            &app,
            "POST",
            "/users/student-user/password",
            Some(&admin),
            Some(r#"{"new_password":""}"#)
        )
        .await
        .status(),
        StatusCode::BAD_REQUEST
    );
}
