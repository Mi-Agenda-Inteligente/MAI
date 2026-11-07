use api::crypto::{CryptoError, EncryptionKey, decrypt, encrypt};

const KEY: &str = "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f";

fn key() -> EncryptionKey {
    EncryptionKey::from_hex(KEY).expect("key should be valid")
}

#[test]
fn generated_key_is_a_valid_aes_256_hex_string() {
    let generated = EncryptionKey::generate_hex().expect("generation should succeed");
    assert_eq!(generated.len(), 64);
    assert!(generated.bytes().all(|byte| byte.is_ascii_hexdigit()));
    EncryptionKey::from_hex(&generated).expect("generated key should be valid");
}

#[test]
fn key_parser_accepts_uppercase_and_rejects_bad_lengths_or_characters() {
    EncryptionKey::from_hex(&"AB".repeat(32)).expect("uppercase hex should be accepted");
    for invalid in [String::new(), "0".repeat(63), "0".repeat(65)] {
        assert!(matches!(
            EncryptionKey::from_hex(&invalid),
            Err(CryptoError::InvalidKeyLength)
        ));
    }
    assert!(matches!(
        EncryptionKey::from_hex(&format!("{}z", "0".repeat(63))),
        Err(CryptoError::InvalidHex)
    ));
}

#[test]
fn encryption_round_trips_empty_and_nonempty_plaintext_with_fresh_nonces() {
    for plaintext in [b"".as_slice(), b"sensitive".as_slice()] {
        let first = encrypt(plaintext, &key()).expect("encryption should succeed");
        let second = encrypt(plaintext, &key()).expect("encryption should succeed");
        assert_ne!(first, second);
        assert_eq!(
            decrypt(&first, &key()).expect("decryption should succeed"),
            plaintext
        );
    }
}

#[test]
fn decryption_rejects_truncated_data_tampering_and_wrong_keys() {
    assert!(matches!(
        decrypt(&[0; 11], &key()),
        Err(CryptoError::Truncated)
    ));

    let mut encrypted = encrypt(b"sensitive", &key()).expect("encryption should succeed");
    *encrypted.last_mut().expect("ciphertext should exist") ^= 1;
    assert!(matches!(
        decrypt(&encrypted, &key()),
        Err(CryptoError::Decryption)
    ));

    let wrong_key = EncryptionKey::from_hex(&"ff".repeat(32)).expect("key should be valid");
    let encrypted = encrypt(b"sensitive", &key()).expect("encryption should succeed");
    assert!(matches!(
        decrypt(&encrypted, &wrong_key),
        Err(CryptoError::Decryption)
    ));
}
