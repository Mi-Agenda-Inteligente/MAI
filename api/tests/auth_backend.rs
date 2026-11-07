mod common;

use api::auth::{backend::Backend, dto::Credentials, password::hash_password};
use axum_login::AuthnBackend;
use common::database;

#[tokio::test]
async fn backend_authenticates_valid_credentials_and_rejects_unknown_or_wrong_credentials() {
    let pool = database().await;
    let password_hash = hash_password("secret").expect("password should be hashed");
    sqlx::query("INSERT INTO Usuario (uuid, Usuario, Contrasena) VALUES (?, ?, ?)")
        .bind("user-id")
        .bind("user")
        .bind(password_hash)
        .execute(&pool)
        .await
        .expect("user should be inserted");
    let backend = Backend::new(pool);

    let authenticated = backend
        .authenticate(Credentials {
            username: "user".to_owned(),
            password: "secret".to_owned(),
        })
        .await
        .expect("authentication should not fail")
        .expect("credentials should be accepted");
    assert_eq!(authenticated.id, "user-id");

    for (username, password) in [("user", "wrong"), ("missing", "secret")] {
        assert!(
            backend
                .authenticate(Credentials {
                    username: username.to_owned(),
                    password: password.to_owned(),
                })
                .await
                .expect("invalid credentials are not backend errors")
                .is_none()
        );
    }
}

#[tokio::test]
async fn backend_loads_users_by_id_and_returns_none_for_unknown_ids_or_bad_hashes() {
    let pool = database().await;
    sqlx::query("INSERT INTO Usuario (uuid, Usuario, Contrasena) VALUES (?, ?, ?)")
        .bind("user-id")
        .bind("user")
        .bind("malformed-hash")
        .execute(&pool)
        .await
        .expect("user should be inserted");
    let backend = Backend::new(pool);

    assert!(
        backend
            .get_user(&"missing".to_owned())
            .await
            .expect("lookup should succeed")
            .is_none()
    );
    assert!(
        backend
            .authenticate(Credentials {
                username: "user".to_owned(),
                password: "secret".to_owned(),
            })
            .await
            .expect("malformed hash should not cause a backend error")
            .is_none()
    );
}

#[tokio::test]
async fn backend_propagates_database_failures() {
    let pool = database().await;
    let backend = Backend::new(pool.clone());
    sqlx::query("DROP TABLE Usuario")
        .execute(&pool)
        .await
        .expect("user table should be dropped");

    assert!(
        backend
            .authenticate(Credentials {
                username: "user".to_owned(),
                password: "secret".to_owned(),
            })
            .await
            .is_err()
    );
    assert!(backend.get_user(&"user-id".to_owned()).await.is_err());
}
