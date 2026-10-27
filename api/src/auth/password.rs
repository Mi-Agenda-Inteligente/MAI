//! Argon2 password hashing and verification utilities.

use argon2::{Argon2, PasswordHash, PasswordHasher, PasswordVerifier};

/// Generates an argon2 hash with a random salt.
pub fn hash_password(password: &str) -> Result<String, argon2::password_hash::Error> {
    Ok(Argon2::default()
        .hash_password(password.as_bytes())?
        .to_string())
}

/// Verifies a password against an argon2 hash.
pub fn verify_password(password: &str, password_hash: &str) -> bool {
    let Ok(hash) = PasswordHash::new(password_hash) else {
        return false;
    };

    Argon2::default()
        .verify_password(password.as_bytes(), &hash)
        .is_ok()
}

#[cfg(test)]
/// Tests unitarios para el hash y la verificación de contraseñas.
mod tests {
    use super::{hash_password, verify_password};

    #[test]
    /// Comprueba que una contraseña válida verifica y una incorrecta falla.
    fn hash_password_generates_a_verifiable_hash() {
        let password_hash = hash_password("secret").expect("hashing should succeed");

        assert_ne!(password_hash, "secret");
        assert!(verify_password("secret", &password_hash));
        assert!(!verify_password("wrong", &password_hash));
    }

    #[test]
    /// Comprueba que un hash mal formado se rechaza sin provocar un panic.
    fn verify_password_rejects_invalid_hashes() {
        assert!(!verify_password("secret", "not-a-password-hash"));
    }
}
