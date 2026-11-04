//! Conexión e inicialización de la base de datos SQLite.

use std::str::FromStr;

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
    let options = match std::env::var("DATABASE_URL") {
        Ok(url) => {
            SqliteConnectOptions::from_str(&url).map_err(|_| DbError::InvalidDatabaseUrl { url })?
        }
        Err(_) => SqliteConnectOptions::new()
            .filename(std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("api.db")),
    }
    .create_if_missing(true)
    .foreign_keys(true);

    let pool = SqlitePoolOptions::new()
        .max_connections(5)
        .connect_with(options)
        .await?;

    initialize_schema(&pool).await?;
    seed_demo_users(&pool).await?;

    Ok(pool)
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
    use sqlx::{SqlitePool, sqlite::SqlitePoolOptions};

    use super::{initialize_schema, seed_demo_users};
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
}
