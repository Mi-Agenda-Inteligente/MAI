use std::{
    fs,
    path::PathBuf,
    time::{SystemTime, UNIX_EPOCH},
};

use api::startup::write_encryption_key_file;

fn temporary_directory() -> PathBuf {
    let timestamp = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .expect("system clock should be after Unix epoch")
        .as_nanos();
    let directory =
        std::env::temp_dir().join(format!("mai-startup-{}-{timestamp}", std::process::id()));
    fs::create_dir(&directory).expect("temporary directory should be created");
    directory
}

#[test]
fn writing_a_key_preserves_other_settings_replaces_duplicates_and_sets_private_permissions() {
    let directory = temporary_directory();
    let path = directory.join("service.env");
    fs::write(
        &path,
        "DATABASE_URL=sqlite://test.db\nexport ENCRYPTION_KEY=old\nENCRYPTION_KEY=duplicate",
    )
    .expect("initial configuration should be written");

    write_encryption_key_file(&path, "0123456789abcdef").expect("key should be written");

    let contents = fs::read_to_string(&path).expect("configuration should be readable");
    assert!(contents.contains("DATABASE_URL=sqlite://test.db"));
    assert_eq!(
        contents
            .lines()
            .filter(|line| line.starts_with("ENCRYPTION_KEY="))
            .count(),
        1
    );
    assert!(contents.contains("ENCRYPTION_KEY=0123456789abcdef"));
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        assert_eq!(
            fs::metadata(&path)
                .expect("configuration metadata should be available")
                .permissions()
                .mode()
                & 0o777,
            0o600
        );
    }

    fs::remove_dir_all(directory).expect("temporary directory should be removed");
}

#[test]
fn writing_a_key_creates_a_missing_file_and_reports_unwritable_paths() {
    let directory = temporary_directory();
    let new_file = directory.join("new.env");
    write_encryption_key_file(&new_file, "key").expect("missing file should be created");
    assert_eq!(
        fs::read_to_string(&new_file).expect("new file should be readable"),
        "ENCRYPTION_KEY=key\n"
    );

    let invalid_path = directory.join("missing-parent").join("service.env");
    assert!(write_encryption_key_file(&invalid_path, "key").is_err());
    assert!(!invalid_path.exists());
    fs::remove_dir_all(directory).expect("temporary directory should be removed");
}
