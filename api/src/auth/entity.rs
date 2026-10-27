//! Modelos que representan entidades persistidas en la base de datos.

/// Usuario de la tabla `Usuario`, con lo necesario para validar el login.
#[derive(Debug, Clone)]
pub struct User {
    pub id: i64,
    pub username: String,
    /// Hash argon2 de la contraseña (nunca la contraseña en claro).
    pub password_hash: String,
}

/// Roles representados por las tablas de la base de datos.
#[derive(Clone, Copy)]
pub enum UserRole {
    Admin,
    Tutor,
    Alumno,
    Profesor,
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
