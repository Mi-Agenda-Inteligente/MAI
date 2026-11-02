//! Conexión e inicialización de la base de datos SQLite.

use std::collections::HashSet;
use std::str::FromStr;

use anyhow::{Context, Result};
use sqlx::{
    QueryBuilder, SqlitePool,
    sqlite::{SqliteConnectOptions, SqlitePoolOptions},
};

use crate::auth::password::hash_password;

pub mod admin;
pub mod auth;

/// Usuarios de ejemplo que se crean al arrancar si no existen.
const DEMO_USERS: [(&str, &str); 2] = [("admin", "123456"), ("profesor", "123456")];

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
pub async fn connect() -> Result<SqlitePool> {
    let options = match std::env::var("DATABASE_URL") {
        Ok(url) => SqliteConnectOptions::from_str(&url)
            .with_context(|| format!("DATABASE_URL no es válida: {url}"))?,
        Err(_) => SqliteConnectOptions::new()
            .filename(std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("api.db")),
    }
    .create_if_missing(true)
    .foreign_keys(true);

    let pool = SqlitePoolOptions::new()
        .max_connections(5)
        .connect_with(options)
        .await
        .context("no se pudo conectar con SQLite")?;

    initialize_schema(&pool).await?;
    seed_demo_users(&pool).await?;

    Ok(pool)
}

/// Ejecuta `SQL/creacionTablas.sql` la primera vez.
async fn initialize_schema(pool: &SqlitePool) -> Result<()> {
    let user_table_exists: Option<(String,)> =
        sqlx::query_as("SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'Usuario'")
            .fetch_optional(pool)
            .await
            .context("no se pudo comprobar si existe la tabla Usuario")?;

    if user_table_exists.is_none() {
        sqlx::raw_sql(include_str!("../../SQL/creacionTablas.sql"))
            .execute(pool)
            .await
            .context("no se pudo crear el esquema inicial desde SQL/creacionTablas.sql")?;
    }

    Ok(())
}

/// Inserta los usuarios de ejemplo que todavía no existan.
async fn seed_demo_users(pool: &SqlitePool) -> Result<()> {
    let existing: HashSet<String> = sqlx::query_scalar::<_, String>("SELECT Usuario FROM Usuario")
        .fetch_all(pool)
        .await
        .context("no se pudieron leer los usuarios existentes")?
        .into_iter()
        .collect();

    // Solo se hashea lo que falta: argon2 es deliberadamente costoso.
    let missing: Vec<(&str, String)> = DEMO_USERS
        .into_iter()
        .filter(|(username, _)| !existing.contains(*username))
        .map(|(username, password)| {
            hash_password(password)
                .map(|password_hash| (username, password_hash))
                .with_context(|| format!("no se pudo hashear la contraseña de {username}"))
        })
        .collect::<Result<_>>()?;

    if missing.is_empty() {
        return Ok(());
    }

    let mut query = QueryBuilder::new("INSERT INTO Usuario (Usuario, Contrasena) ");
    query.push_values(missing, |mut row, (username, password_hash)| {
        row.push_bind(username).push_bind(password_hash);
    });

    query
        .build()
        .execute(pool)
        .await
        .context("no se pudieron crear los usuarios de prueba")?;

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
    }
}
