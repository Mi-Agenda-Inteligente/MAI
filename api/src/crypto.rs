//! Cifrado de datos sensibles almacenados en la base de datos.

use aes_gcm::{
    Aes256Gcm,
    aead::{Aead, Generate, Key, KeyInit, KeySizeUser, Nonce},
};
use std::env::VarError;

use thiserror::Error;

const NONCE_LENGTH: usize = 12;

#[derive(Debug, Error)]
pub enum CryptoError {
    #[error("ENCRYPTION_KEY debe contener 64 caracteres hexadecimales")]
    InvalidKeyLength,
    #[error("ENCRYPTION_KEY contiene caracteres no hexadecimales")]
    InvalidHex,
    #[error("falta la variable de entorno ENCRYPTION_KEY")]
    MissingEnvironment(#[source] VarError),
    #[error("no se pudo generar una clave aleatoria: {0}")]
    KeyGeneration(String),
    #[error("no se pudieron cifrar los datos")]
    Encryption,
    #[error("datos cifrados truncados")]
    Truncated,
    #[error("no se pudieron descifrar los datos")]
    Decryption,
}

/// Clave AES-256 cargada desde configuración segura.
#[derive(Clone)]
pub struct EncryptionKey(Key<Aes256Gcm>);

impl EncryptionKey {
    /// Genera una clave AES-256 aleatoria codificada en hexadecimal.
    pub fn generate_hex() -> Result<String, CryptoError> {
        let key = Key::<Aes256Gcm>::try_generate()
            .map_err(|error| CryptoError::KeyGeneration(error.to_string()))?;
        let mut encoded = String::with_capacity(64);
        for byte in key.iter() {
            use std::fmt::Write;
            write!(&mut encoded, "{byte:02x}").expect("writing to a String should not fail");
        }
        Ok(encoded)
    }

    /// Construye una clave a partir de 64 caracteres hexadecimales.
    pub fn from_hex(value: &str) -> Result<Self, CryptoError> {
        let bytes = value.as_bytes();
        if bytes.len() != Aes256Gcm::key_size() * 2 {
            return Err(CryptoError::InvalidKeyLength);
        }

        let mut key = [0; 32];
        let (pairs, remainder) = bytes.as_chunks::<2>();
        debug_assert!(remainder.is_empty());
        for (index, pair) in pairs.iter().enumerate() {
            let high = hex_digit(pair[0])?;
            let low = hex_digit(pair[1])?;
            key[index] = (high << 4) | low;
        }
        Ok(Self(Key::<Aes256Gcm>::from(key)))
    }

    /// Obtiene la clave desde `ENCRYPTION_KEY`.
    pub fn from_env() -> Result<Self, CryptoError> {
        let value = std::env::var("ENCRYPTION_KEY").map_err(CryptoError::MissingEnvironment)?;
        Self::from_hex(&value)
    }
}

/// Cifra datos y antepone un nonce aleatorio al resultado.
pub fn encrypt(data: &[u8], key: &EncryptionKey) -> Result<Vec<u8>, CryptoError> {
    let cipher = Aes256Gcm::new(&key.0);
    let nonce = Nonce::<Aes256Gcm>::generate();
    let ciphertext = cipher
        .encrypt(&nonce, data)
        .map_err(|_| CryptoError::Encryption)?;

    let mut encrypted = Vec::with_capacity(NONCE_LENGTH + ciphertext.len());
    encrypted.extend_from_slice(&nonce);
    encrypted.extend_from_slice(&ciphertext);
    Ok(encrypted)
}

/// Descifra datos cuyo nonce ocupa los primeros 12 bytes.
pub fn decrypt(data: &[u8], key: &EncryptionKey) -> Result<Vec<u8>, CryptoError> {
    if data.len() < NONCE_LENGTH {
        return Err(CryptoError::Truncated);
    }
    let cipher = Aes256Gcm::new(&key.0);
    cipher
        .decrypt(
            &Nonce::<Aes256Gcm>::try_from(&data[..NONCE_LENGTH]).expect("nonce length is valid"),
            &data[NONCE_LENGTH..],
        )
        .map_err(|_| CryptoError::Decryption)
}

fn hex_digit(value: u8) -> Result<u8, CryptoError> {
    match value {
        b'0'..=b'9' => Ok(value - b'0'),
        b'a'..=b'f' => Ok(value - b'a' + 10),
        b'A'..=b'F' => Ok(value - b'A' + 10),
        _ => Err(CryptoError::InvalidHex),
    }
}

#[cfg(test)]
mod tests {
    use super::{EncryptionKey, decrypt, encrypt};

    fn key() -> EncryptionKey {
        EncryptionKey::from_hex("000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f")
            .expect("key should be valid")
    }

    #[test]
    fn generated_key_is_valid_aes_256_hex() {
        let generated = EncryptionKey::generate_hex().expect("key generation should succeed");
        assert_eq!(generated.len(), 64);
        assert!(generated.bytes().all(|byte| byte.is_ascii_hexdigit()));
        EncryptionKey::from_hex(&generated).expect("generated key should be valid");
    }

    #[test]
    fn encrypted_data_round_trips() {
        let encrypted = encrypt(b"sensitive", &key()).expect("encryption should succeed");
        assert_ne!(encrypted, b"sensitive");
        assert_eq!(
            decrypt(&encrypted, &key()).expect("decryption should succeed"),
            b"sensitive"
        );
    }

    #[test]
    fn tampered_data_is_rejected() {
        let mut encrypted = encrypt(b"sensitive", &key()).expect("encryption should succeed");
        *encrypted
            .last_mut()
            .expect("ciphertext should not be empty") ^= 1;
        assert!(decrypt(&encrypted, &key()).is_err());
    }
}
