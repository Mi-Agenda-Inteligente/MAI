mod common;

use axum::{Router, http::StatusCode};
use sqlx::SqlitePool;

use common::{admin_token, app, app_with_pool, login_token, response_text, send, student_token};

struct Fixture {
    app: Router,
    pool: SqlitePool,
    admin: String,
    teacher: String,
    familiar: String,
    student: String,
}

const PLAN: &str = r#"{"nombre":"Plan de respaldo","descripcion":"Si falla la actividad principal","pictogramas":[1,3]}"#;
const UPDATED_PLAN: &str =
    r#"{"nombre":"Plan actualizado","descripcion":"Otra alternativa","pictogramas":[2]}"#;

async fn create_user(
    app: &Router,
    pool: &SqlitePool,
    admin: &str,
    username: &str,
    role: &str,
) -> String {
    let body = format!(r#"{{"username":"{username}","password":"secret","role":"{role}"}}"#);
    assert_eq!(
        send(app, "POST", "/users", Some(admin), Some(&body))
            .await
            .status(),
        StatusCode::OK
    );
    sqlx::query_scalar("SELECT uuid FROM Usuario WHERE Usuario = ?")
        .bind(username)
        .fetch_one(pool)
        .await
        .expect("user should exist")
}

async fn fixture() -> Fixture {
    let (app, pool) = app_with_pool().await;
    let admin = admin_token(&app).await;
    create_user(&app, &pool, &admin, "plan-teacher", "Profesor").await;
    create_user(&app, &pool, &admin, "plan-familiar", "Familiar").await;
    let student = student_token(&app).await;
    let teacher = login_token(&app, "plan-teacher", "secret").await;
    let familiar = login_token(&app, "plan-familiar", "secret").await;
    Fixture {
        app,
        pool,
        admin,
        teacher,
        familiar,
        student,
    }
}

async fn create_plan(app: &Router, token: &str, body: &str) -> i64 {
    let response = send(app, "POST", "/act/planb", Some(token), Some(body)).await;
    assert_eq!(response.status(), StatusCode::CREATED);
    let created: serde_json::Value =
        serde_json::from_str(&response_text(response).await).expect("created plan should be JSON");
    created["id"].as_i64().expect("plan id should exist")
}

#[tokio::test]
async fn list_plan_b_requires_authentication() {
    let app = app().await;
    assert_eq!(
        send(&app, "GET", "/act/planb", None, None).await.status(),
        StatusCode::UNAUTHORIZED
    );
}

#[tokio::test]
async fn create_plan_b_requires_authentication() {
    let app = app().await;
    assert_eq!(
        send(&app, "POST", "/act/planb", None, Some(PLAN))
            .await
            .status(),
        StatusCode::UNAUTHORIZED
    );
}

#[tokio::test]
async fn get_plan_b_requires_authentication() {
    let app = app().await;
    assert_eq!(
        send(&app, "GET", "/act/planb/1", None, None).await.status(),
        StatusCode::UNAUTHORIZED
    );
}

#[tokio::test]
async fn update_plan_b_requires_authentication() {
    let app = app().await;
    assert_eq!(
        send(&app, "POST", "/act/planb/1", None, Some(UPDATED_PLAN))
            .await
            .status(),
        StatusCode::UNAUTHORIZED
    );
}

#[tokio::test]
async fn delete_plan_b_requires_authentication() {
    let app = app().await;
    assert_eq!(
        send(&app, "DELETE", "/act/planb/1", None, None)
            .await
            .status(),
        StatusCode::UNAUTHORIZED
    );
}

#[tokio::test]
async fn create_plan_b_stores_the_plan_for_the_authenticated_tutor() {
    let fixture = fixture().await;
    let id = create_plan(&fixture.app, &fixture.teacher, PLAN).await;

    let response = send(
        &fixture.app,
        "GET",
        "/act/planb",
        Some(&fixture.teacher),
        None,
    )
    .await;
    assert_eq!(response.status(), StatusCode::OK);
    let plans: serde_json::Value = serde_json::from_str(&response_text(response).await).unwrap();
    assert_eq!(plans.as_array().map(Vec::len), Some(1));
    assert_eq!(plans[0]["id"], id);
    assert_eq!(plans[0]["nombre"], "Plan de respaldo");
    assert_eq!(plans[0]["descripcion"], "Si falla la actividad principal");
    assert_eq!(plans[0]["pictogramas"], serde_json::json!([1, 3]));

    let tutor: Option<String> = sqlx::query_scalar("SELECT idTutor FROM PlanB WHERE idPlan = ?")
        .bind(id)
        .fetch_one(&fixture.pool)
        .await
        .expect("plan should be stored");
    let user_id: String = sqlx::query_scalar("SELECT uuid FROM Usuario WHERE Usuario = ?")
        .bind("plan-teacher")
        .fetch_one(&fixture.pool)
        .await
        .unwrap();
    assert_eq!(tutor.as_deref(), Some(user_id.as_str()));
}

#[tokio::test]
async fn list_plan_b_only_returns_plans_of_the_authenticated_tutor() {
    let fixture = fixture().await;
    create_plan(&fixture.app, &fixture.teacher, PLAN).await;
    create_plan(&fixture.app, &fixture.admin, PLAN).await;

    let teacher_plans = send(
        &fixture.app,
        "GET",
        "/act/planb",
        Some(&fixture.teacher),
        None,
    )
    .await;
    assert_eq!(teacher_plans.status(), StatusCode::OK);
    let teacher_plans: serde_json::Value =
        serde_json::from_str(&response_text(teacher_plans).await).unwrap();
    assert_eq!(teacher_plans.as_array().map(Vec::len), Some(1));

    let familiar_plans = send(
        &fixture.app,
        "GET",
        "/act/planb",
        Some(&fixture.familiar),
        None,
    )
    .await;
    assert_eq!(familiar_plans.status(), StatusCode::OK);
    let familiar_plans: serde_json::Value =
        serde_json::from_str(&response_text(familiar_plans).await).unwrap();
    assert_eq!(familiar_plans.as_array().map(Vec::len), Some(0));
}

#[tokio::test]
async fn get_plan_b_returns_the_plan_of_the_authenticated_tutor() {
    let fixture = fixture().await;
    let id = create_plan(&fixture.app, &fixture.teacher, PLAN).await;

    let response = send(
        &fixture.app,
        "GET",
        &format!("/act/planb/{id}"),
        Some(&fixture.teacher),
        None,
    )
    .await;
    assert_eq!(response.status(), StatusCode::OK);
    let plan: serde_json::Value = serde_json::from_str(&response_text(response).await).unwrap();
    assert_eq!(plan["id"], id);
    assert_eq!(plan["nombre"], "Plan de respaldo");
    assert_eq!(plan["pictogramas"], serde_json::json!([1, 3]));
}

#[tokio::test]
async fn get_plan_b_allows_any_registered_user_to_consult_a_plan_by_id() {
    let fixture = fixture().await;
    let id = create_plan(&fixture.app, &fixture.teacher, PLAN).await;

    for token in [
        &fixture.admin,
        &fixture.teacher,
        &fixture.familiar,
        &fixture.student,
    ] {
        let response = send(
            &fixture.app,
            "GET",
            &format!("/act/planb/{id}"),
            Some(token),
            None,
        )
        .await;
        assert_eq!(response.status(), StatusCode::OK);
        let plan: serde_json::Value = serde_json::from_str(&response_text(response).await).unwrap();
        assert_eq!(plan["id"], id);
        assert_eq!(plan["nombre"], "Plan de respaldo");
    }
}

#[tokio::test]
async fn update_plan_b_modifies_the_plan_of_the_authenticated_tutor() {
    let fixture = fixture().await;
    let id = create_plan(&fixture.app, &fixture.teacher, PLAN).await;

    let response = send(
        &fixture.app,
        "POST",
        &format!("/act/planb/{id}"),
        Some(&fixture.teacher),
        Some(UPDATED_PLAN),
    )
    .await;
    assert_eq!(response.status(), StatusCode::OK);
    let updated: serde_json::Value = serde_json::from_str(&response_text(response).await).unwrap();
    assert_eq!(updated["id"], id);
    assert_eq!(updated["nombre"], "Plan actualizado");
    assert_eq!(updated["descripcion"], "Otra alternativa");
    assert_eq!(updated["pictogramas"], serde_json::json!([2]));

    let pictogramas: Vec<i64> =
        sqlx::query_scalar("SELECT idPicto FROM Plan_Tiene_Pictograma WHERE idPlan = ?")
            .bind(id)
            .fetch_all(&fixture.pool)
            .await
            .unwrap();
    assert_eq!(pictogramas, vec![2]);
}

#[tokio::test]
async fn update_plan_b_returns_not_found_for_another_tutors_plan() {
    let fixture = fixture().await;
    let id = create_plan(&fixture.app, &fixture.teacher, PLAN).await;

    assert_eq!(
        send(
            &fixture.app,
            "POST",
            &format!("/act/planb/{id}"),
            Some(&fixture.familiar),
            Some(UPDATED_PLAN)
        )
        .await
        .status(),
        StatusCode::NOT_FOUND
    );
    let nombre: String = sqlx::query_scalar("SELECT Nombre FROM PlanB WHERE idPlan = ?")
        .bind(id)
        .fetch_one(&fixture.pool)
        .await
        .unwrap();
    assert_eq!(nombre, "Plan de respaldo");
}

#[tokio::test]
async fn delete_plan_b_removes_the_plan_of_the_authenticated_tutor() {
    let fixture = fixture().await;
    let id = create_plan(&fixture.app, &fixture.teacher, PLAN).await;

    assert_eq!(
        send(
            &fixture.app,
            "DELETE",
            &format!("/act/planb/{id}"),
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
            "GET",
            &format!("/act/planb/{id}"),
            Some(&fixture.teacher),
            None
        )
        .await
        .status(),
        StatusCode::NOT_FOUND
    );
}

#[tokio::test]
async fn delete_plan_b_returns_not_found_for_another_tutors_plan() {
    let fixture = fixture().await;
    let id = create_plan(&fixture.app, &fixture.teacher, PLAN).await;

    assert_eq!(
        send(
            &fixture.app,
            "DELETE",
            &format!("/act/planb/{id}"),
            Some(&fixture.familiar),
            None
        )
        .await
        .status(),
        StatusCode::NOT_FOUND
    );
    assert_eq!(
        send(
            &fixture.app,
            "GET",
            &format!("/act/planb/{id}"),
            Some(&fixture.teacher),
            None
        )
        .await
        .status(),
        StatusCode::OK
    );
}

#[tokio::test]
async fn get_plan_b_allows_students_to_consult_a_plan_by_id() {
    let fixture = fixture().await;
    let id = create_plan(&fixture.app, &fixture.teacher, PLAN).await;

    let response = send(
        &fixture.app,
        "GET",
        &format!("/act/planb/{id}"),
        Some(&fixture.student),
        None,
    )
    .await;
    assert_eq!(response.status(), StatusCode::OK);
    let plan: serde_json::Value = serde_json::from_str(&response_text(response).await).unwrap();
    assert_eq!(plan["id"], id);
    assert_eq!(plan["nombre"], "Plan de respaldo");
    assert_eq!(plan["descripcion"], "Si falla la actividad principal");
    assert_eq!(plan["pictogramas"], serde_json::json!([1, 3]));

    assert_eq!(
        send(
            &fixture.app,
            "GET",
            "/act/planb/999",
            Some(&fixture.student),
            None
        )
        .await
        .status(),
        StatusCode::NOT_FOUND
    );
}

#[tokio::test]
async fn plan_b_routes_reject_non_tutors() {
    let fixture = fixture().await;

    for (method, uri, body) in [
        ("GET", "/act/planb", None),
        ("POST", "/act/planb", Some(PLAN)),
        ("POST", "/act/planb/1", Some(UPDATED_PLAN)),
        ("DELETE", "/act/planb/1", None),
    ] {
        assert_eq!(
            send(&fixture.app, method, uri, Some(&fixture.student), body)
                .await
                .status(),
            StatusCode::FORBIDDEN,
            "{method} {uri} should reject students"
        );
    }
}

#[tokio::test]
async fn create_plan_b_rejects_an_empty_name() {
    let fixture = fixture().await;
    assert_eq!(
        send(
            &fixture.app,
            "POST",
            "/act/planb",
            Some(&fixture.teacher),
            Some(r#"{"nombre":"   ","descripcion":"Sin nombre"}"#)
        )
        .await
        .status(),
        StatusCode::BAD_REQUEST
    );
}

#[tokio::test]
async fn update_plan_b_rejects_an_empty_name() {
    let fixture = fixture().await;
    let id = create_plan(&fixture.app, &fixture.teacher, PLAN).await;
    assert_eq!(
        send(
            &fixture.app,
            "POST",
            &format!("/act/planb/{id}"),
            Some(&fixture.teacher),
            Some(r#"{"nombre":"","descripcion":"Sin nombre"}"#)
        )
        .await
        .status(),
        StatusCode::BAD_REQUEST
    );
}

#[tokio::test]
async fn plan_b_detail_actions_return_not_found_for_missing_plans() {
    let fixture = fixture().await;

    for (method, body) in [
        ("GET", None),
        ("POST", Some(UPDATED_PLAN)),
        ("DELETE", None),
    ] {
        assert_eq!(
            send(
                &fixture.app,
                method,
                "/act/planb/999",
                Some(&fixture.teacher),
                body
            )
            .await
            .status(),
            StatusCode::NOT_FOUND,
            "{method} should report a missing plan"
        );
    }
}

#[tokio::test]
async fn deleting_plan_b_keeps_activities_without_a_plan() {
    let fixture = fixture().await;
    let id = create_plan(&fixture.app, &fixture.teacher, PLAN).await;

    let activity_id: i64 = sqlx::query_scalar(
        "INSERT INTO Actividad (idTipo, FechaInicio, FechaFin, idPlan)
         VALUES ('personal', '2026-11-03T10:00:00', '2026-11-03T11:00:00', ?)
         RETURNING idActividad",
    )
    .bind(id)
    .fetch_one(&fixture.pool)
    .await
    .expect("activity should be stored");

    assert_eq!(
        send(
            &fixture.app,
            "DELETE",
            &format!("/act/planb/{id}"),
            Some(&fixture.teacher),
            None
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );

    let stored_plan: Option<i64> =
        sqlx::query_scalar("SELECT idPlan FROM Actividad WHERE idActividad = ?")
            .bind(activity_id)
            .fetch_one(&fixture.pool)
            .await
            .expect("activity should remain");
    assert_eq!(stored_plan, None);
}
