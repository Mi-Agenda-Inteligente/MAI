mod common;

use axum::http::StatusCode;

use common::{admin_token, app, app_with_pool, send, student_token};

const ACTIVITY: &str = r#"{
    "tipo":"personal",
    "fecha_inicio":"2026-11-03T10:00:00",
    "fecha_fin":"2026-11-03T11:00:00",
    "descripcion":"Actividad sin asignar",
    "pictogramas":[1,3]
}"#;

#[tokio::test]
async fn admin_can_create_and_list_unassigned_activities_by_type() {
    let (app, pool) = app_with_pool().await;
    let admin = admin_token(&app).await;

    let created = send(&app, "POST", "/act", Some(&admin), Some(ACTIVITY)).await;
    assert_eq!(created.status(), StatusCode::CREATED);
    let created: serde_json::Value =
        serde_json::from_str(&common::response_text(created).await).unwrap();
    let id = created["id"].as_i64().expect("activity id should exist");
    assert_eq!(created["tipo"], "personal");
    assert_eq!(created["descripcion"], "Actividad sin asignar");
    assert_eq!(created["pictogramas"], serde_json::json!([1, 3]));

    let stored: (Option<String>,) =
        sqlx::query_as("SELECT idTipo FROM Actividad WHERE idActividad = ?")
            .bind(id)
            .fetch_one(&pool)
            .await
            .expect("activity should be stored");
    assert_eq!(stored.0.as_deref(), Some("personal"));
    let assignments: (i64, i64) = sqlx::query_as(
        "SELECT
            (SELECT COUNT(*) FROM Alumno_Completa_Actividad),
            (SELECT COUNT(*) FROM Clase_Tiene_Actividad)",
    )
    .fetch_one(&pool)
    .await
    .expect("assignments should be queryable");
    assert_eq!(assignments, (0, 0));

    let list = send(&app, "GET", "/act", Some(&admin), None).await;
    assert_eq!(list.status(), StatusCode::OK);
    let list: serde_json::Value = serde_json::from_str(&common::response_text(list).await).unwrap();
    assert!(
        list.as_array()
            .unwrap()
            .iter()
            .any(|activity| activity["id"] == id && activity["tipo"] == "personal")
    );

    let filtered = send(&app, "GET", "/act?tipo=personal", Some(&admin), None).await;
    assert_eq!(filtered.status(), StatusCode::OK);
    let filtered: serde_json::Value =
        serde_json::from_str(&common::response_text(filtered).await).unwrap();
    assert_eq!(filtered.as_array().unwrap().len(), 1);
    assert_eq!(filtered[0]["id"], id);

    let empty = send(&app, "GET", "/act?tipo=visita", Some(&admin), None).await;
    assert_eq!(empty.status(), StatusCode::OK);
    let empty: serde_json::Value =
        serde_json::from_str(&common::response_text(empty).await).unwrap();
    assert!(empty.as_array().unwrap().is_empty());
}

#[tokio::test]
async fn admin_activity_routes_check_permissions_and_validate_the_type() {
    let app = app().await;
    let admin = admin_token(&app).await;
    let student = student_token(&app).await;

    assert_eq!(
        send(&app, "GET", "/act", None, None).await.status(),
        StatusCode::UNAUTHORIZED
    );
    assert_eq!(
        send(&app, "GET", "/act", Some(&student), None)
            .await
            .status(),
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        send(&app, "POST", "/act", Some(&student), Some(ACTIVITY))
            .await
            .status(),
        StatusCode::FORBIDDEN
    );

    let blank_type = ACTIVITY.replace("\"personal\"", "\"  \"");
    assert_eq!(
        send(&app, "POST", "/act", Some(&admin), Some(&blank_type))
            .await
            .status(),
        StatusCode::BAD_REQUEST
    );

    let missing_type = ACTIVITY.replace("\"personal\"", "\"missing\"");
    assert_eq!(
        send(&app, "POST", "/act", Some(&admin), Some(&missing_type))
            .await
            .status(),
        StatusCode::UNPROCESSABLE_ENTITY
    );
}

#[tokio::test]
async fn activity_type_is_returned_by_student_and_class_activity_routes() {
    let (app, pool) = app_with_pool().await;
    let student = student_token(&app).await;

    let result = sqlx::query(
        "INSERT INTO Actividad (idTipo, FechaInicio, FechaFin, Descripcion)
         VALUES ('personal', '2026-11-03T10:00:00', '2026-11-03T11:00:00', 'Con tipo')",
    )
    .execute(&pool)
    .await
    .expect("activity should be inserted");
    let id = result.last_insert_rowid();
    sqlx::query("INSERT INTO Alumno_Completa_Actividad (idAlum, idActividad, completa) VALUES (?, ?, FALSE)")
        .bind("student-user")
        .bind(id)
        .execute(&pool)
        .await
        .expect("student activity link should be inserted");
    sqlx::query("INSERT INTO Clase_Tiene_Actividad (idClase, idActividad) VALUES (?, ?)")
        .bind(1)
        .bind(id)
        .execute(&pool)
        .await
        .expect("class activity link should be inserted");

    for uri in ["/alum/student-user/act", "/class/1/act"] {
        let response = send(&app, "GET", uri, Some(&student), None).await;
        assert_eq!(response.status(), StatusCode::OK);
        let activities: serde_json::Value =
            serde_json::from_str(&common::response_text(response).await).unwrap();
        assert_eq!(activities.as_array().unwrap().len(), 1);
        assert_eq!(activities[0]["id"], id);
        assert_eq!(activities[0]["tipo"], "personal");
    }

    for uri in [
        format!("/alum/student-user/act/{id}"),
        format!("/class/1/act/{id}"),
    ] {
        let response = send(&app, "GET", &uri, Some(&student), None).await;
        assert_eq!(response.status(), StatusCode::OK);
        let activity: serde_json::Value =
            serde_json::from_str(&common::response_text(response).await).unwrap();
        assert_eq!(activity["tipo"], "personal");
    }
}
