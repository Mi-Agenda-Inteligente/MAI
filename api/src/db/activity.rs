use sqlx::{QueryBuilder, Sqlite, SqlitePool};
use thiserror::Error;
use time::PlainDateTime;

use crate::alum::activities::{ActivityRequest, ActivityResponse, date_time};

#[derive(Debug, Error)]
pub enum ActivityDbError {
    #[error("error de base de datos")]
    Database(#[from] sqlx::Error),
    #[error("fecha de actividad inválida")]
    InvalidDateTime(#[from] time::error::Parse),
    #[error("alumno no encontrado")]
    StudentNotFound,
    #[error("actividad no encontrada")]
    ActivityNotFound,
}

pub async fn list(
    pool: &SqlitePool,
    student_id: &str,
    fecha_inicio: Option<PlainDateTime>,
    fecha_fin: Option<PlainDateTime>,
) -> Result<Vec<ActivityResponse>, ActivityDbError> {
    let mut query = QueryBuilder::<Sqlite>::new(
        "SELECT a.idActividad, a.FechaInicio, a.FechaFin, a.Descripcion, ca.completa
         FROM Actividad a
         JOIN Alumno_Completa_Actividad ca ON ca.idActividad = a.idActividad
         WHERE ca.idAlum = ",
    );
    query.push_bind(student_id);
    if let Some(fecha_inicio) = fecha_inicio {
        query.push(" AND a.FechaInicio >= ");
        query.push_bind(date_time::to_iso(fecha_inicio));
    }
    if let Some(fecha_fin) = fecha_fin {
        query.push(" AND a.FechaFin <= ");
        query.push_bind(date_time::to_iso(fecha_fin));
    }
    query.push(" ORDER BY a.FechaInicio, a.idActividad");

    let rows = query
        .build_query_as::<(i64, String, String, Option<String>, bool)>()
        .fetch_all(pool)
        .await?;
    let mut actividades = Vec::with_capacity(rows.len());
    for (id, fecha_inicio, fecha_fin, descripcion, completa) in rows {
        let pictogramas = obtener_pictogramas(pool, id).await?;
        actividades.push(ActivityResponse {
            id,
            fecha_inicio: parse_datetime(&fecha_inicio)?,
            fecha_fin: parse_datetime(&fecha_fin)?,
            descripcion,
            completa,
            pictogramas,
        });
    }
    Ok(actividades)
}

pub async fn create(
    pool: &SqlitePool,
    student_id: &str,
    activity: &ActivityRequest,
) -> Result<ActivityResponse, ActivityDbError> {
    let mut transaction = pool.begin().await?;
    let student_exists: bool =
        sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Alumno WHERE idAlum = ?)")
            .bind(student_id)
            .fetch_one(&mut *transaction)
            .await?;
    if !student_exists {
        return Err(ActivityDbError::StudentNotFound);
    }

    let result = sqlx::query(
        "INSERT INTO Actividad (FechaInicio, FechaFin, Descripcion)
         VALUES (?, ?, ?)",
    )
    .bind(date_time::to_iso(activity.fecha_inicio))
    .bind(date_time::to_iso(activity.fecha_fin))
    .bind(&activity.descripcion)
    .execute(&mut *transaction)
    .await?;
    let id = result.last_insert_rowid();
    sqlx::query(
        "INSERT INTO Alumno_Completa_Actividad (idAlum, idActividad, completa)
         VALUES (?, ?, FALSE)",
    )
    .bind(student_id)
    .bind(id)
    .execute(&mut *transaction)
    .await?;

    for (orden, id_pict) in activity.pictogramas.iter().enumerate() {
        sqlx::query(
            "INSERT INTO Actividad_Tiene_Picto (idPict, idActividad, Orden) VALUES (?, ?, ?)",
        )
        .bind(*id_pict)
        .bind(id)
        .bind(orden as i64)
        .execute(&mut *transaction)
        .await?;
    }

    transaction.commit().await?;
    Ok(ActivityResponse {
        id,
        fecha_inicio: activity.fecha_inicio,
        fecha_fin: activity.fecha_fin,
        descripcion: activity.descripcion.clone(),
        completa: false,
        pictogramas: activity.pictogramas.clone(),
    })
}

pub async fn get(
    pool: &SqlitePool,
    student_id: &str,
    activity_id: i64,
) -> Result<ActivityResponse, ActivityDbError> {
    let row = sqlx::query_as::<_, (i64, String, String, Option<String>, bool)>(
        "SELECT a.idActividad, a.FechaInicio, a.FechaFin, a.Descripcion, ca.completa
         FROM Actividad a
         JOIN Alumno_Completa_Actividad ca ON ca.idActividad = a.idActividad
         WHERE ca.idAlum = ? AND a.idActividad = ?",
    )
    .bind(student_id)
    .bind(activity_id)
    .fetch_optional(pool)
    .await?
    .ok_or(ActivityDbError::ActivityNotFound)?;

    let (id, fecha_inicio, fecha_fin, descripcion, completa) = row;
    let pictogramas = obtener_pictogramas(pool, id).await?;

    Ok(ActivityResponse {
        id,
        fecha_inicio: parse_datetime(&fecha_inicio)?,
        fecha_fin: parse_datetime(&fecha_fin)?,
        descripcion,
        completa,
        pictogramas,
    })
}

pub async fn update(
    pool: &SqlitePool,
    student_id: &str,
    activity_id: i64,
    activity: &ActivityRequest,
) -> Result<ActivityResponse, ActivityDbError> {
    let current = get(pool, student_id, activity_id).await?;
    sqlx::query(
        "UPDATE Actividad
         SET FechaInicio = ?, FechaFin = ?, Descripcion = ?
         WHERE idActividad = ?",
    )
    .bind(date_time::to_iso(activity.fecha_inicio))
    .bind(date_time::to_iso(activity.fecha_fin))
    .bind(&activity.descripcion)
    .bind(activity_id)
    .execute(pool)
    .await?;

    sqlx::query("DELETE FROM Actividad_Tiene_Picto WHERE idActividad = ?")
        .bind(activity_id)
        .execute(pool)
        .await?;

    for (orden, id_pict) in activity.pictogramas.iter().enumerate() {
        sqlx::query(
            "INSERT INTO Actividad_Tiene_Picto (idPict, idActividad, Orden) VALUES (?, ?, ?)",
        )
        .bind(*id_pict)
        .bind(activity_id)
        .bind(orden as i64)
        .execute(pool)
        .await?;
    }

    let pictogramas = obtener_pictogramas(pool, activity_id).await?;

    Ok(ActivityResponse {
        id: activity_id,
        fecha_inicio: activity.fecha_inicio,
        fecha_fin: activity.fecha_fin,
        descripcion: activity.descripcion.clone(),
        completa: current.completa,
        pictogramas,
    })
}

pub async fn set_completion(
    pool: &SqlitePool,
    student_id: &str,
    activity_id: i64,
    completa: bool,
) -> Result<ActivityResponse, ActivityDbError> {
    let current = get(pool, student_id, activity_id).await?;
    sqlx::query(
        "UPDATE Alumno_Completa_Actividad
         SET completa = ?
         WHERE idAlum = ? AND idActividad = ?",
    )
    .bind(completa)
    .bind(student_id)
    .bind(activity_id)
    .execute(pool)
    .await?;
    Ok(ActivityResponse {
        completa,
        ..current
    })
}

fn parse_datetime(value: &str) -> Result<PlainDateTime, ActivityDbError> {
    date_time::from_iso(value).map_err(ActivityDbError::from)
}

async fn obtener_pictogramas(
    pool: &SqlitePool,
    id_actividad: i64,
) -> Result<Vec<u32>, ActivityDbError> {
    let pictogramas: Vec<i64> = sqlx::query_scalar(
        "SELECT idPict FROM Actividad_Tiene_Picto WHERE idActividad = ? ORDER BY Orden",
    )
    .bind(id_actividad)
    .fetch_all(pool)
    .await?;

    Ok(pictogramas.into_iter().map(|p| p as u32).collect())
}

pub async fn delete(
    pool: &SqlitePool,
    student_id: &str,
    activity_id: i64,
) -> Result<(), ActivityDbError> {
    let mut transaction = pool.begin().await?;
    let activity_exists: bool = sqlx::query_scalar(
        "SELECT EXISTS(
            SELECT 1
            FROM Alumno_Completa_Actividad
            WHERE idAlum = ? AND idActividad = ?
        )",
    )
    .bind(student_id)
    .bind(activity_id)
    .fetch_one(&mut *transaction)
    .await?;
    if !activity_exists {
        return Err(ActivityDbError::ActivityNotFound);
    }

    sqlx::query("DELETE FROM Alumno_Completa_Actividad WHERE idAlum = ? AND idActividad = ?")
        .bind(student_id)
        .bind(activity_id)
        .execute(&mut *transaction)
        .await?;

    let has_other_students: bool = sqlx::query_scalar(
        "SELECT EXISTS(
            SELECT 1
            FROM Alumno_Completa_Actividad
            WHERE idActividad = ?
        )",
    )
    .bind(activity_id)
    .fetch_one(&mut *transaction)
    .await?;
    if !has_other_students {
        sqlx::query("DELETE FROM Actividad_Tiene_Picto WHERE idActividad = ?")
            .bind(activity_id)
            .execute(&mut *transaction)
            .await?;
        sqlx::query("DELETE FROM Actividad WHERE idActividad = ?")
            .bind(activity_id)
            .execute(&mut *transaction)
            .await?;
    }

    transaction.commit().await?;
    Ok(())
}
