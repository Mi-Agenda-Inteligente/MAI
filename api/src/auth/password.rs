//! Utilidades de hash y verificación de contraseñas con argon2.

use argon2::{Argon2, PasswordHash, PasswordHasher, PasswordVerifier};

/// Genera un hash argon2 con sal aleatoria.
pub fn hash_password(password: &str) -> Result<String, argon2::password_hash::Error> {
    Ok(Argon2::default()
        .hash_password(password.as_bytes())?
        .to_string())
}

/// Comprueba una contraseña contra un hash argon2.
pub fn verify_password(password: &str, password_hash: &str) -> bool {
    let Ok(parsed_hash) = PasswordHash::new(password_hash) else {
        return false;
    };

    Argon2::default()
        .verify_password(password.as_bytes(), &parsed_hash)
        .is_ok()
}
