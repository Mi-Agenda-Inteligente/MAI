mod common;

use axum::http::StatusCode;

use common::{admin_token, app_with_pool, login_token, response_text, send, student_token};

const ACTIVITY: &str = r#"{"fecha_inicio":"2026-11-03T10:00:00","fecha_fin":"2026-11-03T11:00:00","descripcion":"Tarea de clase"}"#;

async fn teacher_for_class(
    app: &axum::Router,
    pool: &sqlx::SqlitePool,
    username: &str,
    class_id: i64,
) -> String {
    let admin = admin_token(app).await;
    let body = format!(r#"{{"username":"{username}","password":"secret","role":"Profesor"}}"#);
    assert_eq!(
        send(app, "POST", "/users", Some(&admin), Some(&body))
            .await
            .status(),
        StatusCode::OK
    );
    let teacher_id: String = sqlx::query_scalar("SELECT uuid FROM Usuario WHERE Usuario = ?")
        .bind(username)
        .fetch_one(pool)
        .await
        .expect("teacher should exist");
    sqlx::query("INSERT INTO Clase_Tiene_Profesor (idClase, idProfesor) VALUES (?, ?)")
        .bind(class_id)
        .bind(&teacher_id)
        .execute(pool)
        .await
        .expect("teacher should be assigned to the class");
    login_token(app, username, "secret").await
}

#[tokio::test]
async fn class_activity_routes_require_authentication() {
    let (app, _pool) = app_with_pool().await;

    for (method, uri, body) in [
        ("GET", "/class/1/act", None),
        ("POST", "/class/1/act", Some(ACTIVITY)),
        ("GET", "/class/1/act/1", None),
        ("POST", "/class/1/act/1", Some(ACTIVITY)),
        ("DELETE", "/class/1/act/1", None),
    ] {
        assert_eq!(
            send(&app, method, uri, None, body).await.status(),
            StatusCode::UNAUTHORIZED,
            "{method} {uri} should require authentication"
        );
    }
}

#[tokio::test]
async fn teacher_can_manage_and_student_can_read_class_activities() {
    let (app, pool) = app_with_pool().await;
    let teacher = teacher_for_class(&app, &pool, "class-teacher", 1).await;
    let student = student_token(&app).await;
    let admin = admin_token(&app).await;

    let created = send(&app, "POST", "/class/1/act", Some(&teacher), Some(ACTIVITY)).await;
    assert_eq!(created.status(), StatusCode::CREATED);
    let created: serde_json::Value = serde_json::from_str(&response_text(created).await)
        .expect("created activity should be JSON");
    let activity_id = created["id"].as_i64().expect("activity id should exist");
    assert_eq!(created["fecha_inicio"], "2026-11-03T10:00:00");
    assert_eq!(created["fecha_fin"], "2026-11-03T11:00:00");
    assert_eq!(created["descripcion"], "Tarea de clase");
    assert_eq!(created["completa"], false);

    for token in [&teacher, &student, &admin] {
        let list = send(&app, "GET", "/class/1/act", Some(token), None).await;
        assert_eq!(list.status(), StatusCode::OK);
        let list: serde_json::Value =
            serde_json::from_str(&response_text(list).await).expect("activity list should be JSON");
        assert_eq!(list.as_array().map(Vec::len), Some(1));
        assert_eq!(list[0]["id"], activity_id);

        let detail = send(
            &app,
            "GET",
            &format!("/class/1/act/{activity_id}"),
            Some(token),
            None,
        )
        .await;
        assert_eq!(detail.status(), StatusCode::OK);
        let detail: serde_json::Value = serde_json::from_str(&response_text(detail).await)
            .expect("activity detail should be JSON");
        assert_eq!(detail["id"], activity_id);
    }

    let filtered = send(
        &app,
        "GET",
        "/class/1/act?fechaInicio=2026-11-04T10:00:00",
        Some(&student),
        None,
    )
    .await;
    assert_eq!(filtered.status(), StatusCode::OK);
    let filtered: serde_json::Value =
        serde_json::from_str(&response_text(filtered).await).expect("filtered list should be JSON");
    assert!(filtered.as_array().unwrap().is_empty());

    let updated_body = r#"{"fecha_inicio":"2026-11-04T12:00:00","fecha_fin":"2026-11-04T13:00:00","descripcion":"Modificada"}"#;
    let updated = send(
        &app,
        "POST",
        &format!("/class/1/act/{activity_id}"),
        Some(&teacher),
        Some(updated_body),
    )
    .await;
    assert_eq!(updated.status(), StatusCode::OK);
    let updated: serde_json::Value = serde_json::from_str(&response_text(updated).await)
        .expect("updated activity should be JSON");
    assert_eq!(updated["descripcion"], "Modificada");

    assert_eq!(
        send(
            &app,
            "DELETE",
            &format!("/class/1/act/{activity_id}"),
            Some(&teacher),
            None
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        send(
            &app,
            "GET",
            &format!("/class/1/act/{activity_id}"),
            Some(&student),
            None
        )
        .await
        .status(),
        StatusCode::NOT_FOUND
    );
}

#[tokio::test]
async fn class_activity_routes_enforce_class_membership() {
    let (app, pool) = app_with_pool().await;
    let teacher = teacher_for_class(&app, &pool, "member-teacher", 1).await;
    let student = student_token(&app).await;

    let created = send(&app, "POST", "/class/1/act", Some(&teacher), Some(ACTIVITY)).await;
    assert_eq!(created.status(), StatusCode::CREATED);
    let activity_id = serde_json::from_str::<serde_json::Value>(&response_text(created).await)
        .unwrap()["id"]
        .as_i64()
        .unwrap();

    for (method, uri, body) in [
        ("GET", "/class/2/act", None),
        ("POST", "/class/2/act", Some(ACTIVITY)),
        ("GET", &*format!("/class/2/act/{activity_id}"), None),
        (
            "POST",
            &*format!("/class/2/act/{activity_id}"),
            Some(ACTIVITY),
        ),
        ("DELETE", &*format!("/class/2/act/{activity_id}"), None),
    ] {
        assert_eq!(
            send(&app, method, uri, Some(&teacher), body).await.status(),
            StatusCode::FORBIDDEN,
            "teacher outside the class should not access {uri}"
        );
        assert_eq!(
            send(&app, method, uri, Some(&student), body).await.status(),
            StatusCode::FORBIDDEN,
            "student outside the class should not access {uri}"
        );
    }

    for (method, uri, body) in [
        ("POST", "/class/1/act", Some(ACTIVITY)),
        (
            "POST",
            &*format!("/class/1/act/{activity_id}"),
            Some(ACTIVITY),
        ),
        ("DELETE", &*format!("/class/1/act/{activity_id}"), None),
    ] {
        assert_eq!(
            send(&app, method, uri, Some(&student), body).await.status(),
            StatusCode::FORBIDDEN,
            "student should not manage {uri}"
        );
    }

    for (method, uri, body) in [
        ("GET", "/class/999/act", None),
        ("POST", "/class/999/act", Some(ACTIVITY)),
        ("GET", "/class/999/act/1", None),
    ] {
        assert_eq!(
            send(&app, method, uri, Some(&teacher), body).await.status(),
            StatusCode::NOT_FOUND,
            "{method} {uri} should return not found"
        );
    }

    assert_eq!(
        send(
            &app,
            "GET",
            &format!("/class/1/act/{activity_id}"),
            Some(&student),
            None
        )
        .await
        .status(),
        StatusCode::OK,
        "student in the class should read the activity"
    );
    assert_eq!(
        send(
            &app,
            "GET",
            "/class/1/act/not-a-number",
            Some(&student),
            None
        )
        .await
        .status(),
        StatusCode::BAD_REQUEST
    );
    assert_eq!(
        send(
            &app,
            "POST",
            "/class/1/act",
            Some(&teacher),
            Some(r#"{"fecha_inicio":"no-es-una-fecha","fecha_fin":"2026-11-03T11:00:00"}"#)
        )
        .await
        .status(),
        StatusCode::UNPROCESSABLE_ENTITY
    );
}
