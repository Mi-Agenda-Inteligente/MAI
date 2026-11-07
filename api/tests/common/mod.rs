#![allow(dead_code)]

use api::{
    auth::{dto::LoginResponse, password::hash_password},
    build_app_with_key,
    crypto::{EncryptionKey, encrypt},
};
use axum::{
    Router,
    body::{Body, to_bytes},
    http::{Request, StatusCode},
    response::Response,
};
use sqlx::{
    SqlitePool,
    sqlite::{SqliteConnectOptions, SqlitePoolOptions},
};
use tower::ServiceExt;

pub async fn app() -> Router {
    app_with_pool().await.0
}

pub async fn app_with_pool() -> (Router, SqlitePool) {
    let pool: SqlitePool = SqlitePoolOptions::new()
        .max_connections(1)
        .connect("sqlite::memory:")
        .await
        .expect("database should be available");

    sqlx::raw_sql(include_str!("../../../SQL/creacionTablas.sql"))
        .execute(&pool)
        .await
        .expect("schema should be created");

    let password_hash = hash_password("secret").expect("password should be hashed");
    let admin_id = "admin-user";
    sqlx::query("INSERT INTO Usuario (uuid, Usuario, Contrasena) VALUES (?, ?, ?)")
        .bind(admin_id)
        .bind("admin")
        .bind(password_hash)
        .execute(&pool)
        .await
        .expect("admin should be inserted");
    sqlx::query("INSERT INTO Tutor (idTutor, Usuario) VALUES (?, ?)")
        .bind(admin_id)
        .bind("admin")
        .execute(&pool)
        .await
        .expect("admin tutor record should be inserted");
    let key =
        EncryptionKey::from_hex("000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f")
            .expect("encryption key should be valid");
    let encrypted_photo = encrypt(b"admin-photo", &key).expect("photo should be encrypted");
    sqlx::query("UPDATE Usuario SET foto = ? WHERE uuid = ?")
        .bind(encrypted_photo)
        .bind(admin_id)
        .execute(&pool)
        .await
        .expect("photo should be stored");
    sqlx::query("INSERT INTO Administrador (idTutor) VALUES (?)")
        .bind(admin_id)
        .execute(&pool)
        .await
        .expect("administrator should be inserted");

    let student_hash = hash_password("student-secret").expect("password should be hashed");
    sqlx::query("INSERT INTO Usuario (uuid, Usuario, Contrasena) VALUES (?, ?, ?)")
        .bind("student-user")
        .bind("student")
        .bind(student_hash)
        .execute(&pool)
        .await
        .expect("student should be inserted");
    sqlx::query("INSERT INTO Alumno (idAlum, Usuario) VALUES (?, ?)")
        .bind("student-user")
        .bind("student")
        .execute(&pool)
        .await
        .expect("student role should be inserted");
    for (id, name) in [(1, "Primero"), (2, "Segundo")] {
        sqlx::query("INSERT INTO Clase (idClase, nombre) VALUES (?, ?)")
            .bind(id)
            .bind(name)
            .execute(&pool)
            .await
            .expect("class should be inserted");
    }
    sqlx::query("INSERT INTO Clase_Tiene_Alumno (idClase, idAlum) VALUES (?, ?)")
        .bind(1)
        .bind("student-user")
        .execute(&pool)
        .await
        .expect("student class should be inserted");

    let app = build_app_with_key(pool.clone(), key)
        .await
        .expect("application should be built");
    (app, pool)
}

pub async fn database() -> SqlitePool {
    let pool = SqlitePoolOptions::new()
        .max_connections(1)
        .connect_with(
            SqliteConnectOptions::new()
                .filename(":memory:")
                .foreign_keys(true),
        )
        .await
        .expect("database should be available");
    sqlx::raw_sql(include_str!("../../../SQL/creacionTablas.sql"))
        .execute(&pool)
        .await
        .expect("schema should be created");
    pool
}

pub async fn send(
    app: &Router,
    method: &str,
    uri: &str,
    token: Option<&str>,
    body: Option<&str>,
) -> Response {
    send_with_content_type(app, method, uri, token, body, "application/json").await
}

pub async fn send_with_content_type(
    app: &Router,
    method: &str,
    uri: &str,
    token: Option<&str>,
    body: Option<&str>,
    content_type: &str,
) -> Response {
    let mut request = Request::builder().method(method).uri(uri);
    if let Some(token) = token {
        request = request.header("authorization", format!("Bearer {token}"));
    }
    if body.is_some() {
        request = request.header("content-type", content_type);
    }
    let body = body.map_or_else(Body::empty, |body| Body::from(body.to_owned()));
    app.clone()
        .oneshot(request.body(body).expect("request should be valid"))
        .await
        .expect("request should complete")
}

pub async fn response_text(response: Response) -> String {
    String::from_utf8(
        to_bytes(response.into_body(), usize::MAX)
            .await
            .expect("response body should be readable")
            .to_vec(),
    )
    .expect("response body should be UTF-8")
}

pub async fn login_token(app: &Router, username: &str, password: &str) -> String {
    let response = send(
        app,
        "POST",
        "/auth/login",
        None,
        Some(&format!(
            r#"{{"username":"{username}","password":"{password}"}}"#
        )),
    )
    .await;
    assert_eq!(response.status(), StatusCode::OK);
    let body = response_text(response).await;
    serde_json::from_str::<LoginResponse>(&body)
        .expect("login response should be valid JSON")
        .token
}

pub async fn admin_token(app: &Router) -> String {
    login_token(app, "admin", "secret").await
}

pub async fn student_token(app: &Router) -> String {
    login_token(app, "student", "student-secret").await
}
