//! Modelos que representan entidades persistidas en la base de datos.

use serde::{Deserialize, Serialize};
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

#[derive(Clone, Copy, Deserialize, Serialize, ToSchema, Debug)]
pub enum UserRole {
    /// Rol de la tabla `Administrador`.
    Admin,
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
            UserRole::Alumno => write!(f, "Alumno"),
            UserRole::Familiar => write!(f, "Familiar"),
            UserRole::Profesor => write!(f, "Profesor"),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn display_matches_database_role_names() {
        assert_eq!(UserRole::Admin.to_string(), "Administrador");
        assert_eq!(UserRole::Alumno.to_string(), "Alumno");
        assert_eq!(UserRole::Profesor.to_string(), "Profesor");
        assert_eq!(UserRole::Familiar.to_string(), "Familiar");
    }

    #[test]
    fn serializes_and_deserializes_role_names() {
        for (role, name) in [
            (UserRole::Admin, "\"Admin\""),
            (UserRole::Alumno, "\"Alumno\""),
            (UserRole::Profesor, "\"Profesor\""),
            (UserRole::Familiar, "\"Familiar\""),
        ] {
            assert_eq!(serde_json::to_string(&role).unwrap(), name);
            let parsed: UserRole = serde_json::from_str(name).unwrap();
            assert_eq!(parsed.to_string(), role.to_string());
        }
    }

    #[test]
    fn rejects_unknown_role_names() {
        assert!(serde_json::from_str::<UserRole>("\"Administrador\"").is_err());
        assert!(serde_json::from_str::<UserRole>("\"Desconocido\"").is_err());
    }
}
