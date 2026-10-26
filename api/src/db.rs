//! Conexión e inicialización de la base de datos SQLite.

use std::collections::HashSet;
use std::str::FromStr;

use anyhow::{Context, Result};
use sqlx::{
    QueryBuilder, SqlitePool,
    sqlite::{SqliteConnectOptions, SqlitePoolOptions},
};

use crate::auth::password::hash_password;

/// Usuarios de ejemplo que se crean al arrancar si no existen.
const DEMO_USERS: [(&str, &str); 2] = [("admin", "123456"), ("profesor", "123456")];

/// Conecta con SQLite, crea el esquema si hace falta y añade usuarios de prueba.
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

    init_schema(&pool).await?;
    seed_demo_users(&pool).await?;

    Ok(pool)
}

/// Ejecuta `SQL/creacionTablas.sql` la primera vez.
async fn init_schema(pool: &SqlitePool) -> Result<()> {
    let tutor_exists: Option<(String,)> =
        sqlx::query_as("SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'Tutor'")
            .fetch_optional(pool)
            .await
            .context("no se pudo comprobar si existe la tabla Tutor")?;

    if tutor_exists.is_none() {
        sqlx::raw_sql(include_str!("../../SQL/creacionTablas.sql"))
            .execute(pool)
            .await
            .context("no se pudo crear el esquema inicial desde SQL/creacionTablas.sql")?;
    }

    Ok(())
}

/// Inserta los usuarios de ejemplo que todavía no existan.
async fn seed_demo_users(pool: &SqlitePool) -> Result<()> {
    let existing: HashSet<String> = sqlx::query_scalar::<_, String>("SELECT Usuario FROM Tutor")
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

    let mut query = QueryBuilder::new("INSERT INTO Tutor (Usuario, Contrasena) ");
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
