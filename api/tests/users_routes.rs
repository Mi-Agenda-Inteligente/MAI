mod common;

use axum::http::StatusCode;

use common::{admin_token, app, login_token, send, student_token};

#[tokio::test]
async fn create_user_defaults_to_student_and_duplicate_names_conflict() {
    let app = app().await;
    let admin = admin_token(&app).await;

    assert_eq!(
        send(
            &app,
            "POST",
            "/users",
            Some(&admin),
            Some(r#"{"username":"new-student","password":"secret"}"#)
        )
        .await
        .status(),
        StatusCode::OK
    );
    assert!(login_token(&app, "new-student", "secret").await.len() > 10);

    let created = send(
        &app,
        "GET",
        "/users?username=new-student",
        Some(&admin),
        None,
    )
    .await;
    assert_eq!(created.status(), StatusCode::OK);
    let created: serde_json::Value = serde_json::from_str(&common::response_text(created).await)
        .expect("users response should be JSON");
    assert_eq!(created[0]["role"], "Alumno");
    assert_eq!(created[0]["classes"], serde_json::json!([]));

    assert_eq!(
        send(
            &app,
            "POST",
            "/users",
            Some(&admin),
            Some(r#"{"username":"new-student","password":"another-secret"}"#)
        )
        .await
        .status(),
        StatusCode::CONFLICT
    );
}

#[tokio::test]
async fn professors_can_create_only_students_and_access_their_tutees() {
    let app = app().await;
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

    assert_eq!(
        send(
            &app,
            "POST",
            "/users",
            Some(&teacher),
            Some(r#"{"username":"tutee","password":"secret"}"#)
        )
        .await
        .status(),
        StatusCode::OK
    );
    for role in ["Admin", "Profesor", "Familiar"] {
        assert_eq!(
            send(
                &app,
                "POST",
                "/users",
                Some(&teacher),
                Some(&format!(
                    r#"{{"username":"blocked-{role}","password":"secret","role":"{role}"}}"#
                ))
            )
            .await
            .status(),
            StatusCode::FORBIDDEN
        );
    }

    let students = send(&app, "GET", "/alum", Some(&teacher), None).await;
    assert_eq!(students.status(), StatusCode::OK);
    let students: serde_json::Value = serde_json::from_str(&common::response_text(students).await)
        .expect("student list should be JSON");
    assert_eq!(students.as_array().map(Vec::len), Some(1));
    assert_eq!(students[0]["username"], "tutee");
    let tutee_id = students[0]["id"]
        .as_str()
        .expect("tutee id should be a string");

    for (method, path, body) in [
        ("POST", format!("/users/{tutee_id}/classes/1"), None),
        ("DELETE", format!("/users/{tutee_id}/classes/1"), None),
        ("POST", format!("/users/{tutee_id}/classes"), Some("[1]")),
        ("DELETE", format!("/users/{tutee_id}/classes"), None),
    ] {
        assert_eq!(
            send(&app, method, &path, Some(&teacher), body)
                .await
                .status(),
            StatusCode::FORBIDDEN,
            "tutors cannot change class memberships"
        );
    }

    assert_eq!(
        send(&app, "GET", "/users/student-user", Some(&teacher), None)
            .await
            .status(),
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        send(
            &app,
            "GET",
            &format!("/users/{tutee_id}"),
            Some(&teacher),
            None
        )
        .await
        .status(),
        StatusCode::OK
    );
}

#[tokio::test]
async fn user_listing_is_admin_only_and_filters_are_composable() {
    let app = app().await;
    let admin = admin_token(&app).await;
    let student = student_token(&app).await;

    assert_eq!(
        send(&app, "GET", "/users", Some(&student), None)
            .await
            .status(),
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        send(&app, "GET", "/users", None, None).await.status(),
        StatusCode::UNAUTHORIZED
    );

    let filtered = send(
        &app,
        "GET",
        "/users?username=tud&role=Alumno",
        Some(&admin),
        None,
    )
    .await;
    assert_eq!(filtered.status(), StatusCode::OK);
    let filtered: serde_json::Value = serde_json::from_str(&common::response_text(filtered).await)
        .expect("filtered users response should be JSON");
    assert_eq!(filtered.as_array().map(Vec::len), Some(1));
    assert_eq!(filtered[0]["username"], "student");
    assert!(filtered[0].get("class").is_none());

    let empty = send(&app, "GET", "/users?username=missing", Some(&admin), None).await;
    assert_eq!(empty.status(), StatusCode::OK);
    assert_eq!(
        serde_json::from_str::<Vec<serde_json::Value>>(&common::response_text(empty).await)
            .expect("empty user list should be JSON")
            .len(),
        0
    );
    let injected = send(
        &app,
        "GET",
        "/users?username=%27%20OR%201%3D1%20--",
        Some(&admin),
        None,
    )
    .await;
    assert_eq!(injected.status(), StatusCode::OK);
    assert!(
        serde_json::from_str::<Vec<serde_json::Value>>(&common::response_text(injected).await)
            .expect("injection-like search should return a JSON list")
            .is_empty()
    );
    assert_eq!(
        send(&app, "GET", "/users?role=unknown", Some(&admin), None)
            .await
            .status(),
        StatusCode::BAD_REQUEST
    );
}

#[tokio::test]
async fn user_detail_enforces_access_and_decrypts_photo() {
    let app = app().await;
    let admin = admin_token(&app).await;
    let student = student_token(&app).await;

    let own_student = send(&app, "GET", "/users/student-user", Some(&student), None).await;
    assert_eq!(own_student.status(), StatusCode::OK);
    let own_student: serde_json::Value =
        serde_json::from_str(&common::response_text(own_student).await)
            .expect("user response should be JSON");
    assert_eq!(own_student["username"], "student");
    assert_eq!(own_student["classes"], serde_json::json!(["Primero"]));
    assert!(own_student.get("class").is_none());

    assert_eq!(
        send(&app, "GET", "/users/admin-user", Some(&student), None)
            .await
            .status(),
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        send(&app, "GET", "/users/missing", Some(&admin), None)
            .await
            .status(),
        StatusCode::NOT_FOUND
    );
    let admin_user = send(&app, "GET", "/users/admin-user", Some(&admin), None).await;
    assert_eq!(admin_user.status(), StatusCode::OK);
    let admin_user: serde_json::Value =
        serde_json::from_str(&common::response_text(admin_user).await)
            .expect("user response should be JSON");
    assert_eq!(admin_user["foto"], "YWRtaW4tcGhvdG8=");
    assert_eq!(admin_user["role"], "Admin");
}

#[tokio::test]
async fn user_routes_return_internal_errors_for_corrupt_ciphertext_or_schema() {
    let (app, pool) = common::app_with_pool().await;
    let admin = admin_token(&app).await;

    sqlx::query("UPDATE Usuario SET foto = ? WHERE uuid = 'admin-user'")
        .bind(vec![1_u8, 2, 3])
        .execute(&pool)
        .await
        .expect("corrupt photo should be stored for this test");
    assert_eq!(
        send(&app, "GET", "/users/admin-user", Some(&admin), None)
            .await
            .status(),
        StatusCode::INTERNAL_SERVER_ERROR
    );

    sqlx::query("DROP TABLE Administrador")
        .execute(&pool)
        .await
        .expect("role table should be dropped");
    assert_eq!(
        send(&app, "GET", "/users", Some(&admin), None)
            .await
            .status(),
        StatusCode::INTERNAL_SERVER_ERROR
    );
}

#[tokio::test]
async fn profile_updates_allow_admin_to_change_username_and_photo_without_changing_classes() {
    let app = app().await;
    let admin = admin_token(&app).await;
    let student = student_token(&app).await;

    assert_eq!(
        send(
            &app,
            "POST",
            "/users/student-user",
            Some(&admin),
            Some(r#"{"username":"admin"}"#)
        )
        .await
        .status(),
        StatusCode::CONFLICT
    );
    assert_eq!(
        send(
            &app,
            "POST",
            "/users/student-user",
            Some(&admin),
            Some(r#"{"username":"renamed-student","foto":"bmV3LXBob3Rv"}"#)
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );
    assert!(
        login_token(&app, "renamed-student", "student-secret")
            .await
            .len()
            > 10
    );

    let user = send(&app, "GET", "/users/student-user", Some(&admin), None).await;
    let user: serde_json::Value =
        serde_json::from_str(&common::response_text(user).await).expect("user should be JSON");
    assert_eq!(user["classes"], serde_json::json!(["Primero"]));
    assert_eq!(user["foto"], "bmV3LXBob3Rv");

    assert_eq!(
        send(
            &app,
            "POST",
            "/users/student-user",
            Some(&student),
            Some(r#"{"username":"not-allowed"}"#)
        )
        .await
        .status(),
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        send(&app, "POST", "/users/missing", Some(&admin), Some("{}"))
            .await
            .status(),
        StatusCode::NOT_FOUND
    );
}

#[tokio::test]
async fn admin_can_add_and_remove_multiple_student_class_memberships() {
    let app = app().await;
    let admin = admin_token(&app).await;

    for class_id in [1, 2] {
        assert_eq!(
            send(
                &app,
                "POST",
                &format!("/users/student-user/classes/{class_id}"),
                Some(&admin),
                None
            )
            .await
            .status(),
            StatusCode::NO_CONTENT
        );
    }
    let user = send(&app, "GET", "/users/student-user", Some(&admin), None).await;
    let user: serde_json::Value = serde_json::from_str(&common::response_text(user).await).unwrap();
    assert_eq!(user["classes"], serde_json::json!(["Primero", "Segundo"]));
    assert_eq!(
        send(
            &app,
            "POST",
            "/users/student-user/classes/1",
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
            "DELETE",
            "/users/student-user/classes/1",
            Some(&admin),
            None
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );
    let user = send(&app, "GET", "/users/student-user", Some(&admin), None).await;
    let user: serde_json::Value = serde_json::from_str(&common::response_text(user).await).unwrap();
    assert_eq!(user["classes"], serde_json::json!(["Segundo"]));
}

#[tokio::test]
async fn class_membership_routes_check_permissions_and_resource_existence() {
    let app = app().await;
    let admin = admin_token(&app).await;
    let student = student_token(&app).await;

    assert_eq!(
        send(
            &app,
            "POST",
            "/users/student-user/classes/1",
            Some(&student),
            None
        )
        .await
        .status(),
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        send(
            &app,
            "POST",
            "/users/student-user/classes/99",
            Some(&admin),
            None
        )
        .await
        .status(),
        StatusCode::NOT_FOUND
    );
    assert_eq!(
        send(
            &app,
            "DELETE",
            "/users/student-user/classes/99",
            Some(&admin),
            None
        )
        .await
        .status(),
        StatusCode::NOT_FOUND
    );
    assert_eq!(
        send(
            &app,
            "POST",
            "/users/admin-user/classes/1",
            Some(&admin),
            None
        )
        .await
        .status(),
        StatusCode::UNPROCESSABLE_ENTITY
    );
    assert_eq!(
        send(&app, "POST", "/users/student-user/classes/1", None, None)
            .await
            .status(),
        StatusCode::UNAUTHORIZED
    );
}

#[tokio::test]
async fn user_update_rejects_class_memberships_field() {
    let app = app().await;
    let admin = admin_token(&app).await;
    assert_eq!(
        send(
            &app,
            "POST",
            "/users/student-user",
            Some(&admin),
            Some(r#"{"classes":[1]}"#)
        )
        .await
        .status(),
        StatusCode::UNPROCESSABLE_ENTITY
    );
}

#[tokio::test]
async fn professor_can_belong_to_multiple_classes() {
    let app = app().await;
    let admin = admin_token(&app).await;
    assert_eq!(
        send(
            &app,
            "POST",
            "/users",
            Some(&admin),
            Some(
                r#"{"username":"teacher-multiple-classes","password":"secret","role":"Profesor"}"#
            )
        )
        .await
        .status(),
        StatusCode::OK
    );
    let response = send(
        &app,
        "GET",
        "/users?username=teacher-multiple-classes",
        Some(&admin),
        None,
    )
    .await;
    let users: serde_json::Value =
        serde_json::from_str(&common::response_text(response).await).unwrap();
    let id = users[0]["id"].as_str().unwrap();

    for class_id in [1, 2] {
        assert_eq!(
            send(
                &app,
                "POST",
                &format!("/users/{id}/classes/{class_id}"),
                Some(&admin),
                None
            )
            .await
            .status(),
            StatusCode::NO_CONTENT
        );
    }
    let user = send(&app, "GET", &format!("/users/{id}"), Some(&admin), None).await;
    let user: serde_json::Value = serde_json::from_str(&common::response_text(user).await).unwrap();
    assert_eq!(user["classes"], serde_json::json!(["Primero", "Segundo"]));
}

#[tokio::test]
async fn bulk_class_routes_add_atomically_and_remove_all_memberships() {
    let app = app().await;
    let admin = admin_token(&app).await;

    assert_eq!(
        send(
            &app,
            "POST",
            "/users/student-user/classes",
            Some(&admin),
            Some("[1,2,2]")
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );
    let user = send(&app, "GET", "/users/student-user", Some(&admin), None).await;
    let user: serde_json::Value = serde_json::from_str(&common::response_text(user).await).unwrap();
    assert_eq!(user["classes"], serde_json::json!(["Primero", "Segundo"]));

    assert_eq!(
        send(
            &app,
            "POST",
            "/users/student-user/classes",
            Some(&admin),
            Some("[1,999]")
        )
        .await
        .status(),
        StatusCode::NOT_FOUND
    );
    let user = send(&app, "GET", "/users/student-user", Some(&admin), None).await;
    let user: serde_json::Value = serde_json::from_str(&common::response_text(user).await).unwrap();
    assert_eq!(user["classes"], serde_json::json!(["Primero", "Segundo"]));

    assert_eq!(
        send(
            &app,
            "DELETE",
            "/users/student-user/classes",
            Some(&admin),
            None
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );
    let user = send(&app, "GET", "/users/student-user", Some(&admin), None).await;
    let user: serde_json::Value = serde_json::from_str(&common::response_text(user).await).unwrap();
    assert_eq!(user["classes"], serde_json::json!([]));
}

#[tokio::test]
async fn password_changes_check_permissions_and_current_password() {
    let app = app().await;
    let admin = admin_token(&app).await;
    let student = student_token(&app).await;

    assert_eq!(
        send(
            &app,
            "POST",
            "/users/student-user/password",
            Some(&student),
            Some(r#"{"new_password":"changed"}"#)
        )
        .await
        .status(),
        StatusCode::BAD_REQUEST
    );
    assert_eq!(
        send(
            &app,
            "POST",
            "/users/student-user/password",
            Some(&student),
            Some(r#"{"current_password":"wrong","new_password":"changed"}"#)
        )
        .await
        .status(),
        StatusCode::BAD_REQUEST
    );
    assert_eq!(
        send(
            &app,
            "POST",
            "/users/admin-user/password",
            Some(&student),
            Some(r#"{"new_password":"changed"}"#)
        )
        .await
        .status(),
        StatusCode::FORBIDDEN
    );

    assert_eq!(
        send(
            &app,
            "POST",
            "/users/student-user/password",
            Some(&admin),
            Some(r#"{"new_password":"admin-reset"}"#)
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        send(&app, "GET", "/auth/me", Some(&student), None)
            .await
            .status(),
        StatusCode::UNAUTHORIZED
    );
    let updated_student_token = login_token(&app, "student", "admin-reset").await;
    assert_eq!(
        send(
            &app,
            "POST",
            "/users/student-user/password",
            Some(&updated_student_token),
            Some(r#"{"current_password":"wrong","new_password":"next"}"#)
        )
        .await
        .status(),
        StatusCode::BAD_REQUEST
    );
    assert_eq!(
        send(
            &app,
            "POST",
            "/users/student-user/password",
            Some(&updated_student_token),
            Some(r#"{"current_password":"admin-reset","new_password":"next"}"#)
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );
    assert!(login_token(&app, "student", "next").await.len() > 10);
    assert_eq!(
        send(
            &app,
            "POST",
            "/users/missing/password",
            Some(&admin),
            Some(r#"{"new_password":"changed"}"#)
        )
        .await
        .status(),
        StatusCode::NOT_FOUND
    );
}

#[tokio::test]
async fn role_changes_cover_permissions_missing_users_and_last_admin() {
    let app = app().await;
    let admin = admin_token(&app).await;
    let student = student_token(&app).await;

    assert_eq!(
        send(
            &app,
            "POST",
            "/users/student-user/role",
            Some(&student),
            Some(r#"{"role":"Profesor"}"#)
        )
        .await
        .status(),
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        send(
            &app,
            "POST",
            "/users/missing/role",
            Some(&admin),
            Some(r#"{"role":"Profesor"}"#)
        )
        .await
        .status(),
        StatusCode::NOT_FOUND
    );
    assert_eq!(
        send(
            &app,
            "POST",
            "/users/admin-user/role",
            Some(&admin),
            Some(r#"{"role":"Familiar"}"#)
        )
        .await
        .status(),
        StatusCode::CONFLICT
    );

    assert_eq!(
        send(
            &app,
            "POST",
            "/users/student-user/role",
            Some(&admin),
            Some(r#"{"role":"Profesor"}"#)
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );
    assert!(login_token(&app, "student", "student-secret").await.len() > 10);
    let promoted = send(&app, "GET", "/users/student-user", Some(&admin), None).await;
    let promoted: serde_json::Value = serde_json::from_str(&common::response_text(promoted).await)
        .expect("user response should be JSON");
    assert_eq!(promoted["role"], "Profesor");
    assert_eq!(promoted["classes"], serde_json::json!([]));
}

#[tokio::test]
async fn accessibility_options_on_create_and_update_routes() {
    let app = app().await;
    let admin = admin_token(&app).await;

    // 1. Create student without accessibility options -> uses default (independencia = false)
    assert_eq!(
        send(
            &app,
            "POST",
            "/users",
            Some(&admin),
            Some(r#"{"username":"student-defaults","password":"secret"}"#)
        )
        .await
        .status(),
        StatusCode::OK
    );

    let res = send(
        &app,
        "GET",
        "/users?username=student-defaults",
        Some(&admin),
        None,
    )
    .await;
    let list: serde_json::Value = serde_json::from_str(&common::response_text(res).await).unwrap();
    let id_default = list[0]["id"].as_str().unwrap();

    let detail = send(
        &app,
        "GET",
        &format!("/users/{id_default}"),
        Some(&admin),
        None,
    )
    .await;
    let detail: serde_json::Value =
        serde_json::from_str(&common::response_text(detail).await).unwrap();
    assert_eq!(detail["opciones_accesibilidad"]["independencia"], false);
    assert_eq!(detail["opciones_personalizacion"]["confeti"], false);
    assert_eq!(detail["opciones_personalizacion"]["tamano_letra"], false);
    assert_eq!(
        detail["opciones_personalizacion"]["tema"],
        serde_json::Value::Null
    );
    assert_eq!(detail["opciones_personalizacion"]["recordatorio"], false);

    // 2. Create student with explicit accessibility options (independencia = true)
    assert_eq!(
        send(
            &app,
            "POST",
            "/users",
            Some(&admin),
            Some(
                r#"{"username":"student-custom","password":"secret","opciones_accesibilidad":{"independencia":true,"menos_estimulos":true,"alumno_pictogramas":true,"alumno_texto":false,"contraste_alto":true,"transiciones_lentas":true},"opciones_personalizacion":{"confeti":true,"tamano_letra":true,"tema":"oscuro","recordatorio":true}}"#
            )
        )
        .await
        .status(),
        StatusCode::OK
    );

    let res = send(
        &app,
        "GET",
        "/users?username=student-custom",
        Some(&admin),
        None,
    )
    .await;
    let list: serde_json::Value = serde_json::from_str(&common::response_text(res).await).unwrap();
    let id_custom = list[0]["id"].as_str().unwrap();

    let detail = send(
        &app,
        "GET",
        &format!("/users/{id_custom}"),
        Some(&admin),
        None,
    )
    .await;
    let detail: serde_json::Value =
        serde_json::from_str(&common::response_text(detail).await).unwrap();
    assert_eq!(detail["opciones_accesibilidad"]["independencia"], true);
    assert_eq!(detail["opciones_accesibilidad"]["menos_estimulos"], true);
    assert_eq!(detail["opciones_accesibilidad"]["alumno_pictogramas"], true);
    assert_eq!(detail["opciones_accesibilidad"]["alumno_texto"], false);
    assert_eq!(detail["opciones_accesibilidad"]["contraste_alto"], true);
    assert_eq!(
        detail["opciones_accesibilidad"]["transiciones_lentas"],
        true
    );
    assert_eq!(detail["opciones_personalizacion"]["confeti"], true);
    assert_eq!(detail["opciones_personalizacion"]["tamano_letra"], true);
    assert_eq!(detail["opciones_personalizacion"]["tema"], "oscuro");
    assert_eq!(detail["opciones_personalizacion"]["recordatorio"], true);

    // 3. Modify student without passing options -> keeps existing options (remains true)
    assert_eq!(
        send(
            &app,
            "POST",
            &format!("/users/{id_custom}"),
            Some(&admin),
            Some(r#"{"username":"student-custom-renamed"}"#)
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );

    let detail = send(
        &app,
        "GET",
        &format!("/users/{id_custom}"),
        Some(&admin),
        None,
    )
    .await;
    let detail: serde_json::Value =
        serde_json::from_str(&common::response_text(detail).await).unwrap();
    assert_eq!(detail["username"], "student-custom-renamed");
    assert_eq!(detail["opciones_accesibilidad"]["independencia"], true);

    // 4. Modify student with options -> updates them (changes to false)
    assert_eq!(
        send(
            &app,
            "POST",
            &format!("/users/{id_custom}"),
            Some(&admin),
            Some(r#"{"opciones_accesibilidad":{"independencia":false}}"#)
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );

    let detail = send(
        &app,
        "GET",
        &format!("/users/{id_custom}"),
        Some(&admin),
        None,
    )
    .await;
    let detail: serde_json::Value =
        serde_json::from_str(&common::response_text(detail).await).unwrap();
    assert_eq!(detail["opciones_accesibilidad"]["independencia"], false);

    // 5. Personalization options can be updated independently.
    assert_eq!(
        send(
            &app,
            "POST",
            &format!("/users/{id_custom}"),
            Some(&admin),
            Some(
                r#"{"opciones_personalizacion":{"confeti":false,"tamano_letra":false,"tema":"claro","recordatorio":false}}"#
            )
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );
    let detail = send(
        &app,
        "GET",
        &format!("/users/{id_custom}"),
        Some(&admin),
        None,
    )
    .await;
    let detail: serde_json::Value =
        serde_json::from_str(&common::response_text(detail).await).unwrap();
    assert_eq!(detail["opciones_personalizacion"]["confeti"], false);
    assert_eq!(detail["opciones_personalizacion"]["tamano_letra"], false);
    assert_eq!(detail["opciones_personalizacion"]["tema"], "claro");
    assert_eq!(detail["opciones_personalizacion"]["recordatorio"], false);

    // 6. Non-student users have no student options.
    let admin_detail = send(&app, "GET", "/users/admin-user", Some(&admin), None).await;
    let admin_detail: serde_json::Value =
        serde_json::from_str(&common::response_text(admin_detail).await).unwrap();
    assert!(admin_detail["opciones_accesibilidad"].is_null());
    assert!(admin_detail["opciones_personalizacion"].is_null());
}

#[tokio::test]
async fn tutor_can_modify_own_students_but_not_others() {
    let app = app().await;
    let admin = admin_token(&app).await;

    // Crear un profesor/tutor
    assert_eq!(
        send(
            &app,
            "POST",
            "/users",
            Some(&admin),
            Some(r#"{"username":"tutor-prof","password":"secret","role":"Profesor"}"#)
        )
        .await
        .status(),
        StatusCode::OK
    );
    let tutor_token = login_token(&app, "tutor-prof", "secret").await;

    // El profesor crea un alumno: se convierte en su tutor automáticamente
    assert_eq!(
        send(
            &app,
            "POST",
            "/users",
            Some(&tutor_token),
            Some(r#"{"username":"tutee","password":"secret"}"#)
        )
        .await
        .status(),
        StatusCode::OK
    );

    // Obtener el id del alumno creado
    let students = send(&app, "GET", "/alum", Some(&tutor_token), None).await;
    assert_eq!(students.status(), StatusCode::OK);
    let students: serde_json::Value =
        serde_json::from_str(&common::response_text(students).await).expect("JSON list");
    let tutee_id = students[0]["id"]
        .as_str()
        .expect("tutee id should be a string");

    // Crear otro profesor que NO es tutor del alumno
    assert_eq!(
        send(
            &app,
            "POST",
            "/users",
            Some(&admin),
            Some(r#"{"username":"other-prof","password":"secret","role":"Profesor"}"#)
        )
        .await
        .status(),
        StatusCode::OK
    );
    let other_tutor_token = login_token(&app, "other-prof", "secret").await;

    // El tutor puede modificar el perfil de su alumno.
    assert_eq!(
        send(
            &app,
            "POST",
            &format!("/users/{tutee_id}"),
            Some(&tutor_token),
            Some(r#"{"username":"tutee"}"#)
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );

    assert_eq!(
        send(
            &app,
            "POST",
            &format!("/users/{tutee_id}/classes/1"),
            Some(&tutor_token),
            None
        )
        .await
        .status(),
        StatusCode::FORBIDDEN
    );

    // Otro profesor NO puede modificar al alumno (no es su tutor)
    assert_eq!(
        send(
            &app,
            "POST",
            &format!("/users/{tutee_id}"),
            Some(&other_tutor_token),
            Some(r#"{"username":"tutee"}"#)
        )
        .await
        .status(),
        StatusCode::FORBIDDEN
    );

    // El alumno no puede modificarse a sí mismo
    let tutee_token = login_token(&app, "tutee", "secret").await;
    assert_eq!(
        send(
            &app,
            "POST",
            &format!("/users/{tutee_id}"),
            Some(&tutee_token),
            Some(r#"{"username":"tutee"}"#)
        )
        .await
        .status(),
        StatusCode::FORBIDDEN
    );

    // El tutor también puede modificar las opciones de accesibilidad de su alumno
    assert_eq!(
        send(
            &app,
            "POST",
            &format!("/users/{tutee_id}"),
            Some(&tutor_token),
            Some(r#"{"opciones_accesibilidad":{"independencia":true}}"#)
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );

    let detail = send(
        &app,
        "GET",
        &format!("/users/{tutee_id}"),
        Some(&admin),
        None,
    )
    .await;
    let detail: serde_json::Value =
        serde_json::from_str(&common::response_text(detail).await).unwrap();
    assert_eq!(detail["opciones_accesibilidad"]["independencia"], true);
}

#[tokio::test]
async fn tutor_cannot_modify_non_student_users() {
    let app = app().await;
    let admin = admin_token(&app).await;

    // Crear un profesor
    assert_eq!(
        send(
            &app,
            "POST",
            "/users",
            Some(&admin),
            Some(r#"{"username":"tutor-prof","password":"secret","role":"Profesor"}"#)
        )
        .await
        .status(),
        StatusCode::OK
    );
    let tutor_token = login_token(&app, "tutor-prof", "secret").await;

    // Crear otro profesor (no alumno)
    assert_eq!(
        send(
            &app,
            "POST",
            "/users",
            Some(&admin),
            Some(r#"{"username":"other-prof","password":"secret","role":"Profesor"}"#)
        )
        .await
        .status(),
        StatusCode::OK
    );
    let other_prof_id: String = {
        let res = send(
            &app,
            "GET",
            "/users?username=other-prof",
            Some(&admin),
            None,
        )
        .await;
        let list: serde_json::Value =
            serde_json::from_str(&common::response_text(res).await).unwrap();
        list[0]["id"].as_str().unwrap().to_string()
    };

    // Un tutor no puede modificar a otro profesor (solo a sus alumnos)
    assert_eq!(
        send(
            &app,
            "POST",
            &format!("/users/{other_prof_id}"),
            Some(&tutor_token),
            Some(r#"{"username":"other-prof"}"#)
        )
        .await
        .status(),
        StatusCode::FORBIDDEN
    );
}

#[tokio::test]
async fn user_options_all_flags_true_round_trip() {
    let app = app().await;
    let admin = admin_token(&app).await;
    let id = create_option_test_student(
        &app,
        &admin,
        "student-all-true",
        r#"{"independencia":true,"menos_estimulos":true,"alumno_pictogramas":true,"alumno_texto":true,"contraste_alto":true,"transiciones_lentas":true}"#,
        r#"{"confeti":true,"tamano_letra":true,"tema":"oscuro","recordatorio":true}"#,
    )
    .await;

    let detail = get_option_test_detail(&app, &admin, &id).await;
    assert_eq!(
        detail["opciones_accesibilidad"],
        serde_json::json!({
            "independencia": true,
            "menos_estimulos": true,
            "alumno_pictogramas": true,
            "alumno_texto": true,
            "contraste_alto": true,
            "transiciones_lentas": true
        })
    );
    assert_eq!(
        detail["opciones_personalizacion"],
        serde_json::json!({
            "confeti": true,
            "tamano_letra": true,
            "tema": "oscuro",
            "recordatorio": true
        })
    );
}

async fn create_option_test_student(
    app: &axum::Router,
    admin: &str,
    username: &str,
    accessibility: &str,
    personalization: &str,
) -> String {
    let payload = format!(
        r#"{{"username":"{username}","password":"secret","opciones_accesibilidad":{accessibility},"opciones_personalizacion":{personalization}}}"#
    );
    assert_eq!(
        send(app, "POST", "/users", Some(admin), Some(&payload))
            .await
            .status(),
        StatusCode::OK
    );

    let response = send(
        app,
        "GET",
        &format!("/users?username={username}"),
        Some(admin),
        None,
    )
    .await;
    let users: serde_json::Value =
        serde_json::from_str(&common::response_text(response).await).unwrap();
    users[0]["id"].as_str().unwrap().to_owned()
}

async fn get_option_test_detail(app: &axum::Router, admin: &str, id: &str) -> serde_json::Value {
    let response = send(app, "GET", &format!("/users/{id}"), Some(admin), None).await;
    serde_json::from_str(&common::response_text(response).await).unwrap()
}

async fn user_id_by_username(app: &axum::Router, admin: &str, username: &str) -> String {
    let response = send(
        app,
        "GET",
        &format!("/users?username={username}"),
        Some(admin),
        None,
    )
    .await;
    let users: serde_json::Value =
        serde_json::from_str(&common::response_text(response).await).unwrap();
    users[0]["id"].as_str().unwrap().to_owned()
}

async fn update_user_options(app: &axum::Router, admin: &str, id: &str, payload: &str) {
    assert_eq!(
        send(
            app,
            "POST",
            &format!("/users/{id}"),
            Some(admin),
            Some(payload)
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );
}

#[tokio::test]
async fn user_options_all_flags_false_round_trip() {
    let app = app().await;
    let admin = admin_token(&app).await;
    let id = create_option_test_student(
        &app,
        &admin,
        "student-all-false",
        r#"{"independencia":false,"menos_estimulos":false,"alumno_pictogramas":false,"alumno_texto":false,"contraste_alto":false,"transiciones_lentas":false}"#,
        r#"{"confeti":false,"tamano_letra":false,"tema":"claro","recordatorio":false}"#,
    )
    .await;

    let detail = get_option_test_detail(&app, &admin, &id).await;
    assert_eq!(
        detail["opciones_accesibilidad"],
        serde_json::json!({
            "independencia": false,
            "menos_estimulos": false,
            "alumno_pictogramas": false,
            "alumno_texto": false,
            "contraste_alto": false,
            "transiciones_lentas": false
        })
    );
    assert_eq!(
        detail["opciones_personalizacion"],
        serde_json::json!({
            "confeti": false,
            "tamano_letra": false,
            "tema": "claro",
            "recordatorio": false
        })
    );
}

#[tokio::test]
async fn user_options_mixed_values_round_trip() {
    let app = app().await;
    let admin = admin_token(&app).await;
    let id = create_option_test_student(
        &app,
        &admin,
        "student-mixed-options",
        r#"{"independencia":true,"menos_estimulos":false,"alumno_pictogramas":true,"alumno_texto":false,"contraste_alto":true,"transiciones_lentas":false}"#,
        r#"{"confeti":true,"tamano_letra":false,"tema":"oscuro","recordatorio":true}"#,
    )
    .await;

    let detail = get_option_test_detail(&app, &admin, &id).await;
    assert_eq!(
        detail["opciones_accesibilidad"],
        serde_json::json!({
            "independencia": true,
            "menos_estimulos": false,
            "alumno_pictogramas": true,
            "alumno_texto": false,
            "contraste_alto": true,
            "transiciones_lentas": false
        })
    );
    assert_eq!(
        detail["opciones_personalizacion"],
        serde_json::json!({
            "confeti": true,
            "tamano_letra": false,
            "tema": "oscuro",
            "recordatorio": true
        })
    );
}

#[tokio::test]
async fn empty_option_objects_use_defaults() {
    let app = app().await;
    let admin = admin_token(&app).await;
    let id = create_option_test_student(&app, &admin, "student-empty-options", "{}", "{}").await;

    let detail = get_option_test_detail(&app, &admin, &id).await;
    assert_eq!(
        detail["opciones_accesibilidad"],
        serde_json::json!({
            "independencia": false,
            "menos_estimulos": false,
            "alumno_pictogramas": false,
            "alumno_texto": true,
            "contraste_alto": false,
            "transiciones_lentas": false
        })
    );
    assert_eq!(
        detail["opciones_personalizacion"],
        serde_json::json!({
            "confeti": false,
            "tamano_letra": false,
            "tema": null,
            "recordatorio": false
        })
    );
}

#[tokio::test]
async fn omitted_option_fields_use_defaults() {
    let app = app().await;
    let admin = admin_token(&app).await;
    let id = create_option_test_student(
        &app,
        &admin,
        "student-partial-options",
        r#"{"independencia":true}"#,
        r#"{"confeti":true}"#,
    )
    .await;

    let detail = get_option_test_detail(&app, &admin, &id).await;
    assert_eq!(
        detail["opciones_accesibilidad"],
        serde_json::json!({
            "independencia": true,
            "menos_estimulos": false,
            "alumno_pictogramas": false,
            "alumno_texto": true,
            "contraste_alto": false,
            "transiciones_lentas": false
        })
    );
    assert_eq!(
        detail["opciones_personalizacion"],
        serde_json::json!({
            "confeti": true,
            "tamano_letra": false,
            "tema": null,
            "recordatorio": false
        })
    );
}

#[tokio::test]
async fn empty_theme_is_preserved() {
    let app = app().await;
    let admin = admin_token(&app).await;
    let id =
        create_option_test_student(&app, &admin, "student-empty-theme", "{}", r#"{"tema":""}"#)
            .await;

    let detail = get_option_test_detail(&app, &admin, &id).await;
    assert_eq!(detail["opciones_personalizacion"]["tema"], "");
}

#[tokio::test]
async fn empty_option_objects_reset_to_defaults_on_update() {
    let app = app().await;
    let admin = admin_token(&app).await;
    let id = create_option_test_student(
        &app,
        &admin,
        "student-reset-options",
        r#"{"independencia":true,"menos_estimulos":true,"alumno_pictogramas":true,"alumno_texto":false,"contraste_alto":true,"transiciones_lentas":true}"#,
        r#"{"confeti":true,"tamano_letra":true,"tema":"oscuro","recordatorio":true}"#,
    )
    .await;

    update_user_options(
        &app,
        &admin,
        &id,
        r#"{"opciones_accesibilidad":{},"opciones_personalizacion":{}}"#,
    )
    .await;

    let detail = get_option_test_detail(&app, &admin, &id).await;
    assert_eq!(
        detail["opciones_accesibilidad"],
        serde_json::json!({
            "independencia": false,
            "menos_estimulos": false,
            "alumno_pictogramas": false,
            "alumno_texto": true,
            "contraste_alto": false,
            "transiciones_lentas": false
        })
    );
    assert_eq!(
        detail["opciones_personalizacion"],
        serde_json::json!({
            "confeti": false,
            "tamano_letra": false,
            "tema": null,
            "recordatorio": false
        })
    );
}

#[tokio::test]
async fn omitted_option_fields_use_defaults_on_update() {
    let app = app().await;
    let admin = admin_token(&app).await;
    let id = create_option_test_student(
        &app,
        &admin,
        "student-partial-update",
        r#"{"independencia":false,"menos_estimulos":true,"alumno_pictogramas":true,"alumno_texto":false,"contraste_alto":true,"transiciones_lentas":true}"#,
        r#"{"confeti":false,"tamano_letra":true,"tema":"oscuro","recordatorio":true}"#,
    )
    .await;

    update_user_options(
        &app,
        &admin,
        &id,
        r#"{"opciones_accesibilidad":{"independencia":true},"opciones_personalizacion":{"confeti":true}}"#,
    )
    .await;

    let detail = get_option_test_detail(&app, &admin, &id).await;
    assert_eq!(
        detail["opciones_accesibilidad"],
        serde_json::json!({
            "independencia": true,
            "menos_estimulos": false,
            "alumno_pictogramas": false,
            "alumno_texto": true,
            "contraste_alto": false,
            "transiciones_lentas": false
        })
    );
    assert_eq!(
        detail["opciones_personalizacion"],
        serde_json::json!({
            "confeti": true,
            "tamano_letra": false,
            "tema": null,
            "recordatorio": false
        })
    );
}

#[tokio::test]
async fn nullable_theme_can_be_cleared() {
    let app = app().await;
    let admin = admin_token(&app).await;
    let id = create_option_test_student(
        &app,
        &admin,
        "student-null-theme",
        "{}",
        r#"{"tema":"oscuro"}"#,
    )
    .await;

    assert_eq!(
        send(
            &app,
            "POST",
            &format!("/users/{id}"),
            Some(&admin),
            Some(r#"{"opciones_personalizacion":{"tema":null}}"#)
        )
        .await
        .status(),
        StatusCode::NO_CONTENT
    );

    let detail = get_option_test_detail(&app, &admin, &id).await;
    assert!(detail["opciones_personalizacion"]["tema"].is_null());
}

#[tokio::test]
async fn creating_non_student_ignores_student_options() {
    let app = app().await;
    let admin = admin_token(&app).await;

    assert_eq!(
        send(
            &app,
            "POST",
            "/users",
            Some(&admin),
            Some(
                r#"{"username":"teacher-with-options","password":"secret","role":"Profesor","opciones_accesibilidad":{"independencia":true,"menos_estimulos":true,"alumno_pictogramas":true,"alumno_texto":true,"contraste_alto":true,"transiciones_lentas":true},"opciones_personalizacion":{"confeti":true,"tamano_letra":true,"tema":"oscuro","recordatorio":true}}"#
            )
        )
        .await
        .status(),
        StatusCode::OK
    );

    let id = user_id_by_username(&app, &admin, "teacher-with-options").await;
    let detail = get_option_test_detail(&app, &admin, &id).await;
    assert!(detail["opciones_accesibilidad"].is_null());
    assert!(detail["opciones_personalizacion"].is_null());
}

#[tokio::test]
async fn updating_non_student_ignores_student_options() {
    let app = app().await;
    let admin = admin_token(&app).await;

    assert_eq!(
        send(
            &app,
            "POST",
            "/users",
            Some(&admin),
            Some(r#"{"username":"teacher-update-options","password":"secret","role":"Profesor"}"#)
        )
        .await
        .status(),
        StatusCode::OK
    );
    let id = user_id_by_username(&app, &admin, "teacher-update-options").await;

    update_user_options(
        &app,
        &admin,
        &id,
        r#"{"opciones_accesibilidad":{"independencia":true,"menos_estimulos":true,"alumno_pictogramas":true,"alumno_texto":true,"contraste_alto":true,"transiciones_lentas":true},"opciones_personalizacion":{"confeti":true,"tamano_letra":true,"tema":"oscuro","recordatorio":true}}"#,
    )
    .await;

    let detail = get_option_test_detail(&app, &admin, &id).await;
    assert!(detail["opciones_accesibilidad"].is_null());
    assert!(detail["opciones_personalizacion"].is_null());
}

#[tokio::test]
async fn student_can_update_own_personalization_but_not_accessibility() {
    let app = app().await;
    let student = student_token(&app).await;

    update_user_options(
        &app,
        &student,
        "student-user",
        r#"{"opciones_personalizacion":{"confeti":true,"tema":"oscuro"}}"#,
    )
    .await;

    let detail = get_option_test_detail(&app, &student, "student-user").await;
    assert_eq!(
        detail["opciones_personalizacion"],
        serde_json::json!({
            "confeti": true,
            "tamano_letra": false,
            "tema": "oscuro",
            "recordatorio": false
        })
    );
    assert_eq!(detail["opciones_accesibilidad"]["independencia"], false);

    assert_eq!(
        send(
            &app,
            "POST",
            "/users/student-user",
            Some(&student),
            Some(r#"{"opciones_accesibilidad":{"independencia":true}}"#)
        )
        .await
        .status(),
        StatusCode::FORBIDDEN
    );

    let detail = get_option_test_detail(&app, &student, "student-user").await;
    assert_eq!(detail["opciones_accesibilidad"]["independencia"], false);
}

#[tokio::test]
async fn only_admins_can_delete_users_and_deletion_revokes_the_session() {
    let app = app().await;
    let admin = admin_token(&app).await;
    let student = student_token(&app).await;

    assert_eq!(
        send(&app, "DELETE", "/users/student-user", Some(&student), None)
            .await
            .status(),
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        send(&app, "DELETE", "/users/missing", Some(&admin), None)
            .await
            .status(),
        StatusCode::NOT_FOUND
    );
    assert_eq!(
        send(&app, "DELETE", "/users/admin-user", Some(&admin), None)
            .await
            .status(),
        StatusCode::CONFLICT,
        "the last administrator cannot be deleted"
    );

    assert_eq!(
        send(
            &app,
            "POST",
            "/users",
            Some(&admin),
            Some(r#"{"username":"borrable","password":"secret"}"#)
        )
        .await
        .status(),
        StatusCode::OK
    );
    let id = user_id_by_username(&app, &admin, "borrable").await;
    let deleted_user_token = login_token(&app, "borrable", "secret").await;

    assert_eq!(
        send(&app, "DELETE", &format!("/users/{id}"), Some(&admin), None)
            .await
            .status(),
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        send(&app, "GET", &format!("/users/{id}"), Some(&admin), None)
            .await
            .status(),
        StatusCode::NOT_FOUND
    );

    // El token del usuario eliminado ya no sirve: la cuenta no existe.
    assert_eq!(
        send(
            &app,
            "GET",
            &format!("/users/{id}"),
            Some(&deleted_user_token),
            None
        )
        .await
        .status(),
        StatusCode::UNAUTHORIZED
    );
}
