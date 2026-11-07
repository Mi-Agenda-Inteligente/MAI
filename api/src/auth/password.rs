//! Argon2 password hashing and verification utilities.

use argon2::{Argon2, PasswordHash, PasswordHasher, PasswordVerifier};

/// Generates an argon2 hash with a random salt.
///
/// # Errores
///
/// Devuelve el error del proveedor Argon2 si no puede generar o serializar el
/// hash.
///
/// # Ejemplos
///
/// Al registrar un usuario, la capa de persistencia prepara el valor que se
/// guardará en la columna `contrasena` de `Usuario`:
///
/// ```text
/// # use api::auth::password::{hash_password, verify_password};
/// fn password_for_storage(password: &str) -> Result<String, argon2::password_hash::Error> {
///     hash_password(password)
/// }
///
/// let stored_hash = password_for_storage("secret")?;
/// assert_ne!(stored_hash, "secret");
/// assert!(verify_password("secret", &stored_hash));
/// # Ok::<(), argon2::password_hash::Error>(())
/// ```
pub fn hash_password(password: &str) -> Result<String, argon2::password_hash::Error> {
    Ok(Argon2::default()
        .hash_password(password.as_bytes())?
        .to_string())
}

/// Verifies a password against an argon2 hash.
///
/// Devuelve `false` tanto para una contraseña incorrecta como para un hash
/// inválido.
///
/// # Ejemplos
///
/// Durante el login, el backend recibe las credenciales de la petición,
/// recupera el hash almacenado y decide si permite continuar:
///
/// ```text
/// # use api::auth::password::{hash_password, verify_password};
/// fn valid_login(password_from_request: &str, stored_hash: &str) -> bool {
///     verify_password(password_from_request, stored_hash)
/// }
///
/// let stored_hash = hash_password("secret")?;
/// assert!(valid_login("secret", &stored_hash));
/// assert!(!valid_login("wrong", &stored_hash));
/// # Ok::<(), argon2::password_hash::Error>(())
/// ```
pub fn verify_password(password: &str, password_hash: &str) -> bool {
    let Ok(hash) = PasswordHash::new(password_hash) else {
        return false;
    };

    Argon2::default()
        .verify_password(password.as_bytes(), &hash)
        .is_ok()
}
