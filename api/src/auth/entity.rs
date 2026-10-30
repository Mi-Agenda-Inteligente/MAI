//! Modelos que representan entidades persistidas en la base de datos.

use serde::Deserialize;
use utoipa::ToSchema;

/// Usuario de la tabla `Usuario`, con lo necesario para validar el login.
#[derive(Debug, Clone)]
pub struct User {
    /// Identificador de la fila en `Usuario`.
    pub id: String,
    /// Nombre usado para iniciar sesión.
    pub username: String,
    /// Hash argon2 de la contraseña (nunca la contraseña en claro).
    pub password_hash: String,
}

/// Roles representados por las tablas de la base de datos.
///
/// # Ejemplos
///
/// Al autorizar una operación administrativa, el backend convierte el rol en
/// el nombre de la tabla que debe consultar:
///
/// ```
/// # use api::auth::UserRole;
/// fn table_for_role(role: UserRole) -> String {
///     role.to_string()
/// }
///
/// let role = UserRole::Admin;
/// let table = table_for_role(role);
/// assert_eq!(table, "Administrador");
/// ```
#[derive(Clone, Copy, Deserialize, ToSchema, Debug)]
pub enum UserRole {
    /// Rol de la tabla `Administrador`.
    Admin,
    /// Rol base de la tabla `Tutor`.
    Tutor,
    /// Rol asociado a la tabla `Alumno`.
    Alumno,
    /// Rol asociado a la tabla `Profesor`.
    Profesor,
    /// Rol asociado a la tabla `Familiar`.
    Familiar,
}

impl std::fmt::Display for UserRole {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            UserRole::Admin => write!(f, "Administrador"),
            UserRole::Tutor => write!(f, "Tutor"),
            UserRole::Alumno => write!(f, "Alumno"),
            UserRole::Familiar => write!(f, "Familiar"),
            UserRole::Profesor => write!(f, "Profesor"),
        }
    }
}
