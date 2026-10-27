use axum::{
    Json,
    routing::{get, post},
};
use jsonwebtoken::{Algorithm, EncodingKey, Header, encode};
use jwt_authorizer::{AuthError, JwtAuthorizer, JwtClaims};
use serde::{Deserialize, Serialize};
use utoipa::{
    ToSchema,
    openapi::security::{HttpAuthScheme, HttpBuilder, SecurityScheme},
};
use utoipa_axum::{router::OpenApiRouter, routes};
use utoipa_scalar::{Scalar, Servable};

// ==================== Claims y Modelos ====================

#[derive(Debug, Serialize, Deserialize, Clone, ToSchema)]
struct UserClaims {
    sub: String,
    company: String,
    exp: usize,
}

#[derive(Deserialize, ToSchema)]
struct LoginRequest {
    username: String,
    password: String,
}

#[derive(Serialize, ToSchema)]
struct LoginResponse {
    token: String,
    token_type: String,
}

#[derive(Serialize, ToSchema)]
struct ProtectedResponse {
    message: String,
    user: String,
    company: String,
}

// ==================== Handlers ====================

#[utoipa::path(
    post,
    path = "/login",
    request_body = LoginRequest,
    responses(
        (status = 200, body = LoginResponse),
        (status = 401, description = "Credenciales inválidas")
    ),
    tag = "auth"
)]
async fn login(Json(payload): Json<LoginRequest>) -> Result<Json<LoginResponse>, String> {
    if payload.username != "admin" || payload.password != "123456" {
        return Err("Credenciales inválidas".to_string());
    }

    let exp = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .unwrap()
        .as_secs() as usize
        + 3600;

    let claims = UserClaims {
        sub: "user_001".to_string(),
        company: "ACME".to_string(),
        exp,
    };

    let private_key = include_bytes!("../private_key.pem");
    let encoding_key = EncodingKey::from_rsa_pem(private_key)
        .map_err(|e| format!("Error clave privada: {}", e))?;

    let token = encode(&Header::new(Algorithm::RS256), &claims, &encoding_key)
        .map_err(|e| format!("Error firmando: {}", e))?;

    Ok(Json(LoginResponse {
        token,
        token_type: "Bearer".to_string(),
    }))
}

#[utoipa::path(
    get,
    path = "/protected",
    responses(
        (status = 200, body = ProtectedResponse),
        (status = 401, description = "No autorizado")
    ),
    security(("bearer_auth" = [])),
    tag = "protected"
)]
async fn protected(
    JwtClaims(user): JwtClaims<UserClaims>,
) -> Result<Json<ProtectedResponse>, AuthError> {
    Ok(Json(ProtectedResponse {
        message: "Acceso concedido".to_string(),
        user: user.sub,
        company: user.company,
    }))
}

#[utoipa::path(
    get,
    path = "/public",
    responses((status = 200, description = "OK")),
    tag = "public"
)]
async fn public() -> &'static str {
    "Interfaz pública"
}

// ==================== Main ====================

#[tokio::main]
async fn main() {
    // 1. Construir el autorizador desde la clave PÚBLICA local
    let authorizer = JwtAuthorizer::<UserClaims>::from_rsa_pem("public_key.pem")
        .build()
        .await
        .expect("No se pudo cargar la clave pública");

    // 2. Crear el router sin ApiDoc
    let (router, mut api) = OpenApiRouter::new()
        .routes(routes!(login))
        .routes(routes!(public))
        .routes(routes!(protected).route_layer(authorizer.into_layer()))
        .split_for_parts();

    // 3. Añadir el esquema de seguridad directamente al OpenApi
    if let Some(components) = api.components.as_mut() {
        components.add_security_scheme(
            "bearer_auth",
            SecurityScheme::Http(
                HttpBuilder::new()
                    .scheme(HttpAuthScheme::Bearer)
                    .bearer_format("JWT")
                    .build(),
            ),
        );
    }

    // 4. Añadir Scalar para la documentación
    let app = router.merge(Scalar::with_url("/docs", api));

    let listener = tokio::net::TcpListener::bind("127.0.0.1:3000")
        .await
        .unwrap();
    println!("Servidor en http://127.0.0.1:3000");
    println!("Documentación en http://127.0.0.1:3000/docs");
    axum::serve(listener, app).await.unwrap();
}
