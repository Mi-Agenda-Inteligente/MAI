mod common;

use axum::{Router, http::StatusCode};
use sqlx::SqlitePool;

use common::{admin_token, app_with_pool, login_token, response_text, send};

async fn create_plan(app: &Router, token: &str) -> i64 {
    let response = send(
        app,
        "POST",
        "/act/planb",
        Some(token),
        Some(r#"{"nombre":"Plan de respaldo","descripcion":"Alternativa","pictogramas":[1]}"#),
    )
    .await;
    assert_eq!(response.status(), StatusCode::CREATED);
    let plan: serde_json::Value = serde_json::from_str(&response_text(response).await).unwrap();
    plan["id"].as_i64().unwrap()
}

async fn create_teacher(app: &Router, pool: &SqlitePool, admin: &str) -> String {
    assert_eq!(
        send(
            app,
            "POST",
            "/users",
            Some(admin),
            Some(r#"{"username":"plan-class-teacher","password":"secret","role":"Profesor"}"#)
        )
        .await
        .status(),
        StatusCode::OK
    );
    let id: String = sqlx::query_scalar("SELECT uuid FROM Usuario WHERE Usuario = ?")
        .bind("plan-class-teacher")
        .fetch_one(pool)
        .await
        .unwrap();
    sqlx::query("INSERT INTO Clase_Tiene_Profesor (idClase, idProfesor) VALUES (1, ?)")
        .bind(&id)
        .execute(pool)
        .await
        .unwrap();
    login_token(app, "plan-class-teacher", "secret").await
}

async fn assign_student_to_admin(app: &Router, admin: &str) {
    assert_eq!(
        send(
            app,
            "POST",
            "/alum",
            Some(admin),
            Some(r#"{"student_id":"student-user","tutor_id":"admin-user"}"#)
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );
}

#[tokio::test]
async fn student_activity_accepts_and_returns_an_optional_plan_b() {
    let app = app_with_pool().await.0;
    let admin = admin_token(&app).await;
    assign_student_to_admin(&app, &admin).await;
    let plan_id = create_plan(&app, &admin).await;

    let created = send(
        &app,
        "POST",
        "/alum/student-user/act",
        Some(&admin),
        Some(&format!(
            r#"{{"fecha_inicio":"2026-11-03T10:00:00","fecha_fin":"2026-11-03T11:00:00","planb_id":{plan_id}}}"#
        )),
    )
    .await;
    assert_eq!(created.status(), StatusCode::CREATED);
    let created: serde_json::Value = serde_json::from_str(&response_text(created).await).unwrap();
    assert_eq!(created["planb_id"], plan_id);
    let activity_id = created["id"].as_i64().unwrap();

    let fetched = send(
        &app,
        "GET",
        &format!("/alum/student-user/act/{activity_id}"),
        Some(&admin),
        None,
    )
    .await;
    assert_eq!(fetched.status(), StatusCode::OK);
    let fetched: serde_json::Value = serde_json::from_str(&response_text(fetched).await).unwrap();
    assert_eq!(fetched["planb_id"], plan_id);

    let updated = send(
        &app,
        "POST",
        &format!("/alum/student-user/act/{activity_id}"),
        Some(&admin),
        Some(r#"{"fecha_inicio":"2026-11-04T10:00:00","fecha_fin":"2026-11-04T11:00:00"}"#),
    )
    .await;
    assert_eq!(updated.status(), StatusCode::OK);
    let updated: serde_json::Value = serde_json::from_str(&response_text(updated).await).unwrap();
    assert_eq!(updated["planb_id"], serde_json::Value::Null);
}

#[tokio::test]
async fn student_activity_rejects_a_missing_plan_b() {
    let app = app_with_pool().await.0;
    let admin = admin_token(&app).await;
    assign_student_to_admin(&app, &admin).await;

    assert_eq!(
        send(
            &app,
            "POST",
            "/alum/student-user/act",
            Some(&admin),
            Some(
                r#"{"fecha_inicio":"2026-11-03T10:00:00","fecha_fin":"2026-11-03T11:00:00","planb_id":999}"#
            )
        )
        .await
        .status(),
        StatusCode::UNPROCESSABLE_ENTITY
    );
}

#[tokio::test]
async fn class_activity_accepts_and_returns_an_optional_plan_b() {
    let (app, pool) = app_with_pool().await;
    let admin = admin_token(&app).await;
    let teacher = create_teacher(&app, &pool, &admin).await;
    let plan_id = create_plan(&app, &teacher).await;

    let created = send(
        &app,
        "POST",
        "/class/1/act",
        Some(&teacher),
        Some(&format!(
            r#"{{"fecha_inicio":"2026-11-03T10:00:00","fecha_fin":"2026-11-03T11:00:00","planb_id":{plan_id}}}"#
        )),
    )
    .await;
    assert_eq!(created.status(), StatusCode::CREATED);
    let created: serde_json::Value = serde_json::from_str(&response_text(created).await).unwrap();
    assert_eq!(created["planb_id"], plan_id);
    let activity_id = created["id"].as_i64().unwrap();

    let fetched = send(
        &app,
        "GET",
        &format!("/class/1/act/{activity_id}"),
        Some(&teacher),
        None,
    )
    .await;
    assert_eq!(fetched.status(), StatusCode::OK);
    let fetched: serde_json::Value = serde_json::from_str(&response_text(fetched).await).unwrap();
    assert_eq!(fetched["planb_id"], plan_id);
}
