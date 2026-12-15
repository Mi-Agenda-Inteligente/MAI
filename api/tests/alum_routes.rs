mod common;

use axum::http::StatusCode;

use common::{admin_token, app, app_with_pool, login_token, response_text, send, student_token};

#[tokio::test]
async fn every_alum_route_requires_authentication_and_valid_payload_shapes() {
    let app = app().await;
    for (method, uri, body) in [
        ("GET", "/alum", None),
        (
            "POST",
            "/alum",
            Some(r#"{"student_id":"student-user","tutor_id":"admin-user"}"#),
        ),
        ("GET", "/alum/student-user/act", None),
        (
            "POST",
            "/alum/student-user/act",
            Some(r#"{"fecha_inicio":"2026-01-01T10:00:00","fecha_fin":"2026-01-01T11:00:00"}"#),
        ),
        ("GET", "/alum/student-user/act/1", None),
        (
            "POST",
            "/alum/student-user/act/1",
            Some(r#"{"fecha_inicio":"2026-01-01T10:00:00","fecha_fin":"2026-01-01T11:00:00"}"#),
        ),
        (
            "POST",
            "/alum/student-user/act/1/completa",
            Some(r#"{"completa":true}"#),
        ),
        ("DELETE", "/alum/student-user/act/1", None),
    ] {
        assert_eq!(
            send(&app, method, uri, None, body).await.status(),
            StatusCode::UNAUTHORIZED,
            "{method} {uri} should require authentication"
        );
    }

    let admin = admin_token(&app).await;
    assert_eq!(
        send(
            &app,
            "POST",
            "/alum",
            Some(&admin),
            Some(r#"{"student_id":"student-user"}"#)
        )
        .await
        .status(),
        StatusCode::UNPROCESSABLE_ENTITY
    );
    assert_eq!(
        send(
            &app,
            "POST",
            "/alum/student-user/act",
            Some(&admin),
            Some(r#"{"fecha_inicio":"2026-01-01T10:00:00"}"#)
        )
        .await
        .status(),
        StatusCode::UNPROCESSABLE_ENTITY
    );
    assert_eq!(
        send(
            &app,
            "POST",
            "/alum/student-user/act",
            Some(&admin),
            Some(r#"{"fecha_inicio":"no-es-una-fecha","fecha_fin":"2026-01-01T11:00:00"}"#)
        )
        .await
        .status(),
        StatusCode::UNPROCESSABLE_ENTITY
    );
}

#[tokio::test]
async fn student_assignment_is_admin_only_and_idempotent() {
    let app = app().await;
    let admin = admin_token(&app).await;
    let student = student_token(&app).await;

    for _ in 0..2 {
        assert_eq!(
            send(
                &app,
                "POST",
                "/alum",
                Some(&admin),
                Some(r#"{"student_id":"student-user","tutor_id":"admin-user"}"#)
            )
            .await
            .status(),
            StatusCode::NO_CONTENT
        );
    }

    let students = send(&app, "GET", "/alum", Some(&admin), None).await;
    assert_eq!(students.status(), StatusCode::OK);
    let students: serde_json::Value =
        serde_json::from_str(&response_text(students).await).expect("student list should be JSON");
    assert_eq!(students.as_array().map(Vec::len), Some(1));
    assert_eq!(students[0]["id"], "student-user");
    assert_eq!(students[0]["classes"], serde_json::json!(["Primero"]));
    assert!(students[0].get("class").is_none());

    assert_eq!(
        send(
            &app,
            "POST",
            "/alum",
            Some(&student),
            Some(r#"{"student_id":"student-user","tutor_id":"admin-user"}"#)
        )
        .await
        .status(),
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        send(&app, "GET", "/alum", Some(&student), None)
            .await
            .status(),
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        send(
            &app,
            "POST",
            "/alum",
            Some(&admin),
            Some(r#"{"student_id":"missing","tutor_id":"admin-user"}"#)
        )
        .await
        .status(),
        StatusCode::NOT_FOUND
    );
    assert_eq!(
        send(
            &app,
            "POST",
            "/alum",
            Some(&admin),
            Some(r#"{"student_id":"student-user","tutor_id":"missing"}"#)
        )
        .await
        .status(),
        StatusCode::FORBIDDEN
    );
}

#[tokio::test]
async fn activities_support_owner_and_tutor_crud_with_not_found_edges() {
    let app = app().await;
    let admin = admin_token(&app).await;
    let student = student_token(&app).await;
    assert_eq!(
        send(
            &app,
            "POST",
            "/alum",
            Some(&admin),
            Some(r#"{"student_id":"student-user","tutor_id":"admin-user"}"#)
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );

    assert_eq!(
        send(&app, "GET", "/alum/missing/act", Some(&admin), None)
            .await
            .status(),
        StatusCode::NOT_FOUND
    );
    assert_eq!(
        send(&app, "GET", "/alum/student-user/act/-1", Some(&admin), None)
            .await
            .status(),
        StatusCode::NOT_FOUND
    );
    assert_eq!(
        send(
            &app,
            "GET",
            "/alum/student-user/act/not-a-number",
            Some(&admin),
            None
        )
        .await
        .status(),
        StatusCode::BAD_REQUEST
    );

    let activity = send(
        &app,
        "POST",
        "/alum/student-user/act",
        Some(&admin),
        Some(
            r#"{"fecha_inicio":"2026-11-03T10:00:00","fecha_fin":"2026-11-03T11:00:00","descripcion":"Actividad inicial"}"#,
        ),
    )
    .await;
    assert_eq!(activity.status(), StatusCode::CREATED);
    let activity: serde_json::Value =
        serde_json::from_str(&response_text(activity).await).expect("activity should be JSON");
    assert_eq!(activity["completa"], false);
    assert_eq!(activity["fecha_inicio"], "2026-11-03T10:00:00");
    assert_eq!(activity["fecha_fin"], "2026-11-03T11:00:00");
    let id = activity["id"]
        .as_i64()
        .expect("activity id should be numeric");

    let listed = send(&app, "GET", "/alum/student-user/act", Some(&student), None).await;
    assert_eq!(listed.status(), StatusCode::OK);
    let listed: serde_json::Value =
        serde_json::from_str(&response_text(listed).await).expect("activity list should be JSON");
    assert_eq!(listed.as_array().map(Vec::len), Some(1));

    // El estudiante necesita independencia para modificar sus propias actividades
    assert_eq!(
        send(
            &app,
            "POST",
            "/users/student-user",
            Some(&admin),
            Some(r#"{"opciones_accesibilidad":{"independencia":true}}"#)
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );

    let updated = send(
        &app,
        "POST",
        &format!("/alum/student-user/act/{id}"),
        Some(&student),
        Some(
            r#"{"fecha_inicio":"2026-11-04T12:00:00","fecha_fin":"2026-11-04T13:00:00","descripcion":"Modificada"}"#,
        ),
    )
    .await;
    assert_eq!(updated.status(), StatusCode::OK);
    let updated: serde_json::Value =
        serde_json::from_str(&response_text(updated).await).expect("activity should be JSON");
    assert_eq!(updated["descripcion"], "Modificada");
    assert_eq!(
        updated["completa"], false,
        "omitting completion keeps it false"
    );

    let completed = send(
        &app,
        "POST",
        &format!("/alum/student-user/act/{id}/completa"),
        Some(&student),
        Some(r#"{"completa":true}"#),
    )
    .await;
    assert_eq!(completed.status(), StatusCode::OK);
    let completed: serde_json::Value =
        serde_json::from_str(&response_text(completed).await).expect("activity should be JSON");
    assert_eq!(completed["completa"], true);

    let updated = send(
        &app,
        "POST",
        &format!("/alum/student-user/act/{id}"),
        Some(&student),
        Some(
            r#"{"fecha_inicio":"2026-11-05T14:00:00","fecha_fin":"2026-11-05T15:00:00","descripcion":"Sigue hecha"}"#,
        ),
    )
    .await;
    assert_eq!(updated.status(), StatusCode::OK);
    let updated: serde_json::Value =
        serde_json::from_str(&response_text(updated).await).expect("activity should be JSON");
    assert_eq!(
        updated["completa"], true,
        "editing the activity keeps completion"
    );

    let pending = send(
        &app,
        "POST",
        &format!("/alum/student-user/act/{id}/completa"),
        Some(&admin),
        Some(r#"{"completa":false}"#),
    )
    .await;
    assert_eq!(pending.status(), StatusCode::OK);
    let pending: serde_json::Value =
        serde_json::from_str(&response_text(pending).await).expect("activity should be JSON");
    assert_eq!(pending["completa"], false);

    assert_eq!(
        send(
            &app,
            "DELETE",
            &format!("/alum/student-user/act/{id}"),
            Some(&admin),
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
            &format!("/alum/student-user/act/{id}"),
            Some(&admin),
            None
        )
        .await
        .status(),
        StatusCode::NOT_FOUND
    );
    for (method, body) in [
        (
            "POST",
            Some(r#"{"fecha_inicio":"2026-01-01T10:00:00","fecha_fin":"2026-01-01T11:00:00"}"#),
        ),
        ("DELETE", None),
    ] {
        assert_eq!(
            send(
                &app,
                method,
                "/alum/student-user/act/999",
                Some(&admin),
                body
            )
            .await
            .status(),
            StatusCode::NOT_FOUND
        );
    }
}

#[tokio::test]
async fn unrelated_tutor_cannot_access_another_students_activities() {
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
    let list = send(&app, "GET", "/alum", Some(&familiar), None).await;
    assert_eq!(list.status(), StatusCode::OK);
    assert!(
        serde_json::from_str::<Vec<serde_json::Value>>(&response_text(list).await)
            .expect("empty tutor list should be JSON")
            .is_empty()
    );
    for (method, uri, body) in [
        ("GET", "/alum/student-user/act", None),
        (
            "POST",
            "/alum/student-user/act",
            Some(r#"{"fecha_inicio":"2026-01-01T10:00:00","fecha_fin":"2026-01-01T11:00:00"}"#),
        ),
    ] {
        assert_eq!(
            send(&app, method, uri, Some(&familiar), body)
                .await
                .status(),
            StatusCode::FORBIDDEN
        );
    }
}

#[tokio::test]
async fn admin_can_manage_activities_of_any_student_without_tutoring() {
    let app = app().await;
    let admin = admin_token(&app).await;

    let listed = send(&app, "GET", "/alum/student-user/act", Some(&admin), None).await;
    assert_eq!(listed.status(), StatusCode::OK);

    let created = send(
        &app,
        "POST",
        "/alum/student-user/act",
        Some(&admin),
        Some(
            r#"{"fecha_inicio":"2026-12-01T10:00:00","fecha_fin":"2026-12-01T11:00:00","descripcion":"Creada por el admin"}"#,
        ),
    )
    .await;
    assert_eq!(created.status(), StatusCode::CREATED);
    let created: serde_json::Value =
        serde_json::from_str(&response_text(created).await).expect("activity should be JSON");
    let id = created["id"]
        .as_i64()
        .expect("activity id should be numeric");

    let fetched = send(
        &app,
        "GET",
        &format!("/alum/student-user/act/{id}"),
        Some(&admin),
        None,
    )
    .await;
    assert_eq!(fetched.status(), StatusCode::OK);

    let updated = send(
        &app,
        "POST",
        &format!("/alum/student-user/act/{id}"),
        Some(&admin),
        Some(
            r#"{"fecha_inicio":"2026-12-02T10:00:00","fecha_fin":"2026-12-02T11:00:00","descripcion":"Actualizada por el admin"}"#,
        ),
    )
    .await;
    assert_eq!(updated.status(), StatusCode::OK);

    let completed = send(
        &app,
        "POST",
        &format!("/alum/student-user/act/{id}/completa"),
        Some(&admin),
        Some(r#"{"completa":true}"#),
    )
    .await;
    assert_eq!(completed.status(), StatusCode::OK);

    assert_eq!(
        send(
            &app,
            "DELETE",
            &format!("/alum/student-user/act/{id}"),
            Some(&admin),
            None
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );

    assert_eq!(
        send(&app, "GET", "/alum/missing/act", Some(&admin), None)
            .await
            .status(),
        StatusCode::NOT_FOUND,
        "a missing student should still be reported as not found"
    );
}

#[tokio::test]
async fn student_can_create_and_delete_activities_according_to_independence() {
    let app = app().await;
    let admin = admin_token(&app).await;

    // 1. Create a student with independence = false (or default)
    assert_eq!(
        send(
            &app,
            "POST",
            "/users",
            Some(&admin),
            Some(
                r#"{"username":"dependent-student","password":"secret","opciones_accesibilidad":{"independencia":false}}"#
            )
        )
        .await
        .status(),
        StatusCode::OK
    );
    let dependent = login_token(&app, "dependent-student", "secret").await;
    let users_list = send(
        &app,
        "GET",
        "/users?username=dependent-student",
        Some(&admin),
        None,
    )
    .await;
    let users_list: serde_json::Value =
        serde_json::from_str(&common::response_text(users_list).await).unwrap();
    let dependent_id = users_list[0]["id"].as_str().unwrap();

    // Assign admin as tutor so admin can manage activities
    assert_eq!(
        send(
            &app,
            "POST",
            "/alum",
            Some(&admin),
            Some(&format!(
                r#"{{"student_id":"{dependent_id}","tutor_id":"admin-user"}}"#
            ))
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );

    // Dependent student CANNOT create activity -> 403 FORBIDDEN
    assert_eq!(
        send(
            &app,
            "POST",
            &format!("/alum/{dependent_id}/act"),
            Some(&dependent),
            Some(
                r#"{"fecha_inicio":"2026-11-15T09:00:00","fecha_fin":"2026-11-15T10:00:00","descripcion":"Mi tarea"}"#
            )
        )
        .await
        .status(),
        StatusCode::FORBIDDEN
    );

    // Tutor CAN create activity for dependent student
    let act_res = send(
        &app,
        "POST",
        &format!("/alum/{dependent_id}/act"),
        Some(&admin),
        Some(
            r#"{"fecha_inicio":"2026-11-15T09:00:00","fecha_fin":"2026-11-15T10:00:00","descripcion":"Tarea del tutor"}"#
        ),
    )
    .await;
    assert_eq!(act_res.status(), StatusCode::CREATED);
    let act_json: serde_json::Value =
        serde_json::from_str(&common::response_text(act_res).await).unwrap();
    let act_id = act_json["id"].as_i64().unwrap();

    // Dependent student CANNOT delete activity -> 403 FORBIDDEN
    assert_eq!(
        send(
            &app,
            "DELETE",
            &format!("/alum/{dependent_id}/act/{act_id}"),
            Some(&dependent),
            None
        )
        .await
        .status(),
        StatusCode::FORBIDDEN
    );

    // 2. Now grant independence = true to the student
    assert_eq!(
        send(
            &app,
            "POST",
            &format!("/users/{dependent_id}"),
            Some(&admin),
            Some(r#"{"opciones_accesibilidad":{"independencia":true}}"#)
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );

    // Independent student CAN create activity -> 201 CREATED
    let indep_act = send(
        &app,
        "POST",
        &format!("/alum/{dependent_id}/act"),
        Some(&dependent),
        Some(
            r#"{"fecha_inicio":"2026-11-16T10:00:00","fecha_fin":"2026-11-16T11:00:00","descripcion":"Tarea propia"}"#
        ),
    )
    .await;
    assert_eq!(indep_act.status(), StatusCode::CREATED);
    let indep_act_json: serde_json::Value =
        serde_json::from_str(&common::response_text(indep_act).await).unwrap();
    let indep_act_id = indep_act_json["id"].as_i64().unwrap();

    // Independent student CAN delete activity -> 204 NO_CONTENT
    assert_eq!(
        send(
            &app,
            "DELETE",
            &format!("/alum/{dependent_id}/act/{indep_act_id}"),
            Some(&dependent),
            None
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );

    // Tutor can also delete the other activity
    assert_eq!(
        send(
            &app,
            "DELETE",
            &format!("/alum/{dependent_id}/act/{act_id}"),
            Some(&admin),
            None
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );
}

async fn listed_activity_ids(app: &axum::Router, token: &str, query: &str) -> Vec<i64> {
    let response = send(
        app,
        "GET",
        &format!("/alum/student-user/act{query}"),
        Some(token),
        None,
    )
    .await;
    assert_eq!(response.status(), StatusCode::OK);
    let activities: Vec<serde_json::Value> =
        serde_json::from_str(&response_text(response).await).expect("activity list should be JSON");
    activities
        .into_iter()
        .map(|activity| activity["id"].as_i64().expect("activity should have an id"))
        .collect()
}

#[tokio::test]
async fn activities_can_be_filtered_by_optional_inclusive_date_range() {
    let app = app().await;
    let admin = admin_token(&app).await;
    assert_eq!(
        send(
            &app,
            "POST",
            "/alum",
            Some(&admin),
            Some(r#"{"student_id":"student-user","tutor_id":"admin-user"}"#)
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );

    let mut created = Vec::new();
    for (inicio, fin) in [
        ("2026-11-01T10:00:00", "2026-11-01T11:00:00"),
        ("2026-11-02T10:00:00", "2026-11-02T11:00:00"),
        ("2026-11-03T10:00:00", "2026-11-03T11:00:00"),
    ] {
        let response = send(
            &app,
            "POST",
            "/alum/student-user/act",
            Some(&admin),
            Some(&format!(
                r#"{{"fecha_inicio":"{inicio}","fecha_fin":"{fin}"}}"#
            )),
        )
        .await;
        assert_eq!(response.status(), StatusCode::CREATED);
        let activity: serde_json::Value =
            serde_json::from_str(&response_text(response).await).expect("activity should be JSON");
        created.push(activity["id"].as_i64().expect("activity should have an id"));
    }

    assert_eq!(
        listed_activity_ids(&app, &admin, "").await,
        vec![created[0], created[1], created[2]]
    );
    assert_eq!(
        listed_activity_ids(&app, &admin, "?fechaInicio=2026-11-02T10:00:00").await,
        vec![created[1], created[2]]
    );
    assert_eq!(
        listed_activity_ids(&app, &admin, "?fechaFin=2026-11-02T11:00:00").await,
        vec![created[0], created[1]]
    );
    assert_eq!(
        listed_activity_ids(
            &app,
            &admin,
            "?fechaInicio=2026-11-01T10:00:00&fechaFin=2026-11-02T11:00:00"
        )
        .await,
        vec![created[0], created[1]]
    );
    assert_eq!(
        listed_activity_ids(
            &app,
            &admin,
            "?fechaInicio=2026-11-04T10:00:00&fechaFin=2026-11-05T11:00:00"
        )
        .await,
        Vec::<i64>::new()
    );
    assert_eq!(
        send(
            &app,
            "GET",
            "/alum/student-user/act?fechaInicio=no-es-una-fecha",
            Some(&admin),
            None
        )
        .await
        .status(),
        StatusCode::BAD_REQUEST
    );
}

#[tokio::test]
async fn only_admins_can_choose_type_when_assigning_activities_to_students() {
    let app = app().await;
    let admin = admin_token(&app).await;
    let student = student_token(&app).await;

    assert_eq!(
        send(
            &app,
            "POST",
            "/users",
            Some(&admin),
            Some(r#"{"username":"activity-teacher","password":"secret","role":"Profesor"}"#)
        )
        .await
        .status(),
        StatusCode::OK
    );
    let teacher = login_token(&app, "activity-teacher", "secret").await;
    let users = send(
        &app,
        "GET",
        "/users?username=activity-teacher",
        Some(&admin),
        None,
    )
    .await;
    let users: serde_json::Value = serde_json::from_str(&response_text(users).await).unwrap();
    let teacher_id = users[0]["id"].as_str().unwrap();

    for tutor_id in [teacher_id, "admin-user"] {
        assert_eq!(
            send(
                &app,
                "POST",
                "/alum",
                Some(&admin),
                Some(&format!(
                    r#"{{"student_id":"student-user","tutor_id":"{tutor_id}"}}"#
                ))
            )
            .await
            .status(),
            StatusCode::NO_CONTENT
        );
    }

    let created = send(
        &app,
        "POST",
        "/alum/student-user/act",
        Some(&teacher),
        Some(
            r#"{"tipo":"comedor","fecha_inicio":"2026-11-20T10:00:00","fecha_fin":"2026-11-20T11:00:00"}"#,
        ),
    )
    .await;
    assert_eq!(created.status(), StatusCode::CREATED);
    let created: serde_json::Value = serde_json::from_str(&response_text(created).await).unwrap();
    assert_eq!(created["tipo"], "personal");

    let created = send(
        &app,
        "POST",
        "/alum/student-user/act",
        Some(&admin),
        Some(
            r#"{"tipo":"comedor","fecha_inicio":"2026-11-21T10:00:00","fecha_fin":"2026-11-21T11:00:00"}"#,
        ),
    )
    .await;
    assert_eq!(created.status(), StatusCode::CREATED);
    let created: serde_json::Value = serde_json::from_str(&response_text(created).await).unwrap();
    assert_eq!(created["tipo"], "comedor");

    assert_eq!(
        send(
            &app,
            "POST",
            "/users/student-user",
            Some(&admin),
            Some(r#"{"opciones_accesibilidad":{"independencia":true}}"#)
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );
    let created = send(
        &app,
        "POST",
        "/alum/student-user/act",
        Some(&student),
        Some(
            r#"{"tipo":"comedor","fecha_inicio":"2026-11-22T10:00:00","fecha_fin":"2026-11-22T11:00:00"}"#,
        ),
    )
    .await;
    assert_eq!(created.status(), StatusCode::CREATED);
    let created: serde_json::Value = serde_json::from_str(&response_text(created).await).unwrap();
    assert_eq!(created["tipo"], "personal");
}

#[tokio::test]
async fn deleting_a_student_activity_unassigns_it_from_its_class() {
    let (app, pool) = app_with_pool().await;
    let admin = admin_token(&app).await;
    assert_eq!(
        send(
            &app,
            "POST",
            "/alum",
            Some(&admin),
            Some(r#"{"student_id":"student-user","tutor_id":"admin-user"}"#)
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );

    let created = send(
        &app,
        "POST",
        "/alum/student-user/act",
        Some(&admin),
        Some(r#"{"fecha_inicio":"2026-11-23T10:00:00","fecha_fin":"2026-11-23T11:00:00"}"#),
    )
    .await;
    assert_eq!(created.status(), StatusCode::CREATED);
    let created: serde_json::Value = serde_json::from_str(&response_text(created).await).unwrap();
    let activity_id = created["id"]
        .as_i64()
        .expect("activity id should be numeric");

    sqlx::query("INSERT INTO Clase_Tiene_Actividad (idClase, idActividad) VALUES (1, ?)")
        .bind(activity_id)
        .execute(&pool)
        .await
        .expect("class link should be inserted");

    assert_eq!(
        send(
            &app,
            "DELETE",
            &format!("/alum/student-user/act/{activity_id}"),
            Some(&admin),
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
            Some(&admin),
            None
        )
        .await
        .status(),
        StatusCode::NOT_FOUND
    );
    let class_links: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM Clase_Tiene_Actividad")
        .fetch_one(&pool)
        .await
        .expect("class link count should be available");
    assert_eq!(class_links, 0);
}
