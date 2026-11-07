mod common;

use axum::http::StatusCode;

use common::{admin_token, app, response_text, send, student_token};

#[tokio::test]
async fn login_me_and_logout_complete_a_session_lifecycle() {
    let app = app().await;
    let health = send(&app, "GET", "/health", None, None).await;
    assert_eq!(health.status(), StatusCode::OK);
    assert_eq!(response_text(health).await, "OK");
    assert_eq!(
        send(&app, "GET", "/docs", None, None).await.status(),
        StatusCode::OK
    );

    let token = admin_token(&app).await;
    let me = send(&app, "GET", "/auth/me", Some(&token), None).await;
    assert_eq!(me.status(), StatusCode::OK);
    let me: serde_json::Value =
        serde_json::from_str(&response_text(me).await).expect("me response should be JSON");
    assert_eq!(me["id"], "admin-user");
    assert_eq!(me["username"], "admin");
    assert_eq!(me["isAdmin"], true);

    let logout = send(&app, "POST", "/auth/logout", Some(&token), None).await;
    assert_eq!(logout.status(), StatusCode::NO_CONTENT);
    assert_eq!(
        send(&app, "GET", "/auth/me", Some(&token), None)
            .await
            .status(),
        StatusCode::UNAUTHORIZED
    );
}

#[tokio::test]
async fn login_rejects_unknown_users_and_incorrect_passwords() {
    let app = app().await;

    for credentials in [
        r#"{"username":"missing","password":"secret"}"#,
        r#"{"username":"admin","password":"wrong"}"#,
        r#"{"username":"","password":"secret"}"#,
    ] {
        assert_eq!(
            send(&app, "POST", "/auth/login", None, Some(credentials))
                .await
                .status(),
            StatusCode::UNAUTHORIZED
        );
    }
}

#[tokio::test]
async fn authentication_routes_reject_missing_invalid_and_malformed_credentials() {
    let app = app().await;
    let student = student_token(&app).await;

    for (method, route) in [("GET", "/auth/me"), ("POST", "/auth/logout")] {
        assert_eq!(
            send(&app, method, route, None, None).await.status(),
            if method == "POST" {
                StatusCode::NO_CONTENT
            } else {
                StatusCode::UNAUTHORIZED
            }
        );
    }
    assert_eq!(
        send(&app, "GET", "/auth/me", Some("not-a-token"), None)
            .await
            .status(),
        StatusCode::UNAUTHORIZED
    );

    assert_eq!(
        send(
            &app,
            "POST",
            "/auth/login",
            None,
            Some(r#"{"username":"admin"}"#)
        )
        .await
        .status(),
        StatusCode::UNPROCESSABLE_ENTITY
    );
    assert_eq!(
        send(&app, "POST", "/auth/login", None, Some("{"))
            .await
            .status(),
        StatusCode::BAD_REQUEST
    );

    let me = send(&app, "GET", "/auth/me", Some(&student), None).await;
    assert_eq!(me.status(), StatusCode::OK);
    let me: serde_json::Value =
        serde_json::from_str(&response_text(me).await).expect("me response should be JSON");
    assert_eq!(me["isAdmin"], false);
}
