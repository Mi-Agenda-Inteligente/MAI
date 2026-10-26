//! Sesiones opacas guardadas en SQLite.
//!
//! El cliente recibe un token aleatorio y lo envía en
//! `Authorization: Bearer <token>`. En la base de datos solo se guarda el
//! **hash SHA-256** del token: si se filtra la tabla, los tokens no sirven.

use std::time::{Duration, SystemTime, UNIX_EPOCH};

use anyhow::{Context, Result};
use base64::{Engine, engine::general_purpose::URL_SAFE_NO_PAD};
use rand::random;
use sha2::{Digest, Sha256};
use sqlx::SqlitePool;

use super::model::CurrentUser;

/// Tiempo de inactividad tras el cual la sesión caduca.
const SESSION_TTL_SECS: i64 = 60 * 60;

/// Sesión recién creada.
pub struct NewSession {
    /// Token en claro. Solo se devuelve al cliente al hacer login.
    pub token: String,
    pub expires_in: u64,
}

/// Almacén de sesiones sobre la tabla `Sesion`.
///
/// Se clona en cada petición; el pool de sqlx es barato de clonar.
#[derive(Clone)]
pub struct SesionStore {
    pool: SqlitePool,
}

impl SesionStore {
    pub fn new(pool: SqlitePool) -> Self {
        Self { pool }
    }

    /// Crea la tabla `Sesion` si no existe.
    pub async fn migrate(&self) -> Result<()> {
        sqlx::raw_sql(
            r#"
            CREATE TABLE IF NOT EXISTS Sesion (
                idSesion INTEGER PRIMARY KEY AUTOINCREMENT,
                idTutor INTEGER NOT NULL,
                TokenHash TEXT NOT NULL UNIQUE,
                ExpiraEn INTEGER NOT NULL,
                FOREIGN KEY (idTutor) REFERENCES Tutor(idTutor) ON DELETE CASCADE
            );
            "#,
        )
        .execute(&self.pool)
        .await
        .context("no se pudo crear la tabla Sesion")?;

        Ok(())
    }

    /// Crea una sesión para el usuario y devuelve el token en claro.
    pub async fn create(&self, user_id: i64) -> Result<NewSession> {
        let token = new_token();

        sqlx::query("INSERT INTO Sesion (idTutor, TokenHash, ExpiraEn) VALUES (?, ?, ?)")
            .bind(user_id)
            .bind(hash_token(&token))
            .bind(now() + SESSION_TTL_SECS)
            .execute(&self.pool)
            .await
            .context("no se pudo crear la sesión")?;

        Ok(NewSession {
            token,
            expires_in: SESSION_TTL_SECS as u64,
        })
    }

    /// Devuelve el usuario de una sesión válida y renueva su caducidad.
    ///
    /// Devuelve `None` si el token no existe o ha caducado.
    pub async fn user_for_token(&self, token: &str) -> Result<Option<CurrentUser>> {
        let row = sqlx::query_as::<_, (i64, i64, String)>(
            r#"
            SELECT s.idSesion, t.idTutor, t.Usuario
            FROM Sesion s
            JOIN Tutor t ON t.idTutor = s.idTutor
            WHERE s.TokenHash = ? AND s.ExpiraEn > ?
            "#,
        )
        .bind(hash_token(token))
        .bind(now())
        .fetch_optional(&self.pool)
        .await
        .context("no se pudo buscar la sesión")?;

        let Some((session_id, id, username)) = row else {
            return Ok(None);
        };

        // Caducidad deslizante: cada uso renueva la sesión.
        sqlx::query("UPDATE Sesion SET ExpiraEn = ? WHERE idSesion = ?")
            .bind(now() + SESSION_TTL_SECS)
            .bind(session_id)
            .execute(&self.pool)
            .await
            .context("no se pudo renovar la sesión")?;

        Ok(Some(CurrentUser { id, username }))
    }

    /// Elimina la sesión asociada al token.
    pub async fn delete(&self, token: &str) -> Result<()> {
        sqlx::query("DELETE FROM Sesion WHERE TokenHash = ?")
            .bind(hash_token(token))
            .execute(&self.pool)
            .await
            .context("no se pudo borrar la sesión")?;

        Ok(())
    }

    /// Borra las sesiones caducadas.
    pub async fn delete_expired(&self) -> Result<u64> {
        let result = sqlx::query("DELETE FROM Sesion WHERE ExpiraEn <= ?")
            .bind(now())
            .execute(&self.pool)
            .await
            .context("no se pudieron borrar las sesiones caducadas")?;

        Ok(result.rows_affected())
    }

    /// Lanza la limpieza periódica de sesiones caducadas en segundo plano.
    pub fn spawn_cleanup(self, period: Duration) {
        tokio::spawn(async move {
            let mut interval = tokio::time::interval(period);
            interval.tick().await; // el primer tick es inmediato

            loop {
                interval.tick().await;
                if let Err(err) = self.delete_expired().await {
                    eprintln!("error limpiando sesiones: {err:#}");
                }
            }
        });
    }
}

/// Token aleatorio de 256 bits en base64url (43 caracteres).
fn new_token() -> String {
    let bytes: [u8; 32] = random();
    URL_SAFE_NO_PAD.encode(bytes)
}

/// SHA-256 del token, también en base64url.
fn hash_token(token: &str) -> String {
    URL_SAFE_NO_PAD.encode(Sha256::digest(token.as_bytes()))
}

/// Segundos desde epoch.
fn now() -> i64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .expect("el reloj del sistema está antes de 1970")
        .as_secs() as i64
}
