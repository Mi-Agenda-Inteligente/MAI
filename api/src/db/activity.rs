use sqlx::SqlitePool;
use thiserror::Error;

use crate::alum::activities::{ActivityRequest, ActivityResponse};

#[derive(Debug, Error)]
pub enum ActivityDbError {
    #[error("error de base de datos")]
    Database(#[from] sqlx::Error),
    #[error("alumno no encontrado")]
    StudentNotFound,
    #[error("actividad no encontrada")]
    ActivityNotFound,
}

pub async fn list(
    pool: &SqlitePool,
    student_id: &str,
) -> Result<Vec<ActivityResponse>, ActivityDbError> {
    let rows = sqlx::query_as::<_, (i64, String, String, String, Option<String>, bool)>(
        "SELECT a.idActividad, a.Fecha, a.HoraInicio, a.HoraFinal, a.Descripcion, ca.completa
         FROM Actividad a
         JOIN Alumno_Completa_Actividad ca ON ca.idActividad = a.idActividad
         WHERE ca.idAlum = ?
         ORDER BY a.Fecha, a.HoraInicio, a.idActividad",
    )
    .bind(student_id)
    .fetch_all(pool)
    .await?;
    Ok(rows
        .into_iter()
        .map(
            |(id, fecha, hora_inicio, hora_final, descripcion, completa)| ActivityResponse {
                id,
                fecha,
                hora_inicio,
                hora_final,
                descripcion,
                completa,
            },
        )
        .collect())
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
        "INSERT INTO Actividad (Fecha, HoraInicio, HoraFinal, Descripcion)
         VALUES (?, ?, ?, ?)",
    )
    .bind(&activity.fecha)
    .bind(&activity.hora_inicio)
    .bind(&activity.hora_final)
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
    transaction.commit().await?;
    Ok(ActivityResponse {
        id,
        fecha: activity.fecha.clone(),
        hora_inicio: activity.hora_inicio.clone(),
        hora_final: activity.hora_final.clone(),
        descripcion: activity.descripcion.clone(),
        completa: false,
    })
}

pub async fn get(
    pool: &SqlitePool,
    student_id: &str,
    activity_id: i64,
) -> Result<ActivityResponse, ActivityDbError> {
    sqlx::query_as::<_, (i64, String, String, String, Option<String>, bool)>(
        "SELECT a.idActividad, a.Fecha, a.HoraInicio, a.HoraFinal, a.Descripcion, ca.completa
         FROM Actividad a
         JOIN Alumno_Completa_Actividad ca ON ca.idActividad = a.idActividad
         WHERE ca.idAlum = ? AND a.idActividad = ?",
    )
    .bind(student_id)
    .bind(activity_id)
    .fetch_optional(pool)
    .await?
    .map(
        |(id, fecha, hora_inicio, hora_final, descripcion, completa)| ActivityResponse {
            id,
            fecha,
            hora_inicio,
            hora_final,
            descripcion,
            completa,
        },
    )
    .ok_or(ActivityDbError::ActivityNotFound)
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
         SET Fecha = ?, HoraInicio = ?, HoraFinal = ?, Descripcion = ?
         WHERE idActividad = ?",
    )
    .bind(&activity.fecha)
    .bind(&activity.hora_inicio)
    .bind(&activity.hora_final)
    .bind(&activity.descripcion)
    .bind(activity_id)
    .execute(pool)
    .await?;
    Ok(ActivityResponse {
        id: activity_id,
        fecha: activity.fecha.clone(),
        hora_inicio: activity.hora_inicio.clone(),
        hora_final: activity.hora_final.clone(),
        descripcion: activity.descripcion.clone(),
        completa: current.completa,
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
