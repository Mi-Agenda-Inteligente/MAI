//! Extractor del usuario autenticado a partir de `Authorization: Bearer <token>`.

use axum::{
    extract::{FromRef, FromRequestParts},
    http::{HeaderMap, StatusCode, header, request::Parts},
};

use super::{model::CurrentUser, session::SesionStore};

impl<S> FromRequestParts<S> for CurrentUser
where
    S: Send + Sync,
    SesionStore: FromRef<S>,
{
    type Rejection = StatusCode;

    async fn from_request_parts(parts: &mut Parts, state: &S) -> Result<Self, Self::Rejection> {
        let token = bearer_token(&parts.headers).ok_or(StatusCode::UNAUTHORIZED)?;

        SesionStore::from_ref(state)
            .user_for_token(token)
            .await
            .map_err(|_| StatusCode::INTERNAL_SERVER_ERROR)?
            .ok_or(StatusCode::UNAUTHORIZED)
    }
}

/// Extrae el token de `Authorization: Bearer <token>`.
///
/// El nombre del esquema se compara sin distinguir mayúsculas (RFC 7235).
pub fn bearer_token(headers: &HeaderMap) -> Option<&str> {
    let value = headers.get(header::AUTHORIZATION)?.to_str().ok()?;
    let (scheme, token) = value.split_once(' ')?;

    scheme.eq_ignore_ascii_case("bearer").then_some(token)
}
