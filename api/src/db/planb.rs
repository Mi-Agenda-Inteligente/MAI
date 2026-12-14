//! Persistencia de los planes B de cada tutor.

use sqlx::SqlitePool;
use thiserror::Error;

use crate::activities::planb::{PlanBRequest, PlanBResponse};

#[derive(Debug, Error)]
pub enum PlanBDbError {
    #[error("error de base de datos")]
    Database(#[from] sqlx::Error),
    #[error("plan B no encontrado")]
    NotFound,
    #[error("tutor no encontrado")]
    TutorNotFound,
}

pub async fn list(pool: &SqlitePool, tutor_id: &str) -> Result<Vec<PlanBResponse>, PlanBDbError> {
    let rows = sqlx::query_as::<_, (i64, String, String)>(
        "SELECT idPlan, Nombre, descripcion
         FROM PlanB
         WHERE idTutor = ?
         ORDER BY idPlan",
    )
    .bind(tutor_id)
    .fetch_all(pool)
    .await?;

    let mut planes = Vec::with_capacity(rows.len());
    for (id, nombre, descripcion) in rows {
        let pictogramas = obtener_pictogramas(pool, id).await?;
        planes.push(PlanBResponse {
            id,
            nombre,
            descripcion,
            pictogramas,
        });
    }
    Ok(planes)
}

pub async fn get(
    pool: &SqlitePool,
    tutor_id: &str,
    plan_id: i64,
) -> Result<PlanBResponse, PlanBDbError> {
    let row = sqlx::query_as::<_, (i64, String, String)>(
        "SELECT idPlan, Nombre, descripcion
         FROM PlanB
         WHERE idPlan = ? AND idTutor = ?",
    )
    .bind(plan_id)
    .bind(tutor_id)
    .fetch_optional(pool)
    .await?
    .ok_or(PlanBDbError::NotFound)?;

    plan_response(pool, row).await
}

/// Consulta un plan B sin filtrar por tutor.
///
/// Se usa para que un alumno pueda obtener el contenido del plan desde su
/// identificador, por ejemplo al abrir una actividad que lo referencia.
pub async fn get_by_id(pool: &SqlitePool, plan_id: i64) -> Result<PlanBResponse, PlanBDbError> {
    let row = sqlx::query_as::<_, (i64, String, String)>(
        "SELECT idPlan, Nombre, descripcion
         FROM PlanB
         WHERE idPlan = ?",
    )
    .bind(plan_id)
    .fetch_optional(pool)
    .await?
    .ok_or(PlanBDbError::NotFound)?;

    plan_response(pool, row).await
}

async fn plan_response(
    pool: &SqlitePool,
    row: (i64, String, String),
) -> Result<PlanBResponse, PlanBDbError> {
    let (id, nombre, descripcion) = row;
    let pictogramas = obtener_pictogramas(pool, id).await?;
    Ok(PlanBResponse {
        id,
        nombre,
        descripcion,
        pictogramas,
    })
}

pub async fn create(
    pool: &SqlitePool,
    tutor_id: &str,
    plan: &PlanBRequest,
) -> Result<PlanBResponse, PlanBDbError> {
    let mut transaction = pool.begin().await?;
    let tutor_exists: bool =
        sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Tutor WHERE idTutor = ?)")
            .bind(tutor_id)
            .fetch_one(&mut *transaction)
            .await?;
    if !tutor_exists {
        return Err(PlanBDbError::TutorNotFound);
    }

    let result = sqlx::query(
        "INSERT INTO PlanB (Nombre, descripcion, idTutor)
         VALUES (?, ?, ?)",
    )
    .bind(&plan.nombre)
    .bind(&plan.descripcion)
    .bind(tutor_id)
    .execute(&mut *transaction)
    .await?;
    let id = result.last_insert_rowid();
    insertar_pictogramas(&mut transaction, id, &plan.pictogramas).await?;
    transaction.commit().await?;

    Ok(PlanBResponse {
        id,
        nombre: plan.nombre.clone(),
        descripcion: plan.descripcion.clone(),
        pictogramas: plan.pictogramas.clone(),
    })
}

pub async fn update(
    pool: &SqlitePool,
    tutor_id: &str,
    plan_id: i64,
    plan: &PlanBRequest,
) -> Result<PlanBResponse, PlanBDbError> {
    let mut transaction = pool.begin().await?;
    let plan_exists: bool =
        sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM PlanB WHERE idPlan = ? AND idTutor = ?)")
            .bind(plan_id)
            .bind(tutor_id)
            .fetch_one(&mut *transaction)
            .await?;
    if !plan_exists {
        return Err(PlanBDbError::NotFound);
    }

    sqlx::query(
        "UPDATE PlanB
         SET Nombre = ?, descripcion = ?
         WHERE idPlan = ? AND idTutor = ?",
    )
    .bind(&plan.nombre)
    .bind(&plan.descripcion)
    .bind(plan_id)
    .bind(tutor_id)
    .execute(&mut *transaction)
    .await?;

    sqlx::query("DELETE FROM Plan_Tiene_Pictograma WHERE idPlan = ?")
        .bind(plan_id)
        .execute(&mut *transaction)
        .await?;
    insertar_pictogramas(&mut transaction, plan_id, &plan.pictogramas).await?;
    transaction.commit().await?;

    Ok(PlanBResponse {
        id: plan_id,
        nombre: plan.nombre.clone(),
        descripcion: plan.descripcion.clone(),
        pictogramas: plan.pictogramas.clone(),
    })
}

pub async fn delete(pool: &SqlitePool, tutor_id: &str, plan_id: i64) -> Result<(), PlanBDbError> {
    let mut transaction = pool.begin().await?;
    let plan_exists: bool =
        sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM PlanB WHERE idPlan = ? AND idTutor = ?)")
            .bind(plan_id)
            .bind(tutor_id)
            .fetch_one(&mut *transaction)
            .await?;
    if !plan_exists {
        return Err(PlanBDbError::NotFound);
    }

    // Las actividades que apuntaban al plan se conservan sin plan B.
    sqlx::query("UPDATE Actividad SET idPlan = NULL WHERE idPlan = ?")
        .bind(plan_id)
        .execute(&mut *transaction)
        .await?;
    sqlx::query("DELETE FROM PlanB WHERE idPlan = ? AND idTutor = ?")
        .bind(plan_id)
        .bind(tutor_id)
        .execute(&mut *transaction)
        .await?;
    transaction.commit().await?;
    Ok(())
}

async fn insertar_pictogramas(
    transaction: &mut sqlx::Transaction<'_, sqlx::Sqlite>,
    plan_id: i64,
    pictogramas: &[u32],
) -> Result<(), sqlx::Error> {
    for (orden, id_pict) in pictogramas.iter().enumerate() {
        sqlx::query("INSERT INTO Plan_Tiene_Pictograma (idPlan, idPicto, orden) VALUES (?, ?, ?)")
            .bind(plan_id)
            .bind(*id_pict)
            .bind(orden as i64)
            .execute(&mut **transaction)
            .await?;
    }
    Ok(())
}

async fn obtener_pictogramas(pool: &SqlitePool, plan_id: i64) -> Result<Vec<u32>, sqlx::Error> {
    let pictogramas: Vec<i64> = sqlx::query_scalar(
        "SELECT idPicto FROM Plan_Tiene_Pictograma WHERE idPlan = ? ORDER BY orden",
    )
    .bind(plan_id)
    .fetch_all(pool)
    .await?;
    Ok(pictogramas.into_iter().map(|pict| pict as u32).collect())
}
