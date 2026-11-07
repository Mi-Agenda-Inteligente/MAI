use std::{
    ffi::OsString,
    fs,
    path::PathBuf,
    time::{SystemTime, UNIX_EPOCH},
};

use api::db;
use sqlx::{
    SqlitePool,
    sqlite::{SqliteConnectOptions, SqlitePoolOptions},
};
use tokio::sync::Mutex;

static ENV_LOCK: Mutex<()> = Mutex::const_new(());

struct DatabaseUrlGuard(Option<OsString>);

impl DatabaseUrlGuard {
    fn set(url: &str) -> Self {
        let previous = std::env::var_os("DATABASE_URL");
        unsafe {
            std::env::set_var("DATABASE_URL", url);
        }
        Self(previous)
    }

    fn update(&self, url: &str) {
        unsafe {
            std::env::set_var("DATABASE_URL", url);
        }
    }

    fn clear(&self) {
        unsafe {
            std::env::remove_var("DATABASE_URL");
        }
    }
}

impl Drop for DatabaseUrlGuard {
    fn drop(&mut self) {
        unsafe {
            match self.0.take() {
                Some(url) => std::env::set_var("DATABASE_URL", url),
                None => std::env::remove_var("DATABASE_URL"),
            }
        }
    }
}

fn temporary_database_path() -> PathBuf {
    let timestamp = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .expect("system clock should be after Unix epoch")
        .as_nanos();
    std::env::temp_dir().join(format!(
        "mai-db-setup-{}-{timestamp}.sqlite",
        std::process::id()
    ))
}

#[tokio::test]
async fn connect_backup_and_regenerate_use_the_configured_file_idempotently() {
    let _lock = ENV_LOCK.lock().await;
    let path = temporary_database_path();
    let database_url = format!("sqlite://{}", path.display());
    let url_guard = DatabaseUrlGuard::set(&database_url);

    assert_eq!(
        db::database_path()
            .expect("configured database path should parse")
            .file_name(),
        path.file_name()
    );

    let existing_pool: SqlitePool = SqlitePoolOptions::new()
        .max_connections(1)
        .connect_with(
            SqliteConnectOptions::new()
                .filename(&path)
                .create_if_missing(true)
                .foreign_keys(true),
        )
        .await
        .expect("database file should be created");
    sqlx::raw_sql(include_str!("../../SQL/creacionTablas.sql"))
        .execute(&existing_pool)
        .await
        .expect("schema should be created");
    sqlx::query("INSERT INTO Usuario (uuid, Usuario, Contrasena) VALUES (?, ?, ?)")
        .bind("preserved-admin-id")
        .bind("admin")
        .bind("preserved-admin-hash")
        .execute(&existing_pool)
        .await
        .expect("existing admin should be inserted");
    sqlx::query("INSERT INTO Usuario (uuid, Usuario, Contrasena) VALUES (NULL, 'profesor', 'preserved-professor-hash')")
        .execute(&existing_pool)
        .await
        .expect("legacy professor without an id should be inserted");
    existing_pool.close().await;

    let pool = db::connect()
        .await
        .expect("connection should create schema and demo users");
    let first_count: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM Usuario")
        .fetch_one(&pool)
        .await
        .expect("users should be queryable");
    assert_eq!(first_count, 2);
    let admin: (String, String) =
        sqlx::query_as("SELECT uuid, Contrasena FROM Usuario WHERE Usuario = 'admin'")
            .fetch_one(&pool)
            .await
            .expect("existing admin should remain queryable");
    assert_eq!(
        admin,
        (
            "preserved-admin-id".to_owned(),
            "preserved-admin-hash".to_owned()
        )
    );
    let professor_id: String =
        sqlx::query_scalar("SELECT uuid FROM Usuario WHERE Usuario = 'profesor'")
            .fetch_one(&pool)
            .await
            .expect("legacy professor id should be assigned");
    assert!(!professor_id.is_empty());
    sqlx::query("CREATE TABLE obsolete (value TEXT)")
        .execute(&pool)
        .await
        .expect("test table should be created");
    sqlx::query("INSERT INTO obsolete VALUES ('preserved')")
        .execute(&pool)
        .await
        .expect("test row should be inserted");
    pool.close().await;

    let repeated = db::connect()
        .await
        .expect("reconnecting should not duplicate demo users");
    let count: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM Usuario")
        .fetch_one(&repeated)
        .await
        .expect("user count should be queryable");
    assert_eq!(count, 2);
    repeated.close().await;

    let backup = db::backup_database()
        .await
        .expect("backup should succeed")
        .expect("existing file should be backed up");
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        assert_eq!(
            fs::metadata(&backup)
                .expect("backup metadata should exist")
                .permissions()
                .mode()
                & 0o777,
            0o600
        );
    }
    let backup_pool = sqlx::SqlitePool::connect(&format!("sqlite://{}", backup.display()))
        .await
        .expect("backup should be readable");
    let backed_up: String = sqlx::query_scalar("SELECT value FROM obsolete")
        .fetch_one(&backup_pool)
        .await
        .expect("backup should preserve existing rows");
    assert_eq!(backed_up, "preserved");
    backup_pool.close().await;

    db::regenerate_database()
        .await
        .expect("configured database should be regenerated");
    let regenerated = db::connect()
        .await
        .expect("regenerated database should reconnect");
    let count: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM Usuario")
        .fetch_one(&regenerated)
        .await
        .expect("regenerated users should be queryable");
    assert_eq!(count, 2);
    let obsolete_exists: i64 = sqlx::query_scalar(
        "SELECT EXISTS(SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'obsolete')",
    )
    .fetch_one(&regenerated)
    .await
    .expect("schema should be queryable");
    assert_eq!(obsolete_exists, 0);
    regenerated.close().await;

    let regenerated_backup = db::backup_database()
        .await
        .expect("backup query should succeed")
        .expect("regenerated database should remain a file");

    fs::remove_file(path).expect("temporary database should be removed");
    fs::remove_file(backup).expect("temporary backup should be removed");
    fs::remove_file(regenerated_backup).expect("second backup should be removed");
    drop(url_guard);
}

#[tokio::test]
async fn backup_skips_memory_and_missing_database_files() {
    let _lock = ENV_LOCK.lock().await;
    let guard = DatabaseUrlGuard::set("sqlite::memory:");
    assert!(
        db::backup_database()
            .await
            .expect("memory database should be skipped")
            .is_none()
    );

    let missing_path = temporary_database_path();
    guard.update(&format!("sqlite://{}", missing_path.display()));
    assert!(
        db::backup_database()
            .await
            .expect("missing database should be skipped")
            .is_none()
    );
    assert!(!missing_path.exists());

    guard.clear();
    assert_eq!(
        db::database_path()
            .expect("default database path should be available")
            .file_name()
            .and_then(|name| name.to_str()),
        Some("api.db")
    );
}
