use api::{
    admin::dto::GetUsersResponse,
    auth::{dto::LoginResponse, password::hash_password},
    build_app_with_key,
    crypto::EncryptionKey,
};
use axum::{
    body::{Body, to_bytes},
    http::{Request, StatusCode},
};
use sqlx::{SqlitePool, sqlite::SqlitePoolOptions};
use tower::ServiceExt;

async fn app() -> axum::Router {
    let pool: SqlitePool = SqlitePoolOptions::new()
        .max_connections(1)
        .connect("sqlite::memory:")
        .await
        .expect("database should be available");

    sqlx::raw_sql(include_str!("../../SQL/creacionTablas.sql"))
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
        .expect("user should be inserted");
    sqlx::query("INSERT INTO Tutor (idTutor, Usuario) VALUES (?, ?)")
        .bind(admin_id)
        .bind("admin")
        .execute(&pool)
        .await
        .expect("tutor should be inserted");
    sqlx::query("INSERT INTO Administrador (idTutor) VALUES (?)")
        .bind(admin_id)
        .execute(&pool)
        .await
        .expect("administrator should be inserted");

    let key =
        EncryptionKey::from_hex("000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f")
            .expect("encryption key should be valid");
    build_app_with_key(pool, key)
        .await
        .expect("application should be built")
}

async fn response_text(response: axum::response::Response) -> String {
    String::from_utf8(
        to_bytes(response.into_body(), usize::MAX)
            .await
            .expect("response body should be readable")
            .to_vec(),
    )
    .expect("response body should be UTF-8")
}

async fn admin_token(app: &axum::Router) -> String {
    let login = app
        .clone()
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/auth/login")
                .header("content-type", "application/json")
                .body(Body::from(r#"{"username":"admin","password":"secret"}"#))
                .expect("login request should be valid"),
        )
        .await
        .expect("login request should succeed");
    let login_body = response_text(login).await;
    serde_json::from_str::<LoginResponse>(&login_body)
        .expect("login response should be valid JSON")
        .token
}

#[tokio::test]
async fn admin_routes_use_admin_prefix_and_require_authentication() {
    let app = app().await;

    for uri in ["/admin/get_users", "/admin/create_user"] {
        let mut request = Request::builder().uri(uri);
        if uri.ends_with("create_user") {
            request = request
                .header("content-type", "application/json")
                .method("POST");
        }
        let response = app
            .clone()
            .oneshot(
                request
                    .body(if uri.ends_with("create_user") {
                        Body::from(r#"{"username":"created","password":"secret","role":"Alumno"}"#)
                    } else {
                        Body::empty()
                    })
                    .expect("request should be valid"),
            )
            .await
            .expect("request should succeed");
        assert_eq!(response.status(), StatusCode::UNAUTHORIZED);
    }

    for uri in ["/auth/get_users", "/auth/create_user"] {
        let response = app
            .clone()
            .oneshot(
                Request::builder()
                    .uri(uri)
                    .body(Body::empty())
                    .expect("request should be valid"),
            )
            .await
            .expect("request should succeed");
        assert_eq!(response.status(), StatusCode::NOT_FOUND);
    }
}

#[tokio::test]
async fn admin_get_users_and_create_user_routes_work() {
    let app = app().await;
    let token = admin_token(&app).await;

    let users = app
        .clone()
        .oneshot(
            Request::builder()
                .uri("/admin/get_users")
                .header("authorization", format!("Bearer {token}"))
                .body(Body::empty())
                .expect("get users request should be valid"),
        )
        .await
        .expect("get users request should succeed");
    assert_eq!(users.status(), StatusCode::OK);
    let users: Vec<GetUsersResponse> =
        serde_json::from_str(&response_text(users).await).expect("users response should be valid");
    assert_eq!(users.len(), 1);
    assert_eq!(users[0].username, "admin");

    let created = app
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/admin/create_user")
                .header("authorization", format!("Bearer {token}"))
                .header("content-type", "application/json")
                .body(Body::from(
                    r#"{"username":"created","password":"secret","role":"Alumno","class":"1"}"#,
                ))
                .expect("create user request should be valid"),
        )
        .await
        .expect("create user request should succeed");
    assert_eq!(created.status(), StatusCode::OK);
}

#[tokio::test]
/// Comprueba el flujo HTTP completo de login, sesión actual y logout.
async fn authentication_flow() {
    let app = app().await;

    let health = app
        .clone()
        .oneshot(
            Request::builder()
                .uri("/health")
                .body(Body::empty())
                .expect("health request should be valid"),
        )
        .await
        .expect("health request should succeed");
    assert_eq!(health.status(), StatusCode::OK);
    assert_eq!(response_text(health).await, "OK");

    let login = app
        .clone()
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/auth/login")
                .header("content-type", "application/json")
                .body(Body::from(r#"{"username":"admin","password":"secret"}"#))
                .expect("login request should be valid"),
        )
        .await
        .expect("login request should succeed");
    assert_eq!(login.status(), StatusCode::OK);
    let login_body = response_text(login).await;
    let login_response: LoginResponse =
        serde_json::from_str(&login_body).expect("login response should be valid JSON");
    assert_eq!(login_response.token_type, "Bearer");

    let me = app
        .clone()
        .oneshot(
            Request::builder()
                .uri("/auth/me")
                .header("authorization", format!("Bearer {}", login_response.token))
                .body(Body::empty())
                .expect("me request should be valid"),
        )
        .await
        .expect("me request should succeed");
    assert_eq!(me.status(), StatusCode::OK);
    assert!(response_text(me).await.contains(r#""isAdmin":true"#));

    let logout = app
        .clone()
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/auth/logout")
                .header("authorization", format!("Bearer {}", login_response.token))
                .body(Body::empty())
                .expect("logout request should be valid"),
        )
        .await
        .expect("logout request should succeed");
    assert_eq!(logout.status(), StatusCode::NO_CONTENT);

    let after_logout = app
        .oneshot(
            Request::builder()
                .uri("/auth/me")
                .header("authorization", format!("Bearer {}", login_response.token))
                .body(Body::empty())
                .expect("post-logout request should be valid"),
        )
        .await
        .expect("post-logout request should succeed");
    assert_eq!(after_logout.status(), StatusCode::UNAUTHORIZED);
}
