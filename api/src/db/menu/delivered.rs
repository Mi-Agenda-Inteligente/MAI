//! Repositorio de menús entregados.

use sqlx::SqlitePool;
use thiserror::Error;

/// Alumno junto con el estado de entrega de su menú y su alias.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DeliveredMenuRecord {
    /// Identificador del alumno.
    pub id_alum: String,
    /// Estado de entrega del menú, o `None` si no hay registro.
    pub entregado: Option<bool>,
    /// Alias del alumno o su nombre de usuario si no tiene alias.
    pub alias: String,
}

/// Errores del repositorio de menús entregados.
#[derive(Debug, Error)]
pub enum DeliveredMenuDbError {
    /// El alumno indicado no existe.
    #[error("alumno no encontrado")]
    StudentNotFound,
    /// SQLite devolvió un error al ejecutar una consulta.
    #[error("error de base de datos")]
    Database(#[from] sqlx::Error),
}

/// Lista alumnos con el estado de entrega de su menú y su alias,
/// opcionalmente filtrados por clase.
///
/// Si un alumno no tiene registro en `Menu_entregado`, `entregado` es `None`.
/// Si el alumno no tiene alias, se usa su nombre de usuario.
pub async fn list_delivered_menus(
    pool: &SqlitePool,
    class_id: Option<i64>,
) -> sqlx::Result<Vec<DeliveredMenuRecord>> {
    let rows = if let Some(class_id) = class_id {
        sqlx::query_as::<_, (String, Option<bool>, String)>(
            "SELECT a.idAlum, me.entregado,
                    COALESCE(NULLIF(a.alias, ''), u.Usuario)
             FROM Clase_Tiene_Alumno ca
             JOIN Alumno a ON a.idAlum = ca.idAlum
             JOIN Usuario u ON u.uuid = a.idAlum
             LEFT JOIN Menu_entregado me ON me.idAlum = a.idAlum
             WHERE ca.idClase = ?
             ORDER BY a.idAlum",
        )
        .bind(class_id)
        .fetch_all(pool)
        .await?
    } else {
        sqlx::query_as::<_, (String, Option<bool>, String)>(
            "SELECT a.idAlum, me.entregado,
                    COALESCE(NULLIF(a.alias, ''), u.Usuario)
             FROM Alumno a
             JOIN Usuario u ON u.uuid = a.idAlum
             LEFT JOIN Menu_entregado me ON me.idAlum = a.idAlum
             ORDER BY a.idAlum",
        )
        .fetch_all(pool)
        .await?
    };

    Ok(rows
        .into_iter()
        .map(|(id_alum, entregado, alias)| DeliveredMenuRecord {
            id_alum,
            entregado,
            alias,
        })
        .collect())
}

/// Crea o actualiza el estado de entrega del menú de un alumno.
pub async fn set_delivered_menu(
    pool: &SqlitePool,
    student_id: &str,
    entregado: bool,
) -> Result<(), DeliveredMenuDbError> {
    let mut transaction = pool.begin().await?;
    let student_exists: bool =
        sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Alumno WHERE idAlum = ?)")
            .bind(student_id)
            .fetch_one(&mut *transaction)
            .await?;
    if !student_exists {
        return Err(DeliveredMenuDbError::StudentNotFound);
    }

    sqlx::query(
        "INSERT INTO Menu_entregado (idAlum, entregado) VALUES (?, ?)
         ON CONFLICT(idAlum) DO UPDATE SET entregado = excluded.entregado",
    )
    .bind(student_id)
    .bind(entregado)
    .execute(&mut *transaction)
    .await?;

    transaction.commit().await?;
    Ok(())
}
