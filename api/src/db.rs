//! Conexión e inicialización de la base de datos SQLite.

use std::{
    fs::{self, OpenOptions},
    path::{Path, PathBuf},
    str::FromStr,
    time::{SystemTime, SystemTimeError, UNIX_EPOCH},
};

use sqlx::{
    SqlitePool,
    sqlite::{SqliteConnectOptions, SqlitePoolOptions},
};
use thiserror::Error;
use uuid::Uuid;

use crate::auth::password::hash_password;

pub mod activity;
pub mod alum;
pub mod auth;
pub mod users;

/// Usuarios de ejemplo que se crean al arrancar si no existen.
const DEMO_USERS: [(&str, &str, &str); 2] = [
    ("admin", "123456", "Administrador"),
    ("profesor", "123456", "Profesor"),
];

#[derive(Debug, Error)]
pub enum DbError {
    #[error("DATABASE_URL no es válida: {url}")]
    InvalidDatabaseUrl { url: String },
    #[error("error de base de datos")]
    Database(#[from] sqlx::Error),
    #[error("error de archivos de la base de datos")]
    Filesystem(#[from] std::io::Error),
    #[error("SQLite no pudo completar el checkpoint necesario para respaldar la base")]
    BackupCheckpointBusy,
    #[error("no se pudo obtener la hora para nombrar la copia de seguridad")]
    Clock(#[from] SystemTimeError),
    #[error("no se pudo hashear una contraseña")]
    Password(#[from] argon2::password_hash::Error),
}

/// Conecta con SQLite, crea el esquema si hace falta y añade usuarios de prueba.
///
/// # Errores
///
/// Devuelve un error si `DATABASE_URL` es inválida, no se puede abrir SQLite,
/// crear el esquema o insertar los usuarios demo.
///
/// # Ejemplos
///
/// El proceso de arranque obtiene el pool una sola vez y lo comparte con el
/// router para atender las peticiones:
///
/// ```no_run
/// # async fn run() -> anyhow::Result<()> {
/// let pool = api::db::connect().await?;
/// let app = api::build_app(pool).await?;
/// let _ = app;
///  Ok(())
/// # }
/// ```
pub async fn connect() -> Result<SqlitePool, DbError> {
    let pool = SqlitePoolOptions::new()
        .max_connections(5)
        .connect_with(sqlite_options(true)?)
        .await?;

    initialize_schema(&pool).await?;
    seed_demo_users(&pool).await?;

    Ok(pool)
}

/// Devuelve la ruta de la base SQLite configurada.
pub fn database_path() -> Result<PathBuf, DbError> {
    Ok(sqlite_options(false)?.get_filename().to_path_buf())
}

/// Crea una copia consistente de la base de datos si existe en disco.
pub async fn backup_database() -> Result<Option<PathBuf>, DbError> {
    let options = sqlite_options(false)?;
    let path = options.get_filename().to_path_buf();
    backup_database_at(&path, options).await
}

async fn backup_database_at(
    path: &Path,
    options: SqliteConnectOptions,
) -> Result<Option<PathBuf>, DbError> {
    if is_memory_database(path) || !path.is_file() {
        return Ok(None);
    }

    let pool = SqlitePoolOptions::new()
        .max_connections(1)
        .connect_with(options)
        .await?;
    let (busy, _, _): (i64, i64, i64) = sqlx::query_as("PRAGMA wal_checkpoint(FULL)")
        .fetch_one(&pool)
        .await?;
    pool.close().await;
    if busy != 0 {
        return Err(DbError::BackupCheckpointBusy);
    }

    let timestamp = SystemTime::now().duration_since(UNIX_EPOCH)?.as_nanos();
    let mut backup_name = path.file_name().unwrap_or_default().to_os_string();
    backup_name.push(format!(".backup-{timestamp}"));
    let backup_path = path.with_file_name(backup_name);
    let mut source = fs::File::open(path)?;
    let mut backup_options = OpenOptions::new();
    backup_options.write(true).create_new(true);
    #[cfg(unix)]
    {
        use std::os::unix::fs::OpenOptionsExt;
        backup_options.mode(0o600);
    }
    let mut destination = backup_options.open(&backup_path)?;
    if let Err(error) = std::io::copy(&mut source, &mut destination) {
        let _ = fs::remove_file(&backup_path);
        return Err(DbError::Filesystem(error));
    }
    if let Err(error) = destination.sync_all() {
        drop(destination);
        let _ = fs::remove_file(&backup_path);
        return Err(DbError::Filesystem(error));
    }
    Ok(Some(backup_path))
}

/// Borra la base SQLite configurada y la vuelve a crear con el esquema actual.
pub async fn regenerate_database() -> Result<(), DbError> {
    let options = sqlite_options(true)?;
    let path = options.get_filename().to_path_buf();
    regenerate_database_at(&path, options).await
}

async fn regenerate_database_at(path: &Path, options: SqliteConnectOptions) -> Result<(), DbError> {
    if !is_memory_database(path) {
        for suffix in ["-wal", "-shm"] {
            let mut sidecar = path.as_os_str().to_os_string();
            sidecar.push(suffix);
            let sidecar = PathBuf::from(sidecar);
            if sidecar.exists() {
                fs::remove_file(sidecar)?;
            }
        }
        if path.exists() {
            fs::remove_file(path)?;
        }
    }

    let pool = SqlitePoolOptions::new()
        .max_connections(5)
        .connect_with(options.create_if_missing(true).foreign_keys(true))
        .await?;
    initialize_schema(&pool).await?;
    seed_demo_users(&pool).await?;
    pool.close().await;
    Ok(())
}

fn sqlite_options(create_if_missing: bool) -> Result<SqliteConnectOptions, DbError> {
    let options = match std::env::var("DATABASE_URL") {
        Ok(url) => {
            SqliteConnectOptions::from_str(&url).map_err(|_| DbError::InvalidDatabaseUrl { url })?
        }
        Err(_) => SqliteConnectOptions::new()
            .filename(Path::new(env!("CARGO_MANIFEST_DIR")).join("api.db")),
    };
    Ok(options
        .create_if_missing(create_if_missing)
        .foreign_keys(true))
}

fn is_memory_database(path: &Path) -> bool {
    let path = path.to_string_lossy();
    path == ":memory:" || path.contains("mode=memory") || path.starts_with("file::memory:")
}

/// Ejecuta `SQL/creacionTablas.sql` la primera vez.
async fn initialize_schema(pool: &SqlitePool) -> Result<(), DbError> {
    let user_table_exists: Option<(String,)> =
        sqlx::query_as("SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'Usuario'")
            .fetch_optional(pool)
            .await?;

    if user_table_exists.is_none() {
        sqlx::raw_sql(include_str!("../../SQL/creacionTablas.sql"))
            .execute(pool)
            .await?;
    }

    Ok(())
}

/// Inserta los usuarios de ejemplo que todavía no existan.
async fn seed_demo_users(pool: &SqlitePool) -> Result<(), DbError> {
    let mut transaction = pool.begin().await?;

    for (username, password, role) in DEMO_USERS {
        let existing =
            sqlx::query_as::<_, (Option<String>,)>("SELECT uuid FROM Usuario WHERE Usuario = ?")
                .bind(username)
                .fetch_optional(&mut *transaction)
                .await?;

        let user_id = match existing {
            Some((Some(id),)) => id,
            Some((None,)) => {
                let id = Uuid::new_v4().to_string();
                sqlx::query("UPDATE Usuario SET uuid = ? WHERE Usuario = ?")
                    .bind(&id)
                    .bind(username)
                    .execute(&mut *transaction)
                    .await?;
                id
            }
            None => {
                let id = Uuid::new_v4().to_string();
                let password_hash = hash_password(password)?;
                sqlx::query("INSERT INTO Usuario (uuid, Usuario, Contrasena) VALUES (?, ?, ?)")
                    .bind(&id)
                    .bind(username)
                    .bind(password_hash)
                    .execute(&mut *transaction)
                    .await?;
                id
            }
        };

        sqlx::query("INSERT OR IGNORE INTO Tutor (idTutor, Usuario) VALUES (?, ?)")
            .bind(&user_id)
            .bind(username)
            .execute(&mut *transaction)
            .await?;

        let role_sql = match role {
            "Administrador" => "INSERT OR IGNORE INTO Administrador (idTutor) VALUES (?)",
            "Profesor" => "INSERT OR IGNORE INTO Profesor (idTutor) VALUES (?)",
            _ => unreachable!("demo role must have a supported role table"),
        };
        sqlx::query(role_sql)
            .bind(&user_id)
            .execute(&mut *transaction)
            .await?;
    }

    transaction.commit().await?;

    Ok(())
}

#[cfg(test)]
/// Tests unitarios de inicialización y siembra de la base de datos.
mod tests {
    use std::{
        fs,
        path::PathBuf,
        time::{SystemTime, UNIX_EPOCH},
    };

    use sqlx::{SqlitePool, sqlite::SqliteConnectOptions, sqlite::SqlitePoolOptions};

    use super::{backup_database_at, initialize_schema, regenerate_database_at, seed_demo_users};
    use crate::{auth::password::verify_password, db::auth::find_by_username};

    async fn database() -> SqlitePool {
        SqlitePoolOptions::new()
            .max_connections(1)
            .connect("sqlite::memory:")
            .await
            .expect("database should be available")
    }

    #[tokio::test]
    /// Comprueba que se crean las tablas del esquema actual.
    async fn initialize_schema_creates_the_current_schema() {
        let pool = database().await;

        initialize_schema(&pool)
            .await
            .expect("schema initialization should succeed");

        let tables: Vec<String> =
            sqlx::query_scalar("SELECT name FROM sqlite_master WHERE type = 'table'")
                .fetch_all(&pool)
                .await
                .expect("table query should succeed");

        for table in ["Usuario", "Administrador", "Actividad"] {
            assert!(tables.iter().any(|name| name == table), "missing {table}");
        }
    }

    #[tokio::test]
    /// Comprueba que la siembra inserta usuarios y es idempotente.
    async fn seed_demo_users_inserts_and_does_not_duplicate_demo_users() {
        let pool = database().await;
        initialize_schema(&pool)
            .await
            .expect("schema initialization should succeed");

        seed_demo_users(&pool)
            .await
            .expect("seeding should succeed");
        seed_demo_users(&pool)
            .await
            .expect("re-seeding should succeed");

        let count: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM Usuario")
            .fetch_one(&pool)
            .await
            .expect("count query should succeed");
        assert_eq!(count, 2);

        let admin = find_by_username(&pool, "admin")
            .await
            .expect("user query should succeed")
            .expect("demo user should exist");
        assert!(verify_password("123456", &admin.password_hash));

        let admin_role: i64 =
            sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Administrador WHERE idTutor = ?)")
                .bind(&admin.id)
                .fetch_one(&pool)
                .await
                .expect("administrator role should be queryable");
        assert_eq!(admin_role, 1);

        let professor = find_by_username(&pool, "profesor")
            .await
            .expect("user query should succeed")
            .expect("demo professor should exist");
        let professor_role: i64 =
            sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Profesor WHERE idTutor = ?)")
                .bind(&professor.id)
                .fetch_one(&pool)
                .await
                .expect("professor role should be queryable");
        assert_eq!(professor_role, 1);
    }

    #[tokio::test]
    async fn database_backup_is_private_and_regeneration_creates_a_fresh_schema() {
        let timestamp = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .expect("system clock should be after Unix epoch")
            .as_nanos();
        let path: PathBuf =
            std::env::temp_dir().join(format!("mai-db-test-{}-{timestamp}.db", std::process::id()));
        let create_options = SqliteConnectOptions::new()
            .filename(&path)
            .create_if_missing(true)
            .foreign_keys(true);
        let pool = SqlitePoolOptions::new()
            .max_connections(1)
            .connect_with(create_options)
            .await
            .expect("test database should be created");
        sqlx::query("CREATE TABLE obsolete (value TEXT)")
            .execute(&pool)
            .await
            .expect("old table should be created");
        sqlx::query("INSERT INTO obsolete (value) VALUES ('preserved')")
            .execute(&pool)
            .await
            .expect("old data should be inserted");
        pool.close().await;

        let backup = backup_database_at(
            &path,
            SqliteConnectOptions::new()
                .filename(&path)
                .create_if_missing(false)
                .foreign_keys(true),
        )
        .await
        .expect("backup should succeed")
        .expect("database file should be backed up");

        #[cfg(unix)]
        {
            use std::os::unix::fs::PermissionsExt;
            assert_eq!(
                fs::metadata(&backup)
                    .expect("backup metadata should be available")
                    .permissions()
                    .mode()
                    & 0o777,
                0o600
            );
        }

        regenerate_database_at(
            &path,
            SqliteConnectOptions::new()
                .filename(&path)
                .create_if_missing(true)
                .foreign_keys(true),
        )
        .await
        .expect("database should be regenerated");

        let pool = SqlitePoolOptions::new()
            .max_connections(1)
            .connect_with(
                SqliteConnectOptions::new()
                    .filename(&path)
                    .foreign_keys(true),
            )
            .await
            .expect("regenerated database should be readable");
        let seeded_users: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM Usuario")
            .fetch_one(&pool)
            .await
            .expect("new schema should exist");
        assert_eq!(seeded_users, 2);
        let old_table_exists: i64 = sqlx::query_scalar(
            "SELECT EXISTS(SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'obsolete')",
        )
        .fetch_one(&pool)
        .await
        .expect("table query should succeed");
        assert_eq!(old_table_exists, 0);
        pool.close().await;

        fs::remove_file(path).expect("regenerated database should be removed");
        fs::remove_file(backup).expect("backup should be removed");
    }
}
