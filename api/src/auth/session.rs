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

/// Vida máxima de una sesión, aunque se use constantemente.
///
/// Sin este tope, un token robado que se use cada hora no caduca nunca.
const SESSION_MAX_LIFETIME_SECS: i64 = 7 * 24 * 60 * 60;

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
                CreadoEn INTEGER NOT NULL,
                ExpiraEn INTEGER NOT NULL,
                FOREIGN KEY (idTutor) REFERENCES Tutor(idTutor) ON DELETE CASCADE
            );
            "#,
        )
        .execute(&self.pool)
        .await
        .context("no se pudo crear la tabla Sesion")?;

        self.add_created_column().await?;

        Ok(())
    }

    /// Añade `CreadoEn` a tablas creadas antes de existir esa columna.
    ///
    /// Las sesiones antiguas quedan con `CreadoEn = 0`, es decir, caducadas:
    /// basta con volver a iniciar sesión.
    async fn add_created_column(&self) -> Result<()> {
        let exists: i64 = sqlx::query_scalar(
            "SELECT COUNT(*) FROM pragma_table_info('Sesion') WHERE name = 'CreadoEn'",
        )
        .fetch_one(&self.pool)
        .await
        .context("no se pudo inspeccionar la tabla Sesion")?;

        if exists == 0 {
            sqlx::raw_sql("ALTER TABLE Sesion ADD COLUMN CreadoEn INTEGER NOT NULL DEFAULT 0;")
                .execute(&self.pool)
                .await
                .context("no se pudo añadir la columna CreadoEn")?;
        }

        Ok(())
    }

    /// Crea una sesión para el usuario y devuelve el token en claro.
    pub async fn create(&self, user_id: i64) -> Result<NewSession> {
        let token = new_token();
        let now = now();

        sqlx::query(
            "INSERT INTO Sesion (idTutor, TokenHash, CreadoEn, ExpiraEn) VALUES (?, ?, ?, ?)",
        )
        .bind(user_id)
        .bind(hash_token(&token))
        .bind(now)
        .bind(now + SESSION_TTL_SECS)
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
    /// Devuelve `None` si el token no existe, ha caducado por inactividad o
    /// ha superado su vida máxima.
    pub async fn user_for_token(&self, token: &str) -> Result<Option<CurrentUser>> {
        let now = now();

        let row = sqlx::query_as::<_, (i64, i64, i64, String)>(
            r#"
            SELECT s.idSesion, s.CreadoEn, t.idTutor, t.Usuario
            FROM Sesion s
            JOIN Tutor t ON t.idTutor = s.idTutor
            WHERE s.TokenHash = ?
              AND s.ExpiraEn > ?
              AND s.CreadoEn > ?
            "#,
        )
        .bind(hash_token(token))
        .bind(now)
        .bind(now - SESSION_MAX_LIFETIME_SECS)
        .fetch_optional(&self.pool)
        .await
        .context("no se pudo buscar la sesión")?;

        let Some((session_id, created_at, id, username)) = row else {
            return Ok(None);
        };

        // Caducidad deslizante, sin pasar nunca de la vida máxima.
        let expires_at = (now + SESSION_TTL_SECS).min(created_at + SESSION_MAX_LIFETIME_SECS);

        sqlx::query("UPDATE Sesion SET ExpiraEn = ? WHERE idSesion = ?")
            .bind(expires_at)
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

    /// Borra las sesiones caducadas por inactividad o por vida máxima.
    pub async fn delete_expired(&self) -> Result<u64> {
        let now = now();

        let result = sqlx::query("DELETE FROM Sesion WHERE ExpiraEn <= ? OR CreadoEn <= ?")
            .bind(now)
            .bind(now - SESSION_MAX_LIFETIME_SECS)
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
