mod common;

use axum::http::StatusCode;

#[test]
fn openapi_document_is_serializable_and_contains_routes() {
    let openapi = api::openapi();
    let json = serde_json::to_value(&openapi).expect("OpenAPI should serialize to JSON");

    assert_eq!(json["info"]["title"], "MAI API");
    assert_eq!(json["info"]["version"], env!("CARGO_PKG_VERSION"));
    assert!(json["paths"]["/alum/{id}/act/{idAct}/completa"]["post"].is_object());
    assert!(json["paths"]["/class"]["get"].is_object());
    assert!(json["paths"]["/class"]["post"].is_object());
    assert!(json["paths"]["/class/{id}"]["get"].is_object());
    assert!(json["paths"]["/class/{id}"]["patch"].is_object());
    assert!(json["paths"]["/class/{id}"]["put"].is_object());
    assert!(json["paths"]["/class/{id}"]["delete"].is_object());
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
