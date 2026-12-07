use serde::{Deserialize, Serialize};
use utoipa::ToSchema;

#[derive(Debug, Clone, Deserialize, Serialize, ToSchema)]
pub struct ClassResponse {
    pub id: i64,
    pub nombre: String,
}

#[derive(Debug, Clone, Deserialize, Serialize, ToSchema)]
pub struct ClassMemberResponse {
    pub id: String,
    pub username: String,
}

#[derive(Debug, Clone, Deserialize, ToSchema)]
pub struct ClassRequest {
    pub nombre: String,
}
