mod common;

use std::ffi::OsString;

use api::{BuildError, build_app_with_key, crypto::EncryptionKey};
use axum::{
    body::Body,
    http::{Request, header},
};
use common::database;
use tower::ServiceExt;

struct CorsOriginsGuard(Option<OsString>);

impl CorsOriginsGuard {
    fn new() -> Self {
        let previous = std::env::var_os("CORS_ORIGINS");
        Self(previous)
    }

    fn set(value: &str) {
        unsafe {
            std::env::set_var("CORS_ORIGINS", value);
        }
    }

    fn clear() {
        unsafe {
            std::env::remove_var("CORS_ORIGINS");
        }
    }
}

impl Drop for CorsOriginsGuard {
    fn drop(&mut self) {
        unsafe {
            match self.0.take() {
                Some(origins) => std::env::set_var("CORS_ORIGINS", origins),
                None => std::env::remove_var("CORS_ORIGINS"),
            }
        }
    }
}

async fn configured_app() -> axum::Router {
    let key =
        EncryptionKey::from_hex("000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f")
            .expect("key should be valid");
    build_app_with_key(database().await, key)
        .await
        .expect("application should build")
}

async fn preflight(app: &axum::Router, origin: &str) -> axum::response::Response {
    app.clone()
        .oneshot(
            Request::builder()
                .method("OPTIONS")
                .uri("/health")
                .header(header::ORIGIN, origin)
                .header(header::ACCESS_CONTROL_REQUEST_METHOD, "GET")
                .header(
                    header::ACCESS_CONTROL_REQUEST_HEADERS,
                    "authorization,content-type",
                )
                .body(Body::empty())
                .expect("preflight request should be valid"),
        )
        .await
        .expect("preflight should complete")
}

#[tokio::test]
async fn cors_allows_wildcard_when_unset_and_only_configured_origins_when_set() {
    let _guard = CorsOriginsGuard::new();
    CorsOriginsGuard::clear();
    let wildcard_app = configured_app().await;
    let wildcard_response = preflight(&wildcard_app, "https://any.example").await;
    assert_eq!(
        wildcard_response
            .headers()
            .get(header::ACCESS_CONTROL_ALLOW_ORIGIN)
            .and_then(|value| value.to_str().ok()),
        Some("*")
    );

    CorsOriginsGuard::set("");
    let empty_configuration_app = configured_app().await;
    assert_eq!(
        preflight(&empty_configuration_app, "https://any.example")
            .await
            .headers()
            .get(header::ACCESS_CONTROL_ALLOW_ORIGIN)
            .and_then(|value| value.to_str().ok()),
        Some("*")
    );

    CorsOriginsGuard::set("https://allowed.example, https://also-allowed.example/");
    let restricted_app = configured_app().await;
    let allowed = preflight(&restricted_app, "https://allowed.example").await;
    assert_eq!(
        allowed
            .headers()
            .get(header::ACCESS_CONTROL_ALLOW_ORIGIN)
            .and_then(|value| value.to_str().ok()),
        Some("https://allowed.example")
    );
    let denied = preflight(&restricted_app, "https://denied.example").await;
    assert!(
        denied
            .headers()
            .get(header::ACCESS_CONTROL_ALLOW_ORIGIN)
            .is_none()
    );

    CorsOriginsGuard::set("not-an-origin");
    let key =
        EncryptionKey::from_hex("000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f")
            .expect("key should be valid");
    assert!(matches!(
        build_app_with_key(database().await, key).await,
        Err(BuildError::Cors(_))
    ));
}
