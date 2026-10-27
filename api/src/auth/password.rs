//! Argon2 password hashing and verification utilities.

use argon2::{Argon2, PasswordHash, PasswordHasher, PasswordVerifier};

/// Generates an argon2 hash with a random salt.
pub fn hashPassword(password: &str) -> Result<String, argon2::password_hash::Error> {
    Ok(Argon2::default()
        .hash_password(password.as_bytes())?
        .to_string())
}

/// Verifies a password against an argon2 hash.
pub fn verifyPassword(password: &str, passwordHash: &str) -> bool {
    let Ok(hash) = PasswordHash::new(passwordHash) else {
        return false;
    };

    Argon2::default()
        .verify_password(password.as_bytes(), &hash)
        .is_ok()
}
