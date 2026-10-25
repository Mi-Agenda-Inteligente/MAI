use axum::{
    Json, Router,
    extract::{Path, Query},
    routing::get,
};
use serde::{Deserialize, Serialize};
use tokio::net::TcpListener;
use utoipa::{IntoParams, ToSchema};
use utoipa_axum::{router::OpenApiRouter, routes};
use utoipa_scalar::{Scalar, Servable};

/// Representa a un usuario en el sistema.
#[derive(Serialize, Deserialize, ToSchema)]
struct User {
    /// Identificador único del usuario.
    id: u32,
    /// Nombre del usuario.
    name: String,
    /// Correo electrónico (opcional).
    email: Option<String>,
}

/// Datos necesarios para crear un nuevo usuario.
#[derive(Deserialize, ToSchema)]
struct CreateUser {
    name: String,
    email: Option<String>,
}

/// Parámetros de consulta para filtrar la lista de usuarios.
#[derive(Deserialize, IntoParams)]
struct UserQuery {
    /// Filtrar por nombre (búsqueda parcial).
    #[param(example = "Alice")]
    name: Option<String>,
    /// Límite de resultados a devolver.
    #[param(default = 10, minimum = 1, maximum = 100)]
    limit: Option<u32>,
}

/// Obtener un usuario por su ID.
#[utoipa::path(
    get,
    path = "/users/{id}",
    // Documentamos el parámetro de ruta y los de query
    params(
        ("id" = u32, Path, description = "ID único del usuario"),
        UserQuery
    ),
    responses(
        (status = 200, description = "Usuario encontrado", body = User),
        (status = 404, description = "Usuario no encontrado")
    )
)]
async fn get_user(Path(id): Path<u32>, Query(query): Query<UserQuery>) -> Json<User> {
    // Simulación de lógica: usamos el query para variar la respuesta
    let name = query.name.unwrap_or_else(|| format!("User {}", id));
    Json(User {
        id,
        name,
        email: Some("ejemplo@correo.com".to_string()),
    })
}

/// Crear un nuevo usuario.
#[utoipa::path(
    post,
    path = "/users",
    request_body = CreateUser,
    responses(
        (status = 201, description = "Usuario creado exitosamente", body = User),
        (status = 400, description = "Datos inválidos")
    )
)]
async fn create_user(Json(payload): Json<CreateUser>) -> Json<User> {
    // Simulación de creación
    Json(User {
        id: 99,
        name: payload.name,
        email: payload.email,
    })
}

// ---------------------------------------------------------
// Configuración del Router y Scalar UI
// ---------------------------------------------------------

#[tokio::main]
async fn main() {
    // OpenApiRouter une las rutas y genera su documentación OpenAPI
    let (router, openapi) = OpenApiRouter::new()
        .routes(routes!(get_user))
        .routes(routes!(create_user))
        .split_for_parts();

    let app: Router = router
        // Scalar UI en /scalar (genera la documentación desde el OpenAPI)
        .merge(Scalar::with_url("/scalar", openapi))
        // Health check
        .route("/actuator/health", get(|| async { "OK" }));

    // Iniciamos el servidor
    let listener = TcpListener::bind("0.0.0.0:3000").await.unwrap();
    println!("Servidor en http://localhost:3000");
    println!("Documentación en http://localhost:3000/scalar");
    axum::serve(listener, app).await.unwrap();
}
