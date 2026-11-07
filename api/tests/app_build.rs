mod common;

use std::ffi::OsString;

use api::{BuildError, build_app, crypto::CryptoError};
use axum::http::StatusCode;
use common::database;

struct EnvironmentGuard {
    encryption_key: Option<OsString>,
    cors_origins: Option<OsString>,
}

impl EnvironmentGuard {
    fn new() -> Self {
        Self {
            encryption_key: std::env::var_os("ENCRYPTION_KEY"),
            cors_origins: std::env::var_os("CORS_ORIGINS"),
        }
    }

    fn set_encryption_key(value: &str) {
        unsafe {
            std::env::set_var("ENCRYPTION_KEY", value);
        }
    }

    fn clear_encryption_key() {
        unsafe {
            std::env::remove_var("ENCRYPTION_KEY");
        }
    }

    fn clear_cors_origins() {
        unsafe {
            std::env::remove_var("CORS_ORIGINS");
        }
    }
}

impl Drop for EnvironmentGuard {
    fn drop(&mut self) {
        unsafe {
            match self.encryption_key.take() {
                Some(value) => std::env::set_var("ENCRYPTION_KEY", value),
                None => std::env::remove_var("ENCRYPTION_KEY"),
            }
            match self.cors_origins.take() {
                Some(value) => std::env::set_var("CORS_ORIGINS", value),
                None => std::env::remove_var("CORS_ORIGINS"),
            }
        }
    }
}

#[tokio::test]
async fn app_build_reports_missing_and_malformed_keys_and_accepts_a_valid_key() {
    let _guard = EnvironmentGuard::new();
    EnvironmentGuard::clear_cors_origins();

    EnvironmentGuard::clear_encryption_key();
    assert!(matches!(
        build_app(database().await).await,
        Err(BuildError::Encryption(CryptoError::MissingEnvironment(_)))
    ));

    EnvironmentGuard::set_encryption_key("short");
    assert!(matches!(
        build_app(database().await).await,
        Err(BuildError::Encryption(CryptoError::InvalidKeyLength))
    ));

    EnvironmentGuard::set_encryption_key(
        "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f",
    );
    let app = build_app(database().await)
        .await
        .expect("valid key should build the app");
    let health = common::send(&app, "GET", "/health", None, None).await;
    assert_eq!(health.status(), StatusCode::OK);
}
