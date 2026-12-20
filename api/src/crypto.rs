//! Cifrado de datos sensibles almacenados en la base de datos.

use aes_gcm::{
    Aes256Gcm,
    aead::{Aead, Generate, Key, KeyInit, KeySizeUser, Nonce},
};
use std::env::VarError;

use thiserror::Error;

const NONCE_LENGTH: usize = 12;

/// Errores de configuración, cifrado o descifrado de datos sensibles.
#[derive(Debug, Error)]
pub enum CryptoError {
    /// La clave no tiene exactamente 64 caracteres hexadecimales.
    #[error("ENCRYPTION_KEY debe contener 64 caracteres hexadecimales")]
    InvalidKeyLength,
    /// La clave contiene caracteres que no son dígitos hexadecimales.
    #[error("ENCRYPTION_KEY contiene caracteres no hexadecimales")]
    InvalidHex,
    /// La variable de entorno `ENCRYPTION_KEY` no está definida o no es legible.
    #[error("falta la variable de entorno ENCRYPTION_KEY")]
    MissingEnvironment(#[source] VarError),
    /// El sistema no pudo generar una clave aleatoria.
    #[error("no se pudo generar una clave aleatoria: {0}")]
    KeyGeneration(String),
    /// AES-GCM no pudo cifrar los datos.
    #[error("no se pudieron cifrar los datos")]
    Encryption,
    /// Los datos cifrados no contienen el nonce completo.
    #[error("datos cifrados truncados")]
    Truncated,
    /// Los datos están manipulados, la clave es incorrecta o el formato no es válido.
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
///
/// # Ejemplos
///
/// ```
/// use api::crypto::{EncryptionKey, decrypt, encrypt};
///
/// let key = EncryptionKey::from_hex(&"00".repeat(32))?;
/// let encrypted = encrypt(b"datos sensibles", &key)?;
/// assert_eq!(decrypt(&encrypted, &key)?, b"datos sensibles");
/// # Ok::<(), api::crypto::CryptoError>(())
/// ```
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
    use super::*;

    const LOWER_KEY: &str = "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f";
    const UPPER_KEY: &str = "000102030405060708090A0B0C0D0E0F101112131415161718191A1B1C1D1E1F";

    fn key() -> EncryptionKey {
        EncryptionKey::from_hex(LOWER_KEY).expect("valid key")
    }

    #[test]
    fn from_hex_accepts_uppercase_and_lowercase() {
        let lower = EncryptionKey::from_hex(LOWER_KEY).expect("lowercase key");
        let upper = EncryptionKey::from_hex(UPPER_KEY).expect("uppercase key");

        let data = b"secreto";
        let encrypted = encrypt(data, &lower).expect("encrypt");
        assert_eq!(decrypt(&encrypted, &upper).expect("decrypt"), data);
    }

    #[test]
    fn from_hex_rejects_wrong_length_and_non_hex() {
        assert!(matches!(
            EncryptionKey::from_hex("00"),
            Err(CryptoError::InvalidKeyLength)
        ));

        let invalid = "g".repeat(64);
        assert!(matches!(
            EncryptionKey::from_hex(&invalid),
            Err(CryptoError::InvalidHex)
        ));
    }

    #[test]
    fn generated_key_has_64_hex_chars_and_can_be_parsed() {
        let encoded = EncryptionKey::generate_hex().expect("generate key");

        assert_eq!(encoded.len(), 64);
        assert!(encoded.bytes().all(|byte| byte.is_ascii_hexdigit()));
        assert!(EncryptionKey::from_hex(&encoded).is_ok());
    }

    #[test]
    fn encrypt_and_decrypt_round_trip_empty_and_payload() {
        let encryption_key = key();

        for data in [b"".as_slice(), b"datos sensibles"] {
            let encrypted = encrypt(data, &encryption_key).expect("encrypt");
            assert_ne!(encrypted, data);
            assert_eq!(decrypt(&encrypted, &encryption_key).expect("decrypt"), data);
        }
    }

    #[test]
    fn encrypt_uses_a_fresh_nonce_each_time() {
        let encryption_key = key();

        let first = encrypt(b"mismo texto", &encryption_key).expect("first encrypt");
        let second = encrypt(b"mismo texto", &encryption_key).expect("second encrypt");

        assert_ne!(first, second);
        assert_eq!(
            decrypt(&first, &encryption_key).expect("first decrypt"),
            decrypt(&second, &encryption_key).expect("second decrypt")
        );
    }

    #[test]
    fn decrypt_rejects_short_truncated_tampered_and_wrong_key() {
        let encryption_key = key();
        let encrypted = encrypt(b"datos", &encryption_key).expect("encrypt");

        assert!(matches!(
            decrypt(&encrypted[..NONCE_LENGTH - 1], &encryption_key),
            Err(CryptoError::Truncated)
        ));
        assert!(matches!(
            decrypt(&encrypted[..NONCE_LENGTH], &encryption_key),
            Err(CryptoError::Decryption)
        ));

        let mut tampered = encrypted.clone();
        let last = tampered.len() - 1;
        tampered[last] ^= 0xff;
        assert!(matches!(
            decrypt(&tampered, &encryption_key),
            Err(CryptoError::Decryption)
        ));

        let other_key = EncryptionKey::from_hex(&"ff".repeat(32)).expect("other key");
        assert!(matches!(
            decrypt(&encrypted, &other_key),
            Err(CryptoError::Decryption)
        ));
    }
}
