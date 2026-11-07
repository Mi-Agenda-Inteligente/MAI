use api::auth::password::{hash_password, verify_password};

#[test]
fn generated_hash_verifies_only_the_exact_password() {
    let hash = hash_password("secret").expect("hashing should succeed");
    assert_ne!(hash, "secret");
    assert!(verify_password("secret", &hash));
    assert!(!verify_password("wrong", &hash));
    assert!(!verify_password(" secret", &hash));
}

#[test]
fn hashes_use_independent_salts_and_support_empty_passwords() {
    let first = hash_password("same").expect("hashing should succeed");
    let second = hash_password("same").expect("hashing should succeed");
    assert_ne!(first, second);
    assert!(verify_password("same", &first));

    let empty = hash_password("").expect("empty password hashing should succeed");
    assert!(verify_password("", &empty));
}

#[test]
fn verifier_rejects_empty_and_malformed_hashes_without_panicking() {
    assert!(!verify_password("secret", ""));
    assert!(!verify_password("secret", "not-a-password-hash"));
    assert!(!verify_password("", "not-a-password-hash"));
}
