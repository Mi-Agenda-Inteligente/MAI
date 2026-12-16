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

async fn insert_delivered_menu(pool: &sqlx::SqlitePool, id: &str, entregado: bool) {
    sqlx::query("INSERT INTO Menu_entregado (idAlum, entregado) VALUES (?, ?)")
        .bind(id)
        .bind(entregado)
        .execute(pool)
        .await
        .expect("delivered menu should be inserted");
}

async fn give_activity(app: &axum::Router, admin: &str, activity_type: &str) {
    assert_eq!(
        send(
            app,
            "POST",
            "/alum/student-user/act",
            Some(admin),
            Some(&format!(
                r#"{{"tipo":"{activity_type}","fecha_inicio":"2026-12-01T10:00:00","fecha_fin":"2026-12-01T11:00:00"}}"#
            ))
        )
        .await
        .status(),
        StatusCode::CREATED
    );
}

#[tokio::test]
async fn delivered_menus_require_authentication() {
    let app = app().await;
    assert_eq!(
        send(&app, "GET", "/act/menu", None, None).await.status(),
        StatusCode::UNAUTHORIZED
    );
    assert_eq!(
        send(
            &app,
            "POST",
            "/act/menu/student-user",
            None,
            Some(r#"{"entregado":true}"#)
        )
        .await
        .status(),
        StatusCode::UNAUTHORIZED
    );
}

#[tokio::test]
async fn admin_can_list_delivered_menus_with_alias_and_username_fallback() {
    let (app, pool) = app_with_pool().await;
    let admin = admin_token(&app).await;
    add_student(&pool, "dave-id", "dave", Some("David")).await;
    add_student(&pool, "lucia-id", "lucia", Some("Lucía")).await;
    insert_delivered_menu(&pool, "lucia-id", true).await;
    insert_delivered_menu(&pool, "student-user", false).await;

    let response = send(&app, "GET", "/act/menu", Some(&admin), None).await;
    assert_eq!(response.status(), StatusCode::OK);
    let menus: serde_json::Value =
        serde_json::from_str(&response_text(response).await).expect("menu list should be JSON");
    assert_eq!(
        menus,
        serde_json::json!([
            {"id_alum": "dave-id", "entregado": null, "alias": "David"},
            {"id_alum": "lucia-id", "entregado": true, "alias": "Lucía"},
            {"id_alum": "student-user", "entregado": false, "alias": "student"}
        ])
    );
}

#[tokio::test]
async fn delivered_menus_can_be_filtered_by_class() {
    let (app, pool) = app_with_pool().await;
    let admin = admin_token(&app).await;
    add_student(&pool, "lucia-id", "lucia", Some("Lucía")).await;
    insert_delivered_menu(&pool, "student-user", true).await;
    insert_delivered_menu(&pool, "lucia-id", false).await;
    sqlx::query("INSERT INTO Clase_Tiene_Alumno (idClase, idAlum) VALUES (2, 'lucia-id')")
        .execute(&pool)
        .await
        .expect("class membership should be inserted");

    let class_one = send(&app, "GET", "/act/menu?clase=1", Some(&admin), None).await;
    assert_eq!(class_one.status(), StatusCode::OK);
    let class_one: serde_json::Value =
        serde_json::from_str(&response_text(class_one).await).expect("menu list should be JSON");
    assert_eq!(
        class_one,
        serde_json::json!([
            {"id_alum": "student-user", "entregado": true, "alias": "student"}
        ])
    );

    let class_two = send(&app, "GET", "/act/menu?clase=2", Some(&admin), None).await;
    assert_eq!(class_two.status(), StatusCode::OK);
    let class_two: serde_json::Value =
        serde_json::from_str(&response_text(class_two).await).expect("menu list should be JSON");
    assert_eq!(
        class_two,
        serde_json::json!([
            {"id_alum": "lucia-id", "entregado": false, "alias": "Lucía"}
        ])
    );

    let missing_class = send(&app, "GET", "/act/menu?clase=999", Some(&admin), None).await;
    assert_eq!(missing_class.status(), StatusCode::OK);
    let missing_class: serde_json::Value =
        serde_json::from_str(&response_text(missing_class).await)
            .expect("menu list should be JSON");
    assert_eq!(missing_class, serde_json::json!([]));
}

#[tokio::test]
async fn admin_can_set_and_update_delivered_menu() {
    let (app, pool) = app_with_pool().await;
    let admin = admin_token(&app).await;

    assert_eq!(
        send(
            &app,
            "POST",
            "/act/menu/student-user",
            Some(&admin),
            Some(r#"{"entregado":true}"#)
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );

    let menus = send(&app, "GET", "/act/menu", Some(&admin), None).await;
    let menus: serde_json::Value =
        serde_json::from_str(&response_text(menus).await).expect("menu list should be JSON");
    assert_eq!(
        menus,
        serde_json::json!([
            {"id_alum": "student-user", "entregado": true, "alias": "student"}
        ])
    );

    assert_eq!(
        send(
            &app,
            "POST",
            "/act/menu/student-user",
            Some(&admin),
            Some(r#"{"entregado":false}"#)
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );

    let menus = send(&app, "GET", "/act/menu", Some(&admin), None).await;
    let menus: serde_json::Value =
        serde_json::from_str(&response_text(menus).await).expect("menu list should be JSON");
    assert_eq!(
        menus,
        serde_json::json!([
            {"id_alum": "student-user", "entregado": false, "alias": "student"}
        ])
    );
    let stored_rows: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM Menu_entregado")
        .fetch_one(&pool)
        .await
        .expect("delivered menu rows should be countable");
    assert_eq!(stored_rows, 1);
}

#[tokio::test]
async fn setting_delivered_menu_validates_input_and_student() {
    let (app, pool) = app_with_pool().await;
    let admin = admin_token(&app).await;

    for (uri, body, expected) in [
        (
            "/act/menu/missing",
            r#"{"entregado":true}"#,
            StatusCode::NOT_FOUND,
        ),
        (
            "/act/menu/admin-user",
            r#"{"entregado":true}"#,
            StatusCode::NOT_FOUND,
        ),
        (
            "/act/menu/student-user",
            r#"{}"#,
            StatusCode::UNPROCESSABLE_ENTITY,
        ),
        (
            "/act/menu/student-user",
            r#"{"entregado":"yes"}"#,
            StatusCode::UNPROCESSABLE_ENTITY,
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

    let stored_rows: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM Menu_entregado")
        .fetch_one(&pool)
        .await
        .expect("delivered menu rows should be countable");
    assert_eq!(stored_rows, 0);
}

#[tokio::test]
async fn delivered_menu_access_requires_admin_or_menu_student() {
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

    for token in [&student, &familiar] {
        assert_eq!(
            send(&app, "GET", "/act/menu", Some(token), None)
                .await
                .status(),
            StatusCode::FORBIDDEN
        );
        assert_eq!(
            send(
                &app,
                "POST",
                "/act/menu/student-user",
                Some(token),
                Some(r#"{"entregado":true}"#)
            )
            .await
            .status(),
            StatusCode::FORBIDDEN
        );
    }

    give_activity(&app, &admin, "comedor").await;
    assert_eq!(
        send(&app, "GET", "/act/menu", Some(&student), None)
            .await
            .status(),
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        send(
            &app,
            "POST",
            "/act/menu/student-user",
            Some(&student),
            Some(r#"{"entregado":true}"#)
        )
        .await
        .status(),
        StatusCode::FORBIDDEN
    );

    give_activity(&app, &admin, "menu").await;
    assert_eq!(
        send(&app, "GET", "/act/menu", Some(&student), None)
            .await
            .status(),
        StatusCode::OK
    );
    assert_eq!(
        send(
            &app,
            "POST",
            "/act/menu/student-user",
            Some(&student),
            Some(r#"{"entregado":true}"#)
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );

    let delivered: Option<bool> =
        sqlx::query_scalar("SELECT entregado FROM Menu_entregado WHERE idAlum = 'student-user'")
            .fetch_one(&pool)
            .await
            .expect("delivered menu should exist");
    assert_eq!(delivered, Some(true));
}
