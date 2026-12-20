//! Repositorio de tipos de actividad.

use sqlx::SqlitePool;
use thiserror::Error;

/// Tipo de actividad almacenado en la base de datos.
#[derive(Debug, Clone)]
pub struct ActivityTypeRecord {
    /// Identificador textual del tipo de actividad.
    pub id: String,
}

/// Errores del repositorio de tipos de actividad.
#[derive(Debug, Error)]
pub enum ActivityTypeDbError {
    /// El tipo de actividad indicado no existe.
    #[error("tipo de actividad no encontrado")]
    NotFound,
    /// Ya existe un tipo de actividad con ese identificador.
    #[error("ya existe un tipo de actividad con ese identificador")]
    AlreadyExists,
    /// El tipo de actividad está referenciado por alguna actividad y no se puede borrar.
    #[error("el tipo de actividad está en uso")]
    InUse,
    /// SQLite devolvió un error al ejecutar una consulta.
    #[error("error de base de datos")]
    Database(#[from] sqlx::Error),
}

/// Lista todos los tipos de actividad ordenados por identificador.
pub async fn list_activity_types(
    pool: &SqlitePool,
) -> Result<Vec<ActivityTypeRecord>, ActivityTypeDbError> {
    let rows = sqlx::query_scalar::<_, String>("SELECT idTipo FROM Tipo_Actividad ORDER BY idTipo")
        .fetch_all(pool)
        .await?;

    Ok(rows
        .into_iter()
        .map(|id| ActivityTypeRecord { id })
        .collect())
}

/// Busca un tipo de actividad por su identificador.
pub async fn get_activity_type(
    pool: &SqlitePool,
    id: &str,
) -> Result<Option<ActivityTypeRecord>, ActivityTypeDbError> {
    let id = sqlx::query_scalar::<_, String>("SELECT idTipo FROM Tipo_Actividad WHERE idTipo = ?")
        .bind(id)
        .fetch_optional(pool)
        .await?;

    Ok(id.map(|id| ActivityTypeRecord { id }))
}

/// Crea un tipo de actividad si no existe ya.
pub async fn create_activity_type(
    pool: &SqlitePool,
    id: &str,
) -> Result<ActivityTypeRecord, ActivityTypeDbError> {
    if activity_type_exists(pool, id).await? {
        return Err(ActivityTypeDbError::AlreadyExists);
    }

    sqlx::query("INSERT INTO Tipo_Actividad (idTipo) VALUES (?)")
        .bind(id)
        .execute(pool)
        .await?;

    Ok(ActivityTypeRecord { id: id.to_owned() })
}

/// Renombra un tipo de actividad actualizando las actividades que lo usan.
pub async fn rename_activity_type(
    pool: &SqlitePool,
    old_id: &str,
    new_id: &str,
) -> Result<(), ActivityTypeDbError> {
    let mut transaction = pool.begin().await?;
    if !activity_type_exists(&mut *transaction, old_id).await? {
        return Err(ActivityTypeDbError::NotFound);
    }
    if old_id == new_id {
        return Ok(());
    }
    if activity_type_exists(&mut *transaction, new_id).await? {
        return Err(ActivityTypeDbError::AlreadyExists);
    }

    // Se crea primero el identificador nuevo para que las actividades puedan
    // apuntar a él sin violar la clave foránea y después se elimina el antiguo.
    sqlx::query("INSERT INTO Tipo_Actividad (idTipo) VALUES (?)")
        .bind(new_id)
        .execute(&mut *transaction)
        .await?;
    sqlx::query("UPDATE Actividad SET idTipo = ? WHERE idTipo = ?")
        .bind(new_id)
        .bind(old_id)
        .execute(&mut *transaction)
        .await?;
    sqlx::query("DELETE FROM Tipo_Actividad WHERE idTipo = ?")
        .bind(old_id)
        .execute(&mut *transaction)
        .await?;

    transaction.commit().await?;
    Ok(())
}

/// Elimina un tipo de actividad si existe y no está en uso.
pub async fn delete_activity_type(pool: &SqlitePool, id: &str) -> Result<(), ActivityTypeDbError> {
    let mut transaction = pool.begin().await?;
    if !activity_type_exists(&mut *transaction, id).await? {
        return Err(ActivityTypeDbError::NotFound);
    }
    let in_use: bool =
        sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Actividad WHERE idTipo = ?)")
            .bind(id)
            .fetch_one(&mut *transaction)
            .await?;
    if in_use {
        return Err(ActivityTypeDbError::InUse);
    }

    sqlx::query("DELETE FROM Tipo_Actividad WHERE idTipo = ?")
        .bind(id)
        .execute(&mut *transaction)
        .await?;

    transaction.commit().await?;
    Ok(())
}

async fn activity_type_exists(
    executor: impl sqlx::Executor<'_, Database = sqlx::Sqlite>,
    id: &str,
) -> Result<bool, sqlx::Error> {
    sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Tipo_Actividad WHERE idTipo = ?)")
        .bind(id)
        .fetch_one(executor)
        .await
}
