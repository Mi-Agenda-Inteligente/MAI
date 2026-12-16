mod common;

use axum::http::StatusCode;

use common::{admin_token, app, app_with_pool, login_token, send, student_token};

#[tokio::test]
async fn admin_can_create_list_get_rename_and_delete_classes() {
    let app = app().await;
    let admin = admin_token(&app).await;

    let created = send(
        &app,
        "POST",
        "/class",
        Some(&admin),
        Some(r#"{"nombre":"Matemáticas"}"#),
    )
    .await;
    assert_eq!(created.status(), StatusCode::CREATED);
    let created: serde_json::Value =
        serde_json::from_str(&common::response_text(created).await).unwrap();
    let id = created["id"].as_i64().unwrap();
    assert_eq!(created["nombre"], "Matemáticas");

    let list = send(&app, "GET", "/class", Some(&admin), None).await;
    assert_eq!(list.status(), StatusCode::OK);
    let list: serde_json::Value = serde_json::from_str(&common::response_text(list).await).unwrap();
    assert!(
        list.as_array()
            .unwrap()
            .iter()
            .any(|class| class["id"] == id && class["nombre"] == "Matemáticas")
    );

    let detail = send(&app, "GET", &format!("/class/{id}"), Some(&admin), None).await;
    assert_eq!(detail.status(), StatusCode::OK);

    assert_eq!(
        send(
            &app,
            "PUT",
            &format!("/class/{id}"),
            Some(&admin),
            Some(r#"{"nombre":"Ciencias"}"#)
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );
    let detail = send(&app, "GET", &format!("/class/{id}"), Some(&admin), None).await;
    let detail: serde_json::Value =
        serde_json::from_str(&common::response_text(detail).await).unwrap();
    assert_eq!(detail["nombre"], "Ciencias");

    assert_eq!(
        send(&app, "DELETE", &format!("/class/{id}"), Some(&admin), None)
            .await
            .status(),
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        send(&app, "GET", &format!("/class/{id}"), Some(&admin), None)
            .await
            .status(),
        StatusCode::NOT_FOUND
    );
}

#[tokio::test]
async fn class_names_must_be_nonempty_and_unique() {
    let app = app().await;
    let admin = admin_token(&app).await;
    assert_eq!(
        send(
            &app,
            "POST",
            "/class",
            Some(&admin),
            Some(r#"{"nombre":"  "}"#)
        )
        .await
        .status(),
        StatusCode::BAD_REQUEST
    );
    assert_eq!(
        send(
            &app,
            "POST",
            "/class",
            Some(&admin),
            Some(r#"{"nombre":"Única"}"#)
        )
        .await
        .status(),
        StatusCode::CREATED
    );
    assert_eq!(
        send(
            &app,
            "POST",
            "/class",
            Some(&admin),
            Some(r#"{"nombre":"Única"}"#)
        )
        .await
        .status(),
        StatusCode::CONFLICT
    );
}

#[tokio::test]
async fn class_detail_mutation_and_deletion_return_not_found_for_missing_ids() {
    let app = app().await;
    let admin = admin_token(&app).await;

    for (method, body) in [
        ("GET", None),
        ("PATCH", Some(r#"{"nombre":"Renombrada"}"#)),
        ("PUT", Some(r#"{"nombre":"Renombrada"}"#)),
        ("DELETE", None),
    ] {
        assert_eq!(
            send(&app, method, "/class/999", Some(&admin), body)
                .await
                .status(),
            StatusCode::NOT_FOUND,
            "{method} /class/999 should return 404"
        );
    }
}

#[tokio::test]
async fn professor_only_lists_and_reads_assigned_classes() {
    let (app, pool) = app_with_pool().await;
    let admin = admin_token(&app).await;
    assert_eq!(
        send(
            &app,
            "POST",
            "/users",
            Some(&admin),
            Some(r#"{"username":"teacher","password":"secret","role":"Profesor"}"#)
        )
        .await
        .status(),
        StatusCode::OK
    );
    let teacher = login_token(&app, "teacher", "secret").await;
    let teacher_id: String =
        sqlx::query_scalar("SELECT uuid FROM Usuario WHERE Usuario = 'teacher'")
            .fetch_one(&pool)
            .await
            .unwrap();
    let assigned_class: i64 =
        sqlx::query_scalar("SELECT idClase FROM Clase WHERE nombre = 'Primero'")
            .fetch_one(&pool)
            .await
            .unwrap();
    sqlx::query("INSERT INTO Clase_Tiene_Profesor (idClase, idProfesor) VALUES (?, ?)")
        .bind(assigned_class)
        .bind(&teacher_id)
        .execute(&pool)
        .await
        .unwrap();

    let list = send(&app, "GET", "/class", Some(&teacher), None).await;
    assert_eq!(list.status(), StatusCode::OK);
    let list: serde_json::Value = serde_json::from_str(&common::response_text(list).await).unwrap();
    assert_eq!(list.as_array().unwrap().len(), 1);
    assert_eq!(list[0]["id"], assigned_class);

    assert_eq!(
        send(
            &app,
            "GET",
            &format!("/class/{assigned_class}"),
            Some(&teacher),
            None
        )
        .await
        .status(),
        StatusCode::OK
    );
    assert_eq!(
        send(&app, "GET", "/class/2", Some(&teacher), None)
            .await
            .status(),
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        send(&app, "GET", "/class/999", Some(&teacher), None)
            .await
            .status(),
        StatusCode::NOT_FOUND
    );
    for (method, uri, body) in [
        ("POST", "/class", Some(r#"{"nombre":"No"}"#)),
        ("PATCH", "/class/1", Some(r#"{"nombre":"No"}"#)),
        ("PUT", "/class/1", Some(r#"{"nombre":"No"}"#)),
        ("DELETE", "/class/1", None),
    ] {
        assert_eq!(
            send(&app, method, uri, Some(&teacher), body).await.status(),
            StatusCode::FORBIDDEN
        );
    }
}

#[tokio::test]
async fn class_member_routes_list_and_manage_students_and_professors_in_batches() {
    let (app, pool) = app_with_pool().await;
    let admin = admin_token(&app).await;

    for (username, role) in [("batch-student", "Alumno"), ("batch-professor", "Profesor")] {
        let body = format!(r#"{{"username":"{username}","password":"secret","role":"{role}"}}"#);
        assert_eq!(
            send(&app, "POST", "/users", Some(&admin), Some(&body))
                .await
                .status(),
            StatusCode::OK
        );
    }

    let student_id: String =
        sqlx::query_scalar("SELECT uuid FROM Usuario WHERE Usuario = 'batch-student'")
            .fetch_one(&pool)
            .await
            .unwrap();
    let professor_id: String =
        sqlx::query_scalar("SELECT uuid FROM Usuario WHERE Usuario = 'batch-professor'")
            .fetch_one(&pool)
            .await
            .unwrap();

    assert_eq!(
        send(&app, "GET", "/class/1/alum", Some(&admin), None)
            .await
            .status(),
        StatusCode::OK
    );
    assert_eq!(
        send(
            &app,
            "POST",
            "/class/1/alum",
            Some(&admin),
            Some(&format!(r#"["{student_id}"]"#))
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        send(
            &app,
            "POST",
            "/class/1/prof",
            Some(&admin),
            Some(&format!(r#"["{professor_id}"]"#))
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );

    let students = send(&app, "GET", "/class/1/alum", Some(&admin), None).await;
    let students: serde_json::Value =
        serde_json::from_str(&common::response_text(students).await).unwrap();
    assert_eq!(students.as_array().unwrap().len(), 2);
    assert!(
        students
            .as_array()
            .unwrap()
            .iter()
            .any(|student| student["id"] == student_id && student["username"] == "batch-student")
    );

    let professors = send(&app, "GET", "/class/1/prof", Some(&admin), None).await;
    let professors: serde_json::Value =
        serde_json::from_str(&common::response_text(professors).await).unwrap();
    assert_eq!(
        professors,
        serde_json::json!([{"id": professor_id, "username": "batch-professor"}])
    );

    assert_eq!(
        send(
            &app,
            "DELETE",
            "/class/1/alum",
            Some(&admin),
            Some(&format!(r#"["{student_id}"]"#))
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );
    let students = send(&app, "GET", "/class/1/alum", Some(&admin), None).await;
    let students: serde_json::Value =
        serde_json::from_str(&common::response_text(students).await).unwrap();
    assert_eq!(students.as_array().unwrap().len(), 1);
    assert_eq!(students[0]["username"], "student");

    assert_eq!(
        send(
            &app,
            "DELETE",
            "/class/1/prof",
            Some(&admin),
            Some(&format!(r#"["{professor_id}"]"#))
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );
    let professors = send(&app, "GET", "/class/1/prof", Some(&admin), None).await;
    let professors: serde_json::Value =
        serde_json::from_str(&common::response_text(professors).await).unwrap();
    assert!(professors.as_array().unwrap().is_empty());
}

#[tokio::test]
async fn class_member_routes_enforce_permissions_and_validate_batches_atomically() {
    let (app, pool) = app_with_pool().await;
    let admin = admin_token(&app).await;
    let student = student_token(&app).await;

    for (username, role) in [
        ("atomic-student", "Alumno"),
        ("atomic-professor", "Profesor"),
    ] {
        let body = format!(r#"{{"username":"{username}","password":"secret","role":"{role}"}}"#);
        assert_eq!(
            send(&app, "POST", "/users", Some(&admin), Some(&body))
                .await
                .status(),
            StatusCode::OK
        );
    }
    let student_id: String =
        sqlx::query_scalar("SELECT uuid FROM Usuario WHERE Usuario = 'atomic-student'")
            .fetch_one(&pool)
            .await
            .unwrap();
    let professor_id: String =
        sqlx::query_scalar("SELECT uuid FROM Usuario WHERE Usuario = 'atomic-professor'")
            .fetch_one(&pool)
            .await
            .unwrap();
    assert_eq!(
        send(
            &app,
            "POST",
            &format!("/users/{professor_id}/classes/1"),
            Some(&admin),
            None
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );
    let professor = login_token(&app, "atomic-professor", "secret").await;

    for (method, path, body) in [
        (
            "POST",
            "/class/1/alum",
            Some(format!(r#"["{student_id}","missing"]"#)),
        ),
        (
            "POST",
            "/class/1/prof",
            Some(format!(r#"["{professor_id}","missing"]"#)),
        ),
    ] {
        assert_eq!(
            send(&app, method, path, Some(&admin), body.as_deref())
                .await
                .status(),
            StatusCode::NOT_FOUND
        );
    }
    let students = send(&app, "GET", "/class/1/alum", Some(&admin), None).await;
    let students: serde_json::Value =
        serde_json::from_str(&common::response_text(students).await).unwrap();
    assert_eq!(
        students,
        serde_json::json!([{"id":"student-user","username":"student"}])
    );

    assert_eq!(
        send(
            &app,
            "POST",
            "/class/1/alum",
            Some(&admin),
            Some(r#"["admin-user"]"#)
        )
        .await
        .status(),
        StatusCode::UNPROCESSABLE_ENTITY
    );
    assert_eq!(
        send(
            &app,
            "POST",
            "/class/1/prof",
            Some(&admin),
            Some(r#"["student-user"]"#)
        )
        .await
        .status(),
        StatusCode::UNPROCESSABLE_ENTITY
    );

    assert_eq!(
        send(
            &app,
            "POST",
            "/class/1/alum",
            Some(&admin),
            Some(&format!(r#"["{student_id}"]"#))
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        send(
            &app,
            "DELETE",
            "/class/1/alum",
            Some(&admin),
            Some(&format!(r#"["{student_id}","missing"]"#))
        )
        .await
        .status(),
        StatusCode::NOT_FOUND
    );
    let students = send(&app, "GET", "/class/1/alum", Some(&admin), None).await;
    let students: serde_json::Value =
        serde_json::from_str(&common::response_text(students).await).unwrap();
    assert!(
        students
            .as_array()
            .unwrap()
            .iter()
            .any(|entry| entry["id"] == student_id)
    );

    assert_eq!(
        send(&app, "GET", "/class/1/alum", Some(&student), None)
            .await
            .status(),
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        send(&app, "GET", "/class/1/alum", Some(&professor), None)
            .await
            .status(),
        StatusCode::OK
    );
    assert_eq!(
        send(&app, "GET", "/class/2/alum", Some(&professor), None)
            .await
            .status(),
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        send(&app, "POST", "/class/1/alum", Some(&student), Some("[]"))
            .await
            .status(),
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        send(&app, "GET", "/class/999/alum", Some(&admin), None)
            .await
            .status(),
        StatusCode::NOT_FOUND
    );
    assert_eq!(
        send(
            &app,
            "DELETE",
            "/class/1/prof",
            Some(&professor),
            Some(&format!(r#"["{professor_id}"]"#))
        )
        .await
        .status(),
        StatusCode::FORBIDDEN
    );
    for (method, path, body) in [
        ("POST", "/class/999/alum", Some("[]")),
        ("DELETE", "/class/999/prof", Some("[]")),
    ] {
        assert_eq!(
            send(&app, method, path, Some(&admin), body).await.status(),
            StatusCode::NOT_FOUND
        );
    }
    assert_eq!(
        send(&app, "GET", "/class/1/prof", None, None)
            .await
            .status(),
        StatusCode::UNAUTHORIZED
    );
}

#[tokio::test]
async fn only_admin_can_mutate_classes_and_authenticated_users_can_list_them() {
    let app = app().await;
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

    for (method, uri, body) in [
        ("POST", "/class", Some(r#"{"nombre":"No"}"#)),
        ("PATCH", "/class/1", Some(r#"{"nombre":"No"}"#)),
        ("PUT", "/class/1", Some(r#"{"nombre":"No"}"#)),
        ("DELETE", "/class/1", None),
    ] {
        assert_eq!(
            send(&app, method, uri, Some(&student), body).await.status(),
            StatusCode::FORBIDDEN
        );
    }

    for token in [&student, &familiar] {
        let list = send(&app, "GET", "/class", Some(token), None).await;
        assert_eq!(list.status(), StatusCode::OK);
        let list: serde_json::Value =
            serde_json::from_str(&common::response_text(list).await).unwrap();
        assert_eq!(
            list,
            serde_json::json!([
                {"id": 1, "nombre": "Primero"},
                {"id": 2, "nombre": "Segundo"}
            ])
        );
    }

    assert_eq!(
        send(&app, "GET", "/class", None, None).await.status(),
        StatusCode::UNAUTHORIZED
    );
    assert_eq!(
        send(&app, "POST", "/class", None, Some(r#"{"nombre":"No"}"#))
            .await
            .status(),
        StatusCode::UNAUTHORIZED
    );
    assert_eq!(
        send(&app, "GET", "/class", Some(&admin), None)
            .await
            .status(),
        StatusCode::OK
    );
}

#[tokio::test]
async fn deleting_class_removes_its_memberships() {
    let (app, pool) = app_with_pool().await;
    let admin = admin_token(&app).await;
    assert_eq!(
        send(
            &app,
            "POST",
            "/users",
            Some(&admin),
            Some(r#"{"username":"teacher-with-class","password":"secret","role":"Profesor"}"#)
        )
        .await
        .status(),
        StatusCode::OK
    );
    let class_id: i64 = sqlx::query_scalar("SELECT idClase FROM Clase WHERE nombre = 'Primero'")
        .fetch_one(&pool)
        .await
        .unwrap();
    let teacher_id: String =
        sqlx::query_scalar("SELECT uuid FROM Usuario WHERE Usuario = 'teacher-with-class'")
            .fetch_one(&pool)
            .await
            .unwrap();
    sqlx::query("INSERT INTO Clase_Tiene_Profesor (idClase, idProfesor) VALUES (?, ?)")
        .bind(class_id)
        .bind(teacher_id)
        .execute(&pool)
        .await
        .unwrap();
    assert_eq!(
        send(
            &app,
            "DELETE",
            &format!("/class/{class_id}"),
            Some(&admin),
            None
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );

    let student = send(&app, "GET", "/users/student-user", Some(&admin), None).await;
    let student: serde_json::Value =
        serde_json::from_str(&common::response_text(student).await).unwrap();
    assert_eq!(student["classes"], serde_json::json!([]));

    let memberships: i64 =
        sqlx::query_scalar("SELECT COUNT(*) FROM Clase_Tiene_Alumno WHERE idClase = ?")
            .bind(class_id)
            .fetch_one(&pool)
            .await
            .unwrap();
    assert_eq!(memberships, 0);

    let professor_memberships: i64 =
        sqlx::query_scalar("SELECT COUNT(*) FROM Clase_Tiene_Profesor WHERE idClase = ?")
            .bind(class_id)
            .fetch_one(&pool)
            .await
            .unwrap();
    assert_eq!(professor_memberships, 0);
}
