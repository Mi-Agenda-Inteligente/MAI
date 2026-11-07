use api::{
    auth::{dto::LoginResponse, password::hash_password},
    build_app_with_key,
    crypto::{EncryptionKey, encrypt},
    users::dto::GetUsersResponse,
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
    sqlx::query("INSERT INTO Clase (idClase, nombre) VALUES (?, ?)")
        .bind(1)
        .bind("Primero")
        .execute(&pool)
        .await
        .expect("class should be inserted");
    sqlx::query("INSERT INTO Clase (idClase, nombre) VALUES (?, ?)")
        .bind(2)
        .bind("Segundo")
        .execute(&pool)
        .await
        .expect("second class should be inserted");
    sqlx::query("INSERT INTO Clase_Tiene_Alumno (idClase, idAlum) VALUES (?, ?)")
        .bind(1)
        .bind("student-user")
        .execute(&pool)
        .await
        .expect("student class should be inserted");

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

async fn login_token(app: &axum::Router, username: &str, password: &str) -> String {
    let login = app
        .clone()
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/auth/login")
                .header("content-type", "application/json")
                .body(Body::from(format!(
                    r#"{{"username":"{username}","password":"{password}"}}"#
                )))
                .expect("login request should be valid"),
        )
        .await
        .expect("login request should succeed");
    assert_eq!(login.status(), StatusCode::OK);
    let login_body = response_text(login).await;
    serde_json::from_str::<LoginResponse>(&login_body)
        .expect("login response should be valid JSON")
        .token
}

async fn admin_token(app: &axum::Router) -> String {
    login_token(app, "admin", "secret").await
}

fn bearer(token: &str) -> String {
    format!("Bearer {token}")
}

#[tokio::test]
async fn user_routes_require_authentication() {
    let app = app().await;

    for (method, body) in [
        ("GET", Body::empty()),
        (
            "POST",
            Body::from(r#"{"username":"created","password":"secret","role":"Alumno"}"#),
        ),
    ] {
        let request = Request::builder()
            .method(method)
            .uri("/users")
            .header("content-type", "application/json");
        let response = app
            .clone()
            .oneshot(request.body(body).expect("request should be valid"))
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
                .uri("/users")
                .header("authorization", format!("Bearer {token}"))
                .body(Body::empty())
                .expect("get users request should be valid"),
        )
        .await
        .expect("get users request should succeed");
    assert_eq!(users.status(), StatusCode::OK);
    let users: Vec<GetUsersResponse> =
        serde_json::from_str(&response_text(users).await).expect("users response should be valid");
    assert_eq!(users.len(), 2);
    assert_eq!(users[0].username, "admin");

    let filtered = app
        .clone()
        .oneshot(
            Request::builder()
                .uri("/users?username=student&role=Alumno")
                .header("authorization", format!("Bearer {token}"))
                .body(Body::empty())
                .expect("filtered users request should be valid"),
        )
        .await
        .expect("filtered users request should succeed");
    assert_eq!(filtered.status(), StatusCode::OK);
    let filtered: Vec<GetUsersResponse> = serde_json::from_str(&response_text(filtered).await)
        .expect("filtered users response should be valid");
    assert_eq!(filtered.len(), 1);
    assert_eq!(filtered[0].username, "student");

    let assigned = app
        .clone()
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/alum")
                .header("authorization", bearer(&token))
                .header("content-type", "application/json")
                .body(Body::from(
                    r#"{"student_id":"student-user","tutor_id":"admin-user"}"#,
                ))
                .expect("student assignment request should be valid"),
        )
        .await
        .expect("student assignment request should succeed");
    assert_eq!(assigned.status(), StatusCode::NO_CONTENT);

    let assigned_again = app
        .clone()
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/alum")
                .header("authorization", bearer(&token))
                .header("content-type", "application/json")
                .body(Body::from(
                    r#"{"student_id":"student-user","tutor_id":"admin-user"}"#,
                ))
                .expect("repeated student assignment request should be valid"),
        )
        .await
        .expect("repeated student assignment request should succeed");
    assert_eq!(assigned_again.status(), StatusCode::NO_CONTENT);

    let tutor_created = app
        .clone()
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/users")
                .header("authorization", bearer(&token))
                .header("content-type", "application/json")
                .body(Body::from(
                    r#"{"username":"familiar","password":"secret","role":"Familiar"}"#,
                ))
                .expect("tutor creation request should be valid"),
        )
        .await
        .expect("tutor creation request should succeed");
    assert_eq!(tutor_created.status(), StatusCode::OK);

    let duplicate_username = app
        .clone()
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/users")
                .header("authorization", bearer(&token))
                .header("content-type", "application/json")
                .body(Body::from(
                    r#"{"username":"familiar","password":"secret","role":"Familiar"}"#,
                ))
                .expect("duplicate user creation request should be valid"),
        )
        .await
        .expect("duplicate user creation request should succeed");
    assert_eq!(duplicate_username.status(), StatusCode::CONFLICT);

    let student_without_class = app
        .clone()
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/users")
                .header("authorization", bearer(&token))
                .header("content-type", "application/json")
                .body(Body::from(
                    r#"{"username":"without-class","password":"secret","role":"Alumno","class":"1"}"#,
                ))
                .expect("student creation request should be valid"),
        )
        .await
        .expect("student creation request should succeed");
    assert_eq!(student_without_class.status(), StatusCode::OK);
    let created_student = app
        .clone()
        .oneshot(
            Request::builder()
                .uri("/users?username=without-class")
                .header("authorization", bearer(&token))
                .body(Body::empty())
                .expect("created student query should be valid"),
        )
        .await
        .expect("created student query should succeed");
    assert_eq!(created_student.status(), StatusCode::OK);
    let created_student: serde_json::Value =
        serde_json::from_str(&response_text(created_student).await)
            .expect("created student response should be valid JSON");
    assert_eq!(created_student.as_array().map(Vec::len), Some(1));
    assert!(created_student[0]["class"].is_null());

    let admin_students = app
        .clone()
        .oneshot(
            Request::builder()
                .uri("/alum")
                .header("authorization", bearer(&token))
                .body(Body::empty())
                .expect("admin student list request should be valid"),
        )
        .await
        .expect("admin student list request should succeed");
    assert_eq!(admin_students.status(), StatusCode::OK);
    let admin_students: Vec<GetUsersResponse> =
        serde_json::from_str(&response_text(admin_students).await)
            .expect("admin student list response should be valid");
    assert!(
        admin_students
            .iter()
            .all(|student| student.username != "without-class")
    );

    let professor_created = app
        .clone()
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/users")
                .header("authorization", bearer(&token))
                .header("content-type", "application/json")
                .body(Body::from(
                    r#"{"username":"professor","password":"secret","role":"Profesor"}"#,
                ))
                .expect("professor creation request should be valid"),
        )
        .await
        .expect("professor creation request should succeed");
    assert_eq!(professor_created.status(), StatusCode::OK);
    let professor_token = login_token(&app, "professor", "secret").await;

    let forbidden_non_student = app
        .clone()
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/users")
                .header("authorization", bearer(&professor_token))
                .header("content-type", "application/json")
                .body(Body::from(
                    r#"{"username":"forbidden-user","password":"secret","role":"Familiar"}"#,
                ))
                .expect("professor user creation request should be valid"),
        )
        .await
        .expect("professor user creation request should succeed");
    assert_eq!(forbidden_non_student.status(), StatusCode::FORBIDDEN);

    let created_student = app
        .clone()
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/users")
                .header("authorization", bearer(&professor_token))
                .header("content-type", "application/json")
                .body(Body::from(
                    r#"{"username":"professor-student","password":"secret"}"#,
                ))
                .expect("student creation request should be valid"),
        )
        .await
        .expect("student creation request should succeed");
    assert_eq!(created_student.status(), StatusCode::OK);

    let professor_students = app
        .clone()
        .oneshot(
            Request::builder()
                .uri("/alum")
                .header("authorization", bearer(&professor_token))
                .body(Body::empty())
                .expect("professor student list request should be valid"),
        )
        .await
        .expect("professor student list request should succeed");
    assert_eq!(professor_students.status(), StatusCode::OK);
    let professor_students: Vec<GetUsersResponse> =
        serde_json::from_str(&response_text(professor_students).await)
            .expect("professor student list response should be valid");
    assert_eq!(professor_students.len(), 1);
    assert_eq!(professor_students[0].username, "professor-student");

    let tutor_token = login_token(&app, "familiar", "secret").await;
    let forbidden_assignment = app
        .clone()
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/alum")
                .header("authorization", bearer(&tutor_token))
                .header("content-type", "application/json")
                .body(Body::from(
                    r#"{"student_id":"student-user","tutor_id":"familiar"}"#,
                ))
                .expect("tutor assignment request should be valid"),
        )
        .await
        .expect("tutor assignment request should succeed");
    assert_eq!(forbidden_assignment.status(), StatusCode::FORBIDDEN);

    let activity = app
        .clone()
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/alum/student-user/act")
                .header("authorization", bearer(&token))
                .header("content-type", "application/json")
                .body(Body::from(
                    r#"{"fecha":"2026-11-03","hora_inicio":"10:00","hora_final":"11:00","descripcion":"Actividad inicial"}"#,
                ))
                .expect("activity creation request should be valid"),
        )
        .await
        .expect("activity creation request should succeed");
    assert_eq!(activity.status(), StatusCode::CREATED);
    let activity: serde_json::Value =
        serde_json::from_str(&response_text(activity).await).expect("activity should be valid");
    let activity_id = activity["id"]
        .as_i64()
        .expect("activity id should be present");

    let activities = app
        .clone()
        .oneshot(
            Request::builder()
                .uri("/alum/student-user/act")
                .header("authorization", bearer(&token))
                .body(Body::empty())
                .expect("activities request should be valid"),
        )
        .await
        .expect("activities request should succeed");
    assert_eq!(activities.status(), StatusCode::OK);
    assert_eq!(
        serde_json::from_str::<Vec<serde_json::Value>>(&response_text(activities).await)
            .expect("activities should be valid")
            .len(),
        1
    );

    let updated_activity = app
        .clone()
        .oneshot(
            Request::builder()
                .method("POST")
                .uri(format!("/alum/student-user/act/{activity_id}"))
                .header("authorization", bearer(&token))
                .header("content-type", "application/json")
                .body(Body::from(
                    r#"{"fecha":"2026-11-04","hora_inicio":"12:00","hora_final":"13:00","descripcion":"Actividad modificada"}"#,
                ))
                .expect("activity update request should be valid"),
        )
        .await
        .expect("activity update request should succeed");
    assert_eq!(updated_activity.status(), StatusCode::OK);

    let activity_student_token = login_token(&app, "student", "student-secret").await;
    let activity_details = app
        .clone()
        .oneshot(
            Request::builder()
                .uri(format!("/alum/student-user/act/{activity_id}"))
                .header("authorization", bearer(&activity_student_token))
                .body(Body::empty())
                .expect("activity details request should be valid"),
        )
        .await
        .expect("activity details request should succeed");
    assert_eq!(activity_details.status(), StatusCode::OK);

    let forbidden_activity_deletion = app
        .clone()
        .oneshot(
            Request::builder()
                .method("DELETE")
                .uri(format!("/alum/student-user/act/{activity_id}"))
                .header("authorization", bearer(&tutor_token))
                .body(Body::empty())
                .expect("activity deletion request should be valid"),
        )
        .await
        .expect("activity deletion request should succeed");
    assert_eq!(forbidden_activity_deletion.status(), StatusCode::FORBIDDEN);

    let deleted_activity = app
        .clone()
        .oneshot(
            Request::builder()
                .method("DELETE")
                .uri(format!("/alum/student-user/act/{activity_id}"))
                .header("authorization", bearer(&token))
                .body(Body::empty())
                .expect("activity deletion request should be valid"),
        )
        .await
        .expect("activity deletion request should succeed");
    assert_eq!(deleted_activity.status(), StatusCode::NO_CONTENT);

    let missing_activity = app
        .clone()
        .oneshot(
            Request::builder()
                .uri(format!("/alum/student-user/act/{activity_id}"))
                .header("authorization", bearer(&token))
                .body(Body::empty())
                .expect("activity details request should be valid"),
        )
        .await
        .expect("activity details request should succeed");
    assert_eq!(missing_activity.status(), StatusCode::NOT_FOUND);

    let tutor_students = app
        .clone()
        .oneshot(
            Request::builder()
                .uri("/alum")
                .header("authorization", bearer(&token))
                .body(Body::empty())
                .expect("student list request should be valid"),
        )
        .await
        .expect("student list request should succeed");
    assert_eq!(tutor_students.status(), StatusCode::OK);
    let tutor_students: Vec<GetUsersResponse> =
        serde_json::from_str(&response_text(tutor_students).await)
            .expect("student list response should be valid");
    assert_eq!(tutor_students[0].id, "student-user");

    let tutor_user = app
        .clone()
        .oneshot(
            Request::builder()
                .uri("/users/student-user")
                .header("authorization", bearer(&token))
                .body(Body::empty())
                .expect("tutor user request should be valid"),
        )
        .await
        .expect("tutor user request should succeed");
    assert_eq!(tutor_user.status(), StatusCode::OK);

    let user = app
        .clone()
        .oneshot(
            Request::builder()
                .uri("/users/admin-user")
                .header("authorization", format!("Bearer {token}"))
                .body(Body::empty())
                .expect("get user request should be valid"),
        )
        .await
        .expect("get user request should succeed");
    assert_eq!(user.status(), StatusCode::OK);
    let user: serde_json::Value =
        serde_json::from_str(&response_text(user).await).expect("user response should be valid");
    assert_eq!(user["id"], "admin-user");
    assert_eq!(user["username"], "admin");
    assert_eq!(user["foto"], "YWRtaW4tcGhvdG8=");

    let mut student_token = login_token(&app, "student", "student-secret").await;
    let own_user = app
        .clone()
        .oneshot(
            Request::builder()
                .uri("/users/student-user")
                .header("authorization", format!("Bearer {student_token}"))
                .body(Body::empty())
                .expect("own user request should be valid"),
        )
        .await
        .expect("own user request should succeed");
    assert_eq!(own_user.status(), StatusCode::OK);

    let other_user = app
        .clone()
        .oneshot(
            Request::builder()
                .uri("/users/admin-user")
                .header("authorization", format!("Bearer {student_token}"))
                .body(Body::empty())
                .expect("other user request should be valid"),
        )
        .await
        .expect("other user request should succeed");
    assert_eq!(other_user.status(), StatusCode::FORBIDDEN);

    let updated = app
        .clone()
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/users/student-user")
                .header("authorization", format!("Bearer {token}"))
                .header("content-type", "application/json")
                .body(Body::from(r#"{"username":"updated-student"}"#))
                .expect("update user request should be valid"),
        )
        .await
        .expect("update user request should succeed");
    assert_eq!(updated.status(), StatusCode::NO_CONTENT);
    student_token = login_token(&app, "updated-student", "student-secret").await;

    let update_class = app
        .clone()
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/users/student-user")
                .header("authorization", bearer(&token))
                .header("content-type", "application/json")
                .body(Body::from(r#"{"class":"2"}"#))
                .expect("update user request should be valid"),
        )
        .await
        .expect("update user request should succeed");
    assert_eq!(update_class.status(), StatusCode::NO_CONTENT);

    let student = app
        .clone()
        .oneshot(
            Request::builder()
                .uri("/users/student-user")
                .header("authorization", bearer(&token))
                .body(Body::empty())
                .expect("student request should be valid"),
        )
        .await
        .expect("student request should succeed");
    let student: serde_json::Value = serde_json::from_str(&response_text(student).await)
        .expect("student response should be valid JSON");
    assert_eq!(student["class"], "Segundo");

    let student_update = app
        .clone()
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/users/student-user")
                .header("authorization", format!("Bearer {student_token}"))
                .header("content-type", "application/json")
                .body(Body::from(r#"{"class":"2"}"#))
                .expect("student update request should be valid"),
        )
        .await
        .expect("student update request should succeed");
    assert_eq!(student_update.status(), StatusCode::FORBIDDEN);

    let admin_password_update = app
        .clone()
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/users/student-user/password")
                .header("authorization", format!("Bearer {token}"))
                .header("content-type", "application/json")
                .body(Body::from(r#"{"new_password":"admin-set-secret"}"#))
                .expect("admin password request should be valid"),
        )
        .await
        .expect("admin password request should succeed");
    assert_eq!(admin_password_update.status(), StatusCode::NO_CONTENT);
    student_token = login_token(&app, "updated-student", "admin-set-secret").await;

    let missing_current_password = app
        .clone()
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/users/student-user/password")
                .header("authorization", format!("Bearer {student_token}"))
                .header("content-type", "application/json")
                .body(Body::from(r#"{"new_password":"student-new-secret"}"#))
                .expect("password request should be valid"),
        )
        .await
        .expect("password request should succeed");
    assert_eq!(missing_current_password.status(), StatusCode::BAD_REQUEST);

    let own_password_update = app
        .clone()
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/users/student-user/password")
                .header("authorization", format!("Bearer {student_token}"))
                .header("content-type", "application/json")
                .body(Body::from(
                    r#"{"current_password":"admin-set-secret","new_password":"student-new-secret"}"#,
                ))
                .expect("own password request should be valid"),
        )
        .await
        .expect("own password request should succeed");
    assert_eq!(own_password_update.status(), StatusCode::NO_CONTENT);
    let _ = login_token(&app, "updated-student", "student-new-secret").await;

    let created = app
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/users")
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
async fn admin_can_change_roles_without_removing_last_admin() {
    let app = app().await;
    let admin_token = admin_token(&app).await;
    let student_token = login_token(&app, "student", "student-secret").await;

    let forbidden = app
        .clone()
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/users/student-user/role")
                .header("authorization", format!("Bearer {student_token}"))
                .header("content-type", "application/json")
                .body(Body::from(r#"{"role":"Profesor"}"#))
                .expect("role request should be valid"),
        )
        .await
        .expect("role request should succeed");
    assert_eq!(forbidden.status(), StatusCode::FORBIDDEN);

    let promoted = app
        .clone()
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/users/student-user/role")
                .header("authorization", format!("Bearer {admin_token}"))
                .header("content-type", "application/json")
                .body(Body::from(r#"{"role":"Profesor"}"#))
                .expect("role request should be valid"),
        )
        .await
        .expect("role request should succeed");
    assert_eq!(promoted.status(), StatusCode::NO_CONTENT);

    let promoted_user = app
        .clone()
        .oneshot(
            Request::builder()
                .uri("/users/student-user")
                .header("authorization", bearer(&admin_token))
                .body(Body::empty())
                .expect("promoted user request should be valid"),
        )
        .await
        .expect("promoted user request should succeed");
    assert_eq!(promoted_user.status(), StatusCode::OK);
    let promoted_user: serde_json::Value =
        serde_json::from_str(&response_text(promoted_user).await)
            .expect("promoted user response should be valid");
    assert_eq!(promoted_user["role"], "Profesor");
    assert!(promoted_user["class"].is_null());

    let converted_to_student = app
        .clone()
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/users/student-user/role")
                .header("authorization", bearer(&admin_token))
                .header("content-type", "application/json")
                .body(Body::from(r#"{"role":"Alumno"}"#))
                .expect("role request should be valid"),
        )
        .await
        .expect("role request should succeed");
    assert_eq!(converted_to_student.status(), StatusCode::NO_CONTENT);

    let converted_student = app
        .clone()
        .oneshot(
            Request::builder()
                .uri("/users/student-user")
                .header("authorization", bearer(&admin_token))
                .body(Body::empty())
                .expect("converted student request should be valid"),
        )
        .await
        .expect("converted student request should succeed");
    assert_eq!(converted_student.status(), StatusCode::OK);
    let converted_student: serde_json::Value =
        serde_json::from_str(&response_text(converted_student).await)
            .expect("converted student response should be valid");
    assert_eq!(converted_student["role"], "Alumno");
    assert!(converted_student["class"].is_null());

    let demoted = app
        .clone()
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/users/student-user/role")
                .header("authorization", format!("Bearer {admin_token}"))
                .header("content-type", "application/json")
                .body(Body::from(r#"{"role":"Familiar"}"#))
                .expect("role request should be valid"),
        )
        .await
        .expect("role request should succeed");
    assert_eq!(demoted.status(), StatusCode::NO_CONTENT);

    let last_admin = app
        .oneshot(
            Request::builder()
                .method("POST")
                .uri("/users/admin-user/role")
                .header("authorization", format!("Bearer {admin_token}"))
                .header("content-type", "application/json")
                .body(Body::from(r#"{"role":"Familiar"}"#))
                .expect("role request should be valid"),
        )
        .await
        .expect("role request should succeed");
    assert_eq!(last_admin.status(), StatusCode::CONFLICT);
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
