mod common;

use axum::http::StatusCode;

use common::{admin_token, app, app_with_pool, login_token, response_text, send, student_token};

async fn add_student(pool: &sqlx::SqlitePool, id: &str, username: &str, alias: Option<&str>) {
    sqlx::query("INSERT INTO Usuario (uuid, Usuario, Contrasena) VALUES (?, ?, 'hash')")
        .bind(id)
        .bind(username)
        .execute(pool)
        .await
        .expect("student user should be inserted");
    sqlx::query("INSERT INTO Alumno (idAlum, alias, Usuario) VALUES (?, ?, ?)")
        .bind(id)
        .bind(alias)
        .bind(username)
        .execute(pool)
        .await
        .expect("student should be inserted");
}

async fn insert_student_menu(pool: &sqlx::SqlitePool, id: &str, menu: &str) {
    sqlx::query("INSERT INTO Alumno_Menu (idAlum, idMenu) VALUES (?, ?)")
        .bind(id)
        .bind(menu)
        .execute(pool)
        .await
        .expect("student menu should be inserted");
}

#[tokio::test]
async fn listing_student_menus_requires_authentication() {
    let app = app().await;
    let response = send(&app, "GET", "/act/comedor", None, None).await;
    assert_eq!(response.status(), StatusCode::UNAUTHORIZED);
}

#[tokio::test]
async fn admin_can_list_student_menus_with_alias_and_username_fallback() {
    let (app, pool) = app_with_pool().await;
    let admin = admin_token(&app).await;
    add_student(&pool, "dave-id", "dave", Some("David")).await;
    add_student(&pool, "lucia-id", "lucia", Some("Lucía")).await;
    insert_student_menu(&pool, "lucia-id", "sin gluten").await;
    insert_student_menu(&pool, "student-user", "basica").await;

    let response = send(&app, "GET", "/act/comedor", Some(&admin), None).await;
    assert_eq!(response.status(), StatusCode::OK);
    let menus: serde_json::Value =
        serde_json::from_str(&response_text(response).await).expect("menu list should be JSON");
    assert_eq!(
        menus,
        serde_json::json!([
            {"id_alum": "dave-id", "id_menu": null, "alias": "David"},
            {"id_alum": "lucia-id", "id_menu": "sin gluten", "alias": "Lucía"},
            {"id_alum": "student-user", "id_menu": "basica", "alias": "student"}
        ])
    );
}

#[tokio::test]
async fn student_with_assigned_comedor_activity_can_list_student_menus() {
    let (app, pool) = app_with_pool().await;
    let admin = admin_token(&app).await;
    let student = student_token(&app).await;
    insert_student_menu(&pool, "student-user", "basica").await;

    assert_eq!(
        send(
            &app,
            "POST",
            "/alum/student-user/act",
            Some(&admin),
            Some(
                r#"{"tipo":"comedor","fecha_inicio":"2026-12-01T10:00:00","fecha_fin":"2026-12-01T11:00:00"}"#
            )
        )
        .await
        .status(),
        StatusCode::CREATED
    );

    let response = send(&app, "GET", "/act/comedor", Some(&student), None).await;
    assert_eq!(response.status(), StatusCode::OK);
    let menus: serde_json::Value =
        serde_json::from_str(&response_text(response).await).expect("menu list should be JSON");
    assert_eq!(
        menus,
        serde_json::json!([
            {"id_alum": "student-user", "id_menu": "basica", "alias": "student"}
        ])
    );
}

#[tokio::test]
async fn student_without_comedor_activity_cannot_list_student_menus() {
    let (app, pool) = app_with_pool().await;
    let admin = admin_token(&app).await;
    let student = student_token(&app).await;
    insert_student_menu(&pool, "student-user", "basica").await;

    assert_eq!(
        send(&app, "GET", "/act/comedor", Some(&student), None)
            .await
            .status(),
        StatusCode::FORBIDDEN
    );

    assert_eq!(
        send(
            &app,
            "POST",
            "/alum/student-user/act",
            Some(&admin),
            Some(
                r#"{"tipo":"personal","fecha_inicio":"2026-12-01T10:00:00","fecha_fin":"2026-12-01T11:00:00"}"#
            )
        )
        .await
        .status(),
        StatusCode::CREATED
    );
    assert_eq!(
        send(&app, "GET", "/act/comedor", Some(&student), None)
            .await
            .status(),
        StatusCode::FORBIDDEN
    );
}

#[tokio::test]
async fn non_admin_non_student_cannot_list_student_menus() {
    let app = app().await;
    let admin = admin_token(&app).await;
    assert_eq!(
        send(
            &app,
            "POST",
            "/users",
            Some(&admin),
            Some(r#"{"username":"familiar","password":"secret","role":"Familiar"}"#)
        )
        .await
        .status(),
        StatusCode::OK
    );
    let familiar = login_token(&app, "familiar", "secret").await;

    assert_eq!(
        send(&app, "GET", "/act/comedor", Some(&familiar), None)
            .await
            .status(),
        StatusCode::FORBIDDEN
    );
}

#[tokio::test]
async fn admin_can_assign_and_update_a_student_menu() {
    let (app, pool) = app_with_pool().await;
    let admin = admin_token(&app).await;

    assert_eq!(
        send(
            &app,
            "POST",
            "/act/comedor/student-user",
            Some(&admin),
            Some(r#"{"id_menu":" basica "}"#)
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );

    let menus = send(&app, "GET", "/act/comedor", Some(&admin), None).await;
    let menus: serde_json::Value =
        serde_json::from_str(&response_text(menus).await).expect("menu list should be JSON");
    assert_eq!(
        menus,
        serde_json::json!([
            {"id_alum": "student-user", "id_menu": "basica", "alias": "student"}
        ])
    );

    assert_eq!(
        send(
            &app,
            "POST",
            "/act/comedor/student-user",
            Some(&admin),
            Some(r#"{"id_menu":"sin gluten"}"#)
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );

    let menus = send(&app, "GET", "/act/comedor", Some(&admin), None).await;
    let menus: serde_json::Value =
        serde_json::from_str(&response_text(menus).await).expect("menu list should be JSON");
    assert_eq!(
        menus,
        serde_json::json!([
            {"id_alum": "student-user", "id_menu": "sin gluten", "alias": "student"}
        ])
    );
    let stored_rows: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM Alumno_Menu")
        .fetch_one(&pool)
        .await
        .expect("student menu rows should be countable");
    assert_eq!(stored_rows, 1);
}

#[tokio::test]
async fn assigning_a_student_menu_requires_admin_and_validates_input() {
    let (app, pool) = app_with_pool().await;
    let admin = admin_token(&app).await;
    let student = student_token(&app).await;
    assert_eq!(
        send(
            &app,
            "POST",
            "/users",
            Some(&admin),
            Some(r#"{"username":"familiar","password":"secret","role":"Familiar"}"#)
        )
        .await
        .status(),
        StatusCode::OK
    );
    let familiar = login_token(&app, "familiar", "secret").await;

    assert_eq!(
        send(
            &app,
            "POST",
            "/act/comedor/student-user",
            None,
            Some(r#"{"id_menu":"basica"}"#)
        )
        .await
        .status(),
        StatusCode::UNAUTHORIZED
    );
    for token in [&student, &familiar] {
        assert_eq!(
            send(
                &app,
                "POST",
                "/act/comedor/student-user",
                Some(token),
                Some(r#"{"id_menu":"basica"}"#)
            )
            .await
            .status(),
            StatusCode::FORBIDDEN
        );
    }

    for (uri, body, expected) in [
        (
            "/act/comedor/student-user",
            r#"{"id_menu":"   "}"#,
            StatusCode::BAD_REQUEST,
        ),
        (
            "/act/comedor/student-user",
            r#"{"id_menu":"missing"}"#,
            StatusCode::UNPROCESSABLE_ENTITY,
        ),
        (
            "/act/comedor/student-user",
            r#"{}"#,
            StatusCode::UNPROCESSABLE_ENTITY,
        ),
        (
            "/act/comedor/missing",
            r#"{"id_menu":"basica"}"#,
            StatusCode::NOT_FOUND,
        ),
        (
            "/act/comedor/admin-user",
            r#"{"id_menu":"basica"}"#,
            StatusCode::NOT_FOUND,
        ),
    ] {
        assert_eq!(
            send(&app, "POST", uri, Some(&admin), Some(body))
                .await
                .status(),
            expected,
            "POST {uri} with {body}"
        );
    }

    let stored_rows: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM Alumno_Menu")
        .fetch_one(&pool)
        .await
        .expect("student menu rows should be countable");
    assert_eq!(stored_rows, 0);
}

#[tokio::test]
async fn student_menus_can_be_filtered_by_class() {
    let (app, pool) = app_with_pool().await;
    let admin = admin_token(&app).await;
    add_student(&pool, "lucia-id", "lucia", Some("Lucía")).await;
    insert_student_menu(&pool, "student-user", "basica").await;
    insert_student_menu(&pool, "lucia-id", "sin gluten").await;
    sqlx::query("INSERT INTO Clase_Tiene_Alumno (idClase, idAlum) VALUES (2, 'lucia-id')")
        .execute(&pool)
        .await
        .expect("class membership should be inserted");

    let class_one = send(&app, "GET", "/act/comedor?clase=1", Some(&admin), None).await;
    assert_eq!(class_one.status(), StatusCode::OK);
    let class_one: serde_json::Value =
        serde_json::from_str(&response_text(class_one).await).expect("menu list should be JSON");
    assert_eq!(
        class_one,
        serde_json::json!([
            {"id_alum": "student-user", "id_menu": "basica", "alias": "student"}
        ])
    );

    let class_two = send(&app, "GET", "/act/comedor?clase=2", Some(&admin), None).await;
    assert_eq!(class_two.status(), StatusCode::OK);
    let class_two: serde_json::Value =
        serde_json::from_str(&response_text(class_two).await).expect("menu list should be JSON");
    assert_eq!(
        class_two,
        serde_json::json!([
            {"id_alum": "lucia-id", "id_menu": "sin gluten", "alias": "Lucía"}
        ])
    );

    let missing_class = send(&app, "GET", "/act/comedor?clase=999", Some(&admin), None).await;
    assert_eq!(missing_class.status(), StatusCode::OK);
    let missing_class: serde_json::Value =
        serde_json::from_str(&response_text(missing_class).await)
            .expect("menu list should be JSON");
    assert_eq!(missing_class, serde_json::json!([]));

    let all = send(&app, "GET", "/act/comedor", Some(&admin), None).await;
    assert_eq!(all.status(), StatusCode::OK);
    let all: serde_json::Value =
        serde_json::from_str(&response_text(all).await).expect("menu list should be JSON");
    assert_eq!(all.as_array().map(Vec::len), Some(2));
}

#[tokio::test]
async fn student_with_comedor_activity_can_assign_and_update_student_menu() {
    let (app, pool) = app_with_pool().await;
    let admin = admin_token(&app).await;
    let student = student_token(&app).await;
    add_student(&pool, "lucia-id", "lucia", Some("Lucía")).await;
    sqlx::query("INSERT INTO Clase_Tiene_Alumno (idClase, idAlum) VALUES (2, 'lucia-id')")
        .execute(&pool)
        .await
        .expect("class membership should be inserted");

    assert_eq!(
        send(
            &app,
            "POST",
            "/alum/student-user/act",
            Some(&admin),
            Some(
                r#"{"tipo":"comedor","fecha_inicio":"2026-12-01T10:00:00","fecha_fin":"2026-12-01T11:00:00"}"#
            )
        )
        .await
        .status(),
        StatusCode::CREATED
    );

    assert_eq!(
        send(
            &app,
            "POST",
            "/act/comedor/lucia-id",
            Some(&student),
            Some(r#"{"id_menu":"basica"}"#)
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        send(
            &app,
            "POST",
            "/act/comedor/lucia-id",
            Some(&student),
            Some(r#"{"id_menu":"sin gluten"}"#)
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );

    let menus = send(&app, "GET", "/act/comedor?clase=2", Some(&student), None).await;
    assert_eq!(menus.status(), StatusCode::OK);
    let menus: serde_json::Value =
        serde_json::from_str(&response_text(menus).await).expect("menu list should be JSON");
    assert_eq!(
        menus,
        serde_json::json!([
            {"id_alum": "lucia-id", "id_menu": "sin gluten", "alias": "Lucía"}
        ])
    );
}
