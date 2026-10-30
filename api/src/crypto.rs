//! Cifrado de datos sensibles almacenados en la base de datos.

use aes_gcm::{
    Aes256Gcm,
    aead::{Aead, Generate, KeyInit, Nonce},
};
use anyhow::{Context, Result, bail};

const KEY_LENGTH: usize = 32;
const NONCE_LENGTH: usize = 12;

/// Clave AES-256 cargada desde configuración segura.
#[derive(Clone)]
pub struct EncryptionKey([u8; KEY_LENGTH]);

impl EncryptionKey {
    /// Construye una clave a partir de 64 caracteres hexadecimales.
    pub fn from_hex(value: &str) -> Result<Self> {
        let bytes = value.as_bytes();
        if bytes.len() != KEY_LENGTH * 2 {
            bail!("ENCRYPTION_KEY debe contener 64 caracteres hexadecimales");
        }

        let mut key = [0; KEY_LENGTH];
        let (pairs, remainder) = bytes.as_chunks::<2>();
        debug_assert!(remainder.is_empty());
        for (index, pair) in pairs.iter().enumerate() {
            let high = hex_digit(pair[0])?;
            let low = hex_digit(pair[1])?;
            key[index] = (high << 4) | low;
        }
        Ok(Self(key))
    }

    /// Obtiene la clave desde `ENCRYPTION_KEY`.
    pub fn from_env() -> Result<Self> {
        let value = std::env::var("ENCRYPTION_KEY")
            .context("falta la variable de entorno ENCRYPTION_KEY")?;
        Self::from_hex(&value)
    }
}

/// Cifra datos y antepone un nonce aleatorio al resultado.
pub fn encrypt(data: &[u8], key: &EncryptionKey) -> Result<Vec<u8>> {
    let cipher = Aes256Gcm::new_from_slice(&key.0).expect("AES-256 key length is valid");
    let nonce = Nonce::<Aes256Gcm>::generate();
    let ciphertext = cipher
        .encrypt(&nonce, data)
        .map_err(|_| anyhow::anyhow!("no se pudieron cifrar los datos"))?;

    let mut encrypted = Vec::with_capacity(NONCE_LENGTH + ciphertext.len());
    encrypted.extend_from_slice(&nonce);
    encrypted.extend_from_slice(&ciphertext);
    Ok(encrypted)
}

/// Descifra datos cuyo nonce ocupa los primeros 12 bytes.
pub fn decrypt(encrypted: &[u8], key: &EncryptionKey) -> Result<Vec<u8>> {
    if encrypted.len() < NONCE_LENGTH {
        bail!("datos cifrados truncados");
    }
    let cipher = Aes256Gcm::new_from_slice(&key.0).expect("AES-256 key length is valid");
    cipher
        .decrypt(
            &Nonce::<Aes256Gcm>::try_from(&encrypted[..NONCE_LENGTH])
                .expect("nonce length is valid"),
            &encrypted[NONCE_LENGTH..],
        )
        .map_err(|_| anyhow::anyhow!("no se pudieron descifrar los datos"))
}

fn hex_digit(value: u8) -> Result<u8> {
    match value {
        b'0'..=b'9' => Ok(value - b'0'),
        b'a'..=b'f' => Ok(value - b'a' + 10),
        b'A'..=b'F' => Ok(value - b'A' + 10),
        _ => bail!("ENCRYPTION_KEY contiene caracteres no hexadecimales"),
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
