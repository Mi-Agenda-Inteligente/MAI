mod common;

use axum::http::StatusCode;

#[test]
fn openapi_document_is_serializable_and_contains_routes() {
    let openapi = api::openapi();
    let json = serde_json::to_value(&openapi).expect("OpenAPI should serialize to JSON");

    assert_eq!(json["info"]["title"], "MAI API");
    assert_eq!(json["info"]["version"], env!("CARGO_PKG_VERSION"));
    assert!(json["paths"]["/alum/{id}/act/{idAct}/completa"]["post"].is_object());
    assert!(
        json["paths"].get("/alum/{id}/tarea-escolar").is_none(),
        "the school task route should no longer exist"
    );
    assert!(json["paths"]["/class"]["get"].is_object());
    assert!(json["paths"]["/class"]["post"].is_object());
    assert!(json["paths"]["/class/{id}"]["get"].is_object());
    assert!(json["paths"]["/class/{id}"]["patch"].is_object());
    assert!(json["paths"]["/class/{id}"]["put"].is_object());
    assert!(json["paths"]["/class/{id}"]["delete"].is_object());
    for (path, method) in [
        ("/class/{id}/prof", "get"),
        ("/class/{id}/prof", "post"),
        ("/class/{id}/prof", "delete"),
        ("/class/{id}/alum", "get"),
        ("/class/{id}/alum", "post"),
        ("/class/{id}/alum", "delete"),
    ] {
        assert!(json["paths"][path][method].is_object());
        assert!(
            json["paths"][path][method]["summary"]
                .as_str()
                .is_some_and(|summary| !summary.is_empty())
        );
    }
    for path in ["/class/{id}/prof", "/class/{id}/alum"] {
        for method in ["post", "delete"] {
            assert_eq!(
                json["paths"][path][method]["requestBody"]["content"]["application/json"]["schema"]
                    ["type"],
                "array"
            );
        }
    }
    for (path, method, summary) in [
        ("/class", "get", "Listar clases"),
        ("/class", "post", "Crear clase"),
        ("/class/{id}", "get", "Consultar clase"),
        ("/class/{id}", "patch", "Renombrar clase parcialmente"),
        ("/class/{id}", "put", "Renombrar clase"),
        ("/class/{id}", "delete", "Eliminar clase"),
    ] {
        let operation = &json["paths"][path][method];
        assert_eq!(operation["summary"], summary);
        assert!(
            operation["description"]
                .as_str()
                .is_some_and(|text| !text.is_empty()),
            "{method} {path} should document its behavior"
        );
    }
    for (path, method, summary) in [
        (
            "/class/{id}/act",
            "get",
            "Listado de actividades de una clase",
        ),
        (
            "/class/{id}/act",
            "post",
            "Asignación de una actividad a una clase",
        ),
        (
            "/class/{id}/act/{idAct}",
            "get",
            "Detalle de una actividad de una clase",
        ),
        (
            "/class/{id}/act/{idAct}",
            "post",
            "Actualización de una actividad de una clase",
        ),
        (
            "/class/{id}/act/{idAct}",
            "delete",
            "Eliminación de una actividad de una clase",
        ),
    ] {
        let operation = &json["paths"][path][method];
        assert!(
            operation.is_object(),
            "{method} {path} should be documented"
        );
        assert_eq!(operation["summary"], summary);
    }
    assert_eq!(
        json["paths"]["/class/{id}/act"]["post"]["requestBody"]["content"]["application/json"]["schema"]
            ["$ref"],
        "#/components/schemas/ActivityRequest"
    );
    assert!(json["components"]["schemas"]["ActivityRequest"]["properties"]["tipo"].is_object());
    assert!(json["components"]["schemas"]["ActivityResponse"]["properties"]["tipo"].is_object());
    assert!(json["components"]["schemas"]["ActivityRequest"]["properties"]["planb_id"].is_object());
    assert!(
        json["components"]["schemas"]["ActivityResponse"]["properties"]["planb_id"].is_object()
    );
    for (path, method, summary) in [
        (
            "/act/planb",
            "get",
            "Listado de planes B del tutor autenticado",
        ),
        ("/act/planb", "post", "Creación de un plan B"),
        ("/act/planb/{id}", "get", "Detalle de un plan B"),
        ("/act/planb/{id}", "post", "Actualización de un plan B"),
        ("/act/planb/{id}", "delete", "Eliminación de un plan B"),
    ] {
        let operation = &json["paths"][path][method];
        assert!(
            operation.is_object(),
            "{method} {path} should be documented"
        );
        assert_eq!(operation["summary"], summary);
    }
    assert_eq!(
        json["paths"]["/act/planb"]["post"]["requestBody"]["content"]["application/json"]["schema"]
            ["$ref"],
        "#/components/schemas/PlanBRequest"
    );
    assert_eq!(
        json["paths"]["/act/planb"]["get"]["responses"]["200"]["content"]["application/json"]["schema"]
            ["items"]["$ref"],
        "#/components/schemas/PlanBResponse"
    );
    for (path, method, summary) in [
        ("/act", "get", "Listado de actividades"),
        ("/act", "post", "Creación de una actividad sin asignar"),
    ] {
        let operation = &json["paths"][path][method];
        assert!(
            operation.is_object(),
            "{method} {path} should be documented"
        );
        assert_eq!(operation["summary"], summary);
    }
    assert_eq!(
        json["paths"]["/act"]["post"]["requestBody"]["content"]["application/json"]["schema"]["$ref"],
        "#/components/schemas/AdminActivityRequest"
    );
    assert_eq!(
        json["paths"]["/act"]["get"]["responses"]["200"]["content"]["application/json"]["schema"]["items"]
            ["$ref"],
        "#/components/schemas/AdminActivityResponse"
    );
    for (path, method, summary) in [
        ("/act/types", "get", "Listar tipos de actividad"),
        ("/act/types", "post", "Crear tipo de actividad"),
        ("/act/types/{id}", "get", "Consultar tipo de actividad"),
        ("/act/types/{id}", "post", "Actualizar tipo de actividad"),
        ("/act/types/{id}", "delete", "Eliminar tipo de actividad"),
    ] {
        let operation = &json["paths"][path][method];
        assert!(
            operation.is_object(),
            "{method} {path} should be documented"
        );
        assert_eq!(operation["summary"], summary);
    }
    assert_eq!(
        json["paths"]["/act/types"]["post"]["requestBody"]["content"]["application/json"]["schema"]
            ["$ref"],
        "#/components/schemas/ActivityTypeRequest"
    );
    assert_eq!(
        json["paths"]["/act/types"]["get"]["responses"]["200"]["content"]["application/json"]["schema"]
            ["items"]["$ref"],
        "#/components/schemas/ActivityTypeResponse"
    );
    for (path, method, summary) in [
        ("/act/comedor", "get", "Listado de menús de alumnos"),
        (
            "/act/comedor/{id_alum}",
            "post",
            "Asignar tipo de menú a un alumno",
        ),
        ("/act/menu", "get", "Listado de menús entregados"),
        (
            "/act/menu/{id_alum}",
            "post",
            "Registrar entrega de menú a un alumno",
        ),
        ("/act/menu/types", "get", "Listar tipos de menú"),
        ("/act/menu/types", "post", "Crear tipo de menú"),
        ("/act/menu/types/{id}", "post", "Actualizar tipo de menú"),
        ("/act/menu/types/{id}", "delete", "Eliminar tipo de menú"),
    ] {
        let operation = &json["paths"][path][method];
        assert!(
            operation.is_object(),
            "{method} {path} should be documented"
        );
        assert_eq!(operation["summary"], summary);
    }
    assert_eq!(
        json["paths"]["/act/comedor"]["get"]["responses"]["200"]["content"]["application/json"]["schema"]
            ["items"]["$ref"],
        "#/components/schemas/StudentMenuResponse"
    );
    assert_eq!(
        json["paths"]["/act/comedor/{id_alum}"]["post"]["requestBody"]["content"]["application/json"]
            ["schema"]["$ref"],
        "#/components/schemas/AssignStudentMenuRequest"
    );
    assert!(
        json["components"]["schemas"]["StudentMenuResponse"]["properties"]["id_menu"].is_object()
    );
    assert_eq!(
        json["paths"]["/act/comedor"]["get"]["parameters"][0]["name"],
        "clase"
    );
    assert_eq!(
        json["paths"]["/act/menu"]["get"]["responses"]["200"]["content"]["application/json"]["schema"]
            ["items"]["$ref"],
        "#/components/schemas/StudentDeliveredMenuResponse"
    );
    assert_eq!(
        json["paths"]["/act/menu/{id_alum}"]["post"]["requestBody"]["content"]["application/json"]
            ["schema"]["$ref"],
        "#/components/schemas/SetDeliveredMenuRequest"
    );
    assert!(
        json["components"]["schemas"]["StudentDeliveredMenuResponse"]["properties"]["entregado"]
            .is_object()
    );
    assert_eq!(
        json["paths"]["/act/menu"]["get"]["parameters"][0]["name"],
        "clase"
    );
    assert_eq!(
        json["paths"]["/act/menu/types"]["post"]["requestBody"]["content"]["application/json"]["schema"]
            ["$ref"],
        "#/components/schemas/MenuTypeRequest"
    );
    assert_eq!(
        json["paths"]["/act/menu/types"]["get"]["responses"]["200"]["content"]["application/json"]
            ["schema"]["items"]["$ref"],
        "#/components/schemas/MenuTypeResponse"
    );
    assert!(json["paths"]["/act/menu/types"]["get"]["security"].is_null());
    assert_eq!(
        json["paths"]["/act/menu/types"]["post"]["security"][0]["bearerAuth"],
        serde_json::json!([])
    );
    assert_eq!(
        json["paths"]["/users/{id}"]["delete"]["operationId"],
        "delete_user"
    );
    assert!(json["paths"]["/users/{id}/classes/{class_id}"]["post"].is_object());
    assert!(json["paths"]["/users/{id}/classes/{class_id}"]["delete"].is_object());
    assert!(json["paths"]["/users/{id}/classes"]["post"].is_object());
    assert!(json["paths"]["/users/{id}/classes"]["delete"].is_object());
    assert_eq!(
        json["paths"]["/users/{id}/classes"]["post"]["requestBody"]["content"]["application/json"]
            ["schema"]["type"],
        "array"
    );
    for schema in ["GetUsersResponse", "GetUserResponse"] {
        assert_eq!(
            json["components"]["schemas"][schema]["properties"]["classes"]["type"],
            "array"
        );
        assert!(json["components"]["schemas"][schema]["properties"]["class"].is_null());
    }
    assert_eq!(
        json["components"]["securitySchemes"]["bearerAuth"]["scheme"],
        "bearer"
    );
}

#[tokio::test]
async fn openapi_json_is_served_by_the_application() {
    let app = common::app().await;

    let response = common::send(&app, "GET", "/docs/openapi.json", None, None).await;
    assert_eq!(response.status(), StatusCode::OK);

    let body = common::response_text(response).await;
    let json: serde_json::Value =
        serde_json::from_str(&body).expect("served OpenAPI should be JSON");
    assert_eq!(json["info"]["title"], "MAI API");
    assert!(json["paths"]["/auth/login"]["post"].is_object());
}
