mod common;

use axum::{Router, http::StatusCode};
use sqlx::SqlitePool;

use common::{admin_token, app, app_with_pool, login_token, response_text, send, student_token};

const ACTIVITY: &str = r#"{"fecha_inicio":"2026-11-03T10:00:00","fecha_fin":"2026-11-03T11:00:00","descripcion":"Tarea de clase"}"#;
const UPDATED_ACTIVITY: &str = r#"{"fecha_inicio":"2026-11-04T12:00:00","fecha_fin":"2026-11-04T13:00:00","descripcion":"Modificada"}"#;

struct Fixture {
    app: Router,
    pool: SqlitePool,
    admin: String,
    teacher: String,
    student: String,
    familiar: String,
}

async fn create_user(
    app: &Router,
    pool: &SqlitePool,
    admin: &str,
    username: &str,
    role: &str,
) -> (String, String) {
    let body = format!(r#"{{"username":"{username}","password":"secret","role":"{role}"}}"#);
    assert_eq!(
        send(app, "POST", "/users", Some(admin), Some(&body))
            .await
            .status(),
        StatusCode::OK
    );
    let id: String = sqlx::query_scalar("SELECT uuid FROM Usuario WHERE Usuario = ?")
        .bind(username)
        .fetch_one(pool)
        .await
        .expect("user should exist");
    let token = login_token(app, username, "secret").await;
    (id, token)
}

async fn fixture() -> Fixture {
    let (app, pool) = app_with_pool().await;
    let admin = admin_token(&app).await;

    let (teacher_id, teacher) = create_user(&app, &pool, &admin, "class-teacher", "Profesor").await;
    sqlx::query("INSERT INTO Clase_Tiene_Profesor (idClase, idProfesor) VALUES (?, ?)")
        .bind(1)
        .bind(&teacher_id)
        .execute(&pool)
        .await
        .expect("teacher should be assigned to the class");

    let (_, familiar) = create_user(&app, &pool, &admin, "familiar", "Familiar").await;
    let student = student_token(&app).await;

    Fixture {
        app,
        pool,
        admin,
        teacher,
        student,
        familiar,
    }
}

async fn create_activity(app: &Router, token: &str, class_id: i64) -> i64 {
    let response = send(
        app,
        "POST",
        &format!("/class/{class_id}/act"),
        Some(token),
        Some(ACTIVITY),
    )
    .await;
    assert_eq!(response.status(), StatusCode::CREATED);
    let created: serde_json::Value = serde_json::from_str(&response_text(response).await)
        .expect("created activity should be JSON");
    created["id"].as_i64().expect("activity id should exist")
}

#[tokio::test]
async fn list_class_activities_requires_authentication() {
    let app = app().await;
    assert_eq!(
        send(&app, "GET", "/class/1/act", None, None).await.status(),
        StatusCode::UNAUTHORIZED
    );
}

#[tokio::test]
async fn create_class_activity_requires_authentication() {
    let app = app().await;
    assert_eq!(
        send(&app, "POST", "/class/1/act", None, Some(ACTIVITY))
            .await
            .status(),
        StatusCode::UNAUTHORIZED
    );
}

#[tokio::test]
async fn get_class_activity_requires_authentication() {
    let app = app().await;
    assert_eq!(
        send(&app, "GET", "/class/1/act/1", None, None)
            .await
            .status(),
        StatusCode::UNAUTHORIZED
    );
}

#[tokio::test]
async fn update_class_activity_requires_authentication() {
    let app = app().await;
    assert_eq!(
        send(&app, "POST", "/class/1/act/1", None, Some(UPDATED_ACTIVITY))
            .await
            .status(),
        StatusCode::UNAUTHORIZED
    );
}

#[tokio::test]
async fn delete_class_activity_requires_authentication() {
    let app = app().await;
    assert_eq!(
        send(&app, "DELETE", "/class/1/act/1", None, None)
            .await
            .status(),
        StatusCode::UNAUTHORIZED
    );
}

#[tokio::test]
async fn list_class_activities_allows_admin_teacher_and_student() {
    let fixture = fixture().await;
    let activity_id = create_activity(&fixture.app, &fixture.teacher, 1).await;

    for token in [&fixture.admin, &fixture.teacher, &fixture.student] {
        let response = send(&fixture.app, "GET", "/class/1/act", Some(token), None).await;
        assert_eq!(response.status(), StatusCode::OK);
        let activities: serde_json::Value =
            serde_json::from_str(&response_text(response).await).unwrap();
        assert_eq!(activities.as_array().map(Vec::len), Some(1));
        assert_eq!(activities[0]["id"], activity_id);
    }
}

#[tokio::test]
async fn list_class_activities_rejects_users_outside_the_class() {
    let fixture = fixture().await;

    for token in [&fixture.teacher, &fixture.student] {
        assert_eq!(
            send(&fixture.app, "GET", "/class/2/act", Some(token), None)
                .await
                .status(),
            StatusCode::FORBIDDEN
        );
    }
    assert_eq!(
        send(
            &fixture.app,
            "GET",
            "/class/1/act",
            Some(&fixture.familiar),
            None
        )
        .await
        .status(),
        StatusCode::FORBIDDEN
    );
}

#[tokio::test]
async fn list_class_activities_supports_date_filters() {
    let fixture = fixture().await;
    create_activity(&fixture.app, &fixture.teacher, 1).await;

    let after = send(
        &fixture.app,
        "GET",
        "/class/1/act?fechaInicio=2026-11-04T10:00:00",
        Some(&fixture.student),
        None,
    )
    .await;
    assert_eq!(after.status(), StatusCode::OK);
    let after: serde_json::Value = serde_json::from_str(&response_text(after).await).unwrap();
    assert!(after.as_array().unwrap().is_empty());

    let until = send(
        &fixture.app,
        "GET",
        "/class/1/act?fechaFin=2026-11-03T11:00:00",
        Some(&fixture.student),
        None,
    )
    .await;
    assert_eq!(until.status(), StatusCode::OK);
    let until: serde_json::Value = serde_json::from_str(&response_text(until).await).unwrap();
    assert_eq!(until.as_array().map(Vec::len), Some(1));
}

#[tokio::test]
async fn list_class_activities_returns_not_found_for_missing_class() {
    let fixture = fixture().await;
    assert_eq!(
        send(
            &fixture.app,
            "GET",
            "/class/999/act",
            Some(&fixture.admin),
            None
        )
        .await
        .status(),
        StatusCode::NOT_FOUND
    );
}

#[tokio::test]
async fn get_class_activity_allows_admin_teacher_and_student() {
    let fixture = fixture().await;
    let activity_id = create_activity(&fixture.app, &fixture.teacher, 1).await;

    for token in [&fixture.admin, &fixture.teacher, &fixture.student] {
        let response = send(
            &fixture.app,
            "GET",
            &format!("/class/1/act/{activity_id}"),
            Some(token),
            None,
        )
        .await;
        assert_eq!(response.status(), StatusCode::OK);
        let activity: serde_json::Value =
            serde_json::from_str(&response_text(response).await).unwrap();
        assert_eq!(activity["id"], activity_id);
    }
}

#[tokio::test]
async fn get_class_activity_rejects_users_outside_the_class() {
    let fixture = fixture().await;
    let activity_id = create_activity(&fixture.app, &fixture.teacher, 1).await;

    for token in [&fixture.teacher, &fixture.student] {
        assert_eq!(
            send(
                &fixture.app,
                "GET",
                &format!("/class/2/act/{activity_id}"),
                Some(token),
                None
            )
            .await
            .status(),
            StatusCode::FORBIDDEN
        );
    }
    assert_eq!(
        send(
            &fixture.app,
            "GET",
            &format!("/class/1/act/{activity_id}"),
            Some(&fixture.familiar),
            None
        )
        .await
        .status(),
        StatusCode::FORBIDDEN
    );
}

#[tokio::test]
async fn get_class_activity_returns_not_found_for_missing_activity() {
    let fixture = fixture().await;
    assert_eq!(
        send(
            &fixture.app,
            "GET",
            "/class/1/act/999",
            Some(&fixture.teacher),
            None
        )
        .await
        .status(),
        StatusCode::NOT_FOUND
    );
}

#[tokio::test]
async fn get_class_activity_returns_not_found_for_missing_class() {
    let fixture = fixture().await;
    assert_eq!(
        send(
            &fixture.app,
            "GET",
            "/class/999/act/1",
            Some(&fixture.admin),
            None
        )
        .await
        .status(),
        StatusCode::NOT_FOUND
    );
}

#[tokio::test]
async fn get_class_activity_rejects_invalid_activity_id() {
    let fixture = fixture().await;
    assert_eq!(
        send(
            &fixture.app,
            "GET",
            "/class/1/act/not-a-number",
            Some(&fixture.teacher),
            None
        )
        .await
        .status(),
        StatusCode::BAD_REQUEST
    );
}

#[tokio::test]
async fn create_class_activity_allows_admin_and_teacher() {
    let fixture = fixture().await;

    let teacher_created = send(
        &fixture.app,
        "POST",
        "/class/1/act",
        Some(&fixture.teacher),
        Some(ACTIVITY),
    )
    .await;
    assert_eq!(teacher_created.status(), StatusCode::CREATED);
    let teacher_created: serde_json::Value =
        serde_json::from_str(&response_text(teacher_created).await).unwrap();
    assert_eq!(teacher_created["descripcion"], "Tarea de clase");

    let admin_created = send(
        &fixture.app,
        "POST",
        "/class/2/act",
        Some(&fixture.admin),
        Some(ACTIVITY),
    )
    .await;
    assert_eq!(admin_created.status(), StatusCode::CREATED);
}

#[tokio::test]
async fn create_class_activity_rejects_student_familiar_and_non_members() {
    let fixture = fixture().await;

    assert_eq!(
        send(
            &fixture.app,
            "POST",
            "/class/1/act",
            Some(&fixture.student),
            Some(ACTIVITY)
        )
        .await
        .status(),
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        send(
            &fixture.app,
            "POST",
            "/class/1/act",
            Some(&fixture.familiar),
            Some(ACTIVITY)
        )
        .await
        .status(),
        StatusCode::FORBIDDEN
    );
    for token in [&fixture.teacher, &fixture.student] {
        assert_eq!(
            send(
                &fixture.app,
                "POST",
                "/class/2/act",
                Some(token),
                Some(ACTIVITY)
            )
            .await
            .status(),
            StatusCode::FORBIDDEN
        );
    }
}

#[tokio::test]
async fn create_class_activity_rejects_invalid_dates() {
    let fixture = fixture().await;
    assert_eq!(
        send(
            &fixture.app,
            "POST",
            "/class/1/act",
            Some(&fixture.teacher),
            Some(r#"{"fecha_inicio":"no-es-una-fecha","fecha_fin":"2026-11-03T11:00:00"}"#)
        )
        .await
        .status(),
        StatusCode::UNPROCESSABLE_ENTITY
    );
}

#[tokio::test]
async fn create_class_activity_returns_not_found_for_missing_class() {
    let fixture = fixture().await;
    assert_eq!(
        send(
            &fixture.app,
            "POST",
            "/class/999/act",
            Some(&fixture.admin),
            Some(ACTIVITY)
        )
        .await
        .status(),
        StatusCode::NOT_FOUND
    );
}

#[tokio::test]
async fn update_class_activity_allows_admin_and_teacher() {
    let fixture = fixture().await;
    let activity_id = create_activity(&fixture.app, &fixture.teacher, 1).await;

    for token in [&fixture.teacher, &fixture.admin] {
        let response = send(
            &fixture.app,
            "POST",
            &format!("/class/1/act/{activity_id}"),
            Some(token),
            Some(UPDATED_ACTIVITY),
        )
        .await;
        assert_eq!(response.status(), StatusCode::OK);
        let activity: serde_json::Value =
            serde_json::from_str(&response_text(response).await).unwrap();
        assert_eq!(activity["descripcion"], "Modificada");
    }
}

#[tokio::test]
async fn update_class_activity_rejects_student_familiar_and_non_members() {
    let fixture = fixture().await;
    let activity_id = create_activity(&fixture.app, &fixture.teacher, 1).await;

    assert_eq!(
        send(
            &fixture.app,
            "POST",
            &format!("/class/1/act/{activity_id}"),
            Some(&fixture.student),
            Some(UPDATED_ACTIVITY)
        )
        .await
        .status(),
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        send(
            &fixture.app,
            "POST",
            &format!("/class/1/act/{activity_id}"),
            Some(&fixture.familiar),
            Some(UPDATED_ACTIVITY)
        )
        .await
        .status(),
        StatusCode::FORBIDDEN
    );
    for token in [&fixture.teacher, &fixture.student] {
        assert_eq!(
            send(
                &fixture.app,
                "POST",
                &format!("/class/2/act/{activity_id}"),
                Some(token),
                Some(UPDATED_ACTIVITY)
            )
            .await
            .status(),
            StatusCode::FORBIDDEN
        );
    }
}

#[tokio::test]
async fn update_class_activity_returns_not_found_for_missing_activity() {
    let fixture = fixture().await;
    assert_eq!(
        send(
            &fixture.app,
            "POST",
            "/class/1/act/999",
            Some(&fixture.teacher),
            Some(UPDATED_ACTIVITY)
        )
        .await
        .status(),
        StatusCode::NOT_FOUND
    );
}

#[tokio::test]
async fn update_class_activity_returns_not_found_for_activity_of_another_class() {
    let fixture = fixture().await;
    let activity_id = create_activity(&fixture.app, &fixture.teacher, 1).await;
    assert_eq!(
        send(
            &fixture.app,
            "POST",
            &format!("/class/2/act/{activity_id}"),
            Some(&fixture.admin),
            Some(UPDATED_ACTIVITY)
        )
        .await
        .status(),
        StatusCode::NOT_FOUND
    );
}

#[tokio::test]
async fn update_class_activity_rejects_invalid_dates() {
    let fixture = fixture().await;
    let activity_id = create_activity(&fixture.app, &fixture.teacher, 1).await;
    assert_eq!(
        send(
            &fixture.app,
            "POST",
            &format!("/class/1/act/{activity_id}"),
            Some(&fixture.teacher),
            Some(r#"{"fecha_inicio":"no-es-una-fecha","fecha_fin":"2026-11-03T11:00:00"}"#)
        )
        .await
        .status(),
        StatusCode::UNPROCESSABLE_ENTITY
    );
}

#[tokio::test]
async fn delete_class_activity_allows_admin_and_teacher() {
    let fixture = fixture().await;
    let teacher_activity = create_activity(&fixture.app, &fixture.teacher, 1).await;
    let admin_activity = create_activity(&fixture.app, &fixture.teacher, 1).await;

    assert_eq!(
        send(
            &fixture.app,
            "DELETE",
            &format!("/class/1/act/{teacher_activity}"),
            Some(&fixture.teacher),
            None
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        send(
            &fixture.app,
            "DELETE",
            &format!("/class/1/act/{admin_activity}"),
            Some(&fixture.admin),
            None
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );

    for activity_id in [teacher_activity, admin_activity] {
        assert_eq!(
            send(
                &fixture.app,
                "GET",
                &format!("/class/1/act/{activity_id}"),
                Some(&fixture.student),
                None
            )
            .await
            .status(),
            StatusCode::NOT_FOUND
        );
    }
}

#[tokio::test]
async fn delete_class_activity_rejects_student_familiar_and_non_members() {
    let fixture = fixture().await;
    let activity_id = create_activity(&fixture.app, &fixture.teacher, 1).await;

    assert_eq!(
        send(
            &fixture.app,
            "DELETE",
            &format!("/class/1/act/{activity_id}"),
            Some(&fixture.student),
            None
        )
        .await
        .status(),
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        send(
            &fixture.app,
            "DELETE",
            &format!("/class/1/act/{activity_id}"),
            Some(&fixture.familiar),
            None
        )
        .await
        .status(),
        StatusCode::FORBIDDEN
    );
    for token in [&fixture.teacher, &fixture.student] {
        assert_eq!(
            send(
                &fixture.app,
                "DELETE",
                &format!("/class/2/act/{activity_id}"),
                Some(token),
                None
            )
            .await
            .status(),
            StatusCode::FORBIDDEN
        );
    }
}

#[tokio::test]
async fn delete_class_activity_returns_not_found_for_missing_activity() {
    let fixture = fixture().await;
    assert_eq!(
        send(
            &fixture.app,
            "DELETE",
            "/class/1/act/999",
            Some(&fixture.teacher),
            None
        )
        .await
        .status(),
        StatusCode::NOT_FOUND
    );
}

#[tokio::test]
async fn delete_class_activity_returns_not_found_for_activity_of_another_class() {
    let fixture = fixture().await;
    let activity_id = create_activity(&fixture.app, &fixture.teacher, 1).await;
    assert_eq!(
        send(
            &fixture.app,
            "DELETE",
            &format!("/class/2/act/{activity_id}"),
            Some(&fixture.admin),
            None
        )
        .await
        .status(),
        StatusCode::NOT_FOUND
    );
}

#[tokio::test]
async fn only_admins_can_choose_class_activity_type() {
    let fixture = fixture().await;

    let created = send(
        &fixture.app,
        "POST",
        "/class/1/act",
        Some(&fixture.teacher),
        Some(
            r#"{"tipo":"comedor","fecha_inicio":"2026-11-10T10:00:00","fecha_fin":"2026-11-10T11:00:00"}"#,
        ),
    )
    .await;
    assert_eq!(created.status(), StatusCode::CREATED);
    let created: serde_json::Value = serde_json::from_str(&response_text(created).await).unwrap();
    let teacher_activity_id = created["id"].as_i64().unwrap();
    assert_eq!(created["tipo"], "personal");

    let updated = send(
        &fixture.app,
        "POST",
        &format!("/class/1/act/{teacher_activity_id}"),
        Some(&fixture.teacher),
        Some(
            r#"{"tipo":"visita","fecha_inicio":"2026-11-11T10:00:00","fecha_fin":"2026-11-11T11:00:00"}"#,
        ),
    )
    .await;
    assert_eq!(updated.status(), StatusCode::OK);
    let updated: serde_json::Value = serde_json::from_str(&response_text(updated).await).unwrap();
    assert_eq!(updated["tipo"], "personal");

    let created = send(
        &fixture.app,
        "POST",
        "/class/1/act",
        Some(&fixture.admin),
        Some(
            r#"{"tipo":"comedor","fecha_inicio":"2026-11-12T10:00:00","fecha_fin":"2026-11-12T11:00:00"}"#,
        ),
    )
    .await;
    assert_eq!(created.status(), StatusCode::CREATED);
    let created: serde_json::Value = serde_json::from_str(&response_text(created).await).unwrap();
    assert_eq!(created["tipo"], "comedor");

    let invalid = send(
        &fixture.app,
        "POST",
        "/class/1/act",
        Some(&fixture.admin),
        Some(
            r#"{"tipo":"missing","fecha_inicio":"2026-11-12T10:00:00","fecha_fin":"2026-11-12T11:00:00"}"#,
        ),
    )
    .await;
    assert_eq!(invalid.status(), StatusCode::UNPROCESSABLE_ENTITY);
    let blank = send(
        &fixture.app,
        "POST",
        "/class/1/act",
        Some(&fixture.admin),
        Some(
            r#"{"tipo":"  ","fecha_inicio":"2026-11-12T10:00:00","fecha_fin":"2026-11-12T11:00:00"}"#,
        ),
    )
    .await;
    assert_eq!(blank.status(), StatusCode::BAD_REQUEST);

    let updated = send(
        &fixture.app,
        "POST",
        &format!("/class/1/act/{teacher_activity_id}"),
        Some(&fixture.admin),
        Some(
            r#"{"tipo":"visita","fecha_inicio":"2026-11-13T10:00:00","fecha_fin":"2026-11-13T11:00:00"}"#,
        ),
    )
    .await;
    assert_eq!(updated.status(), StatusCode::OK);
    let updated: serde_json::Value = serde_json::from_str(&response_text(updated).await).unwrap();
    assert_eq!(updated["tipo"], "visita");

    let stored: Option<String> =
        sqlx::query_scalar("SELECT idTipo FROM Actividad WHERE idActividad = ?")
            .bind(teacher_activity_id)
            .fetch_one(&fixture.pool)
            .await
            .expect("activity type should be queryable");
    assert_eq!(stored.as_deref(), Some("visita"));
}
