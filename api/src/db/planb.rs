//! Persistencia de los planes B de cada tutor.

use std::collections::HashMap;

use sqlx::{QueryBuilder, Sqlite, SqlitePool};
use thiserror::Error;

use crate::activities::planb::{PlanBRequest, PlanBResponse};

/// Errores del repositorio de planes B.
#[derive(Debug, Error)]
pub enum PlanBDbError {
    /// SQLite devolvió un error al ejecutar una consulta.
    #[error("error de base de datos")]
    Database(#[from] sqlx::Error),
    /// El plan B no existe o no pertenece al tutor indicado.
    #[error("plan B no encontrado")]
    NotFound,
    /// El tutor indicado no existe.
    #[error("tutor no encontrado")]
    TutorNotFound,
}

/// Lista los planes B de un tutor ordenados por identificador.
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

    let ids = rows.iter().map(|row| row.0).collect::<Vec<_>>();
    let mut pictogramas = pictogramas_por_plan(pool, &ids).await?;

    let mut planes = Vec::with_capacity(rows.len());
    for (id, nombre, descripcion) in rows {
        planes.push(PlanBResponse {
            id,
            nombre,
            descripcion,
            pictogramas: pictogramas.remove(&id).unwrap_or_default(),
        });
    }
    Ok(planes)
}

/// Obtiene un plan B de un tutor concreto.
pub async fn get(
    pool: &SqlitePool,
    tutor_id: &str,
    plan_id: i64,
) -> Result<PlanBResponse, PlanBDbError> {
    let row = find(pool, plan_id, Some(tutor_id))
        .await?
        .ok_or(PlanBDbError::NotFound)?;
    plan_response(pool, row).await
}

/// Consulta un plan B sin filtrar por tutor.
///
/// Se usa para que cualquier usuario autenticado pueda obtener el contenido del
/// plan desde su identificador, por ejemplo al abrir una actividad que lo
/// referencia.
pub async fn get_by_id(pool: &SqlitePool, plan_id: i64) -> Result<PlanBResponse, PlanBDbError> {
    let row = find(pool, plan_id, None)
        .await?
        .ok_or(PlanBDbError::NotFound)?;
    plan_response(pool, row).await
}

async fn find(
    pool: &SqlitePool,
    plan_id: i64,
    tutor_id: Option<&str>,
) -> Result<Option<(i64, String, String)>, sqlx::Error> {
    match tutor_id {
        Some(tutor_id) => {
            sqlx::query_as(
                "SELECT idPlan, Nombre, descripcion
                 FROM PlanB
                 WHERE idPlan = ? AND idTutor = ?",
            )
            .bind(plan_id)
            .bind(tutor_id)
            .fetch_optional(pool)
            .await
        }
        None => {
            sqlx::query_as(
                "SELECT idPlan, Nombre, descripcion
                 FROM PlanB
                 WHERE idPlan = ?",
            )
            .bind(plan_id)
            .fetch_optional(pool)
            .await
        }
    }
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

/// Crea un plan B asociado a un tutor y guarda sus pictogramas.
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

/// Actualiza un plan B del tutor y reemplaza sus pictogramas.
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

/// Elimina un plan B del tutor y desasocia las actividades que lo usaban.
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
    transaction: &mut sqlx::Transaction<'_, Sqlite>,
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

async fn pictogramas_por_plan(
    pool: &SqlitePool,
    ids: &[i64],
) -> Result<HashMap<i64, Vec<u32>>, sqlx::Error> {
    if ids.is_empty() {
        return Ok(HashMap::new());
    }

    let mut query = QueryBuilder::<Sqlite>::new(
        "SELECT idPlan, idPicto FROM Plan_Tiene_Pictograma WHERE idPlan IN (",
    );
    let mut separated = query.separated(", ");
    for id in ids {
        separated.push_bind(id);
    }
    separated.push_unseparated(") ORDER BY idPlan, orden");

    let rows = query.build_query_as::<(i64, i64)>().fetch_all(pool).await?;
    let mut pictogramas: HashMap<i64, Vec<u32>> = HashMap::new();
    for (plan_id, pict) in rows {
        pictogramas.entry(plan_id).or_default().push(pict as u32);
    }
    Ok(pictogramas)
}
