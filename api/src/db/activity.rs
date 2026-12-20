//! Repositorio de actividades y su relación con alumnos y clases.

use std::collections::HashMap;

use sqlx::{QueryBuilder, Sqlite, SqlitePool};
use thiserror::Error;
use time::PlainDateTime;

use crate::{
    activities::{AdminActivityRequest, AdminActivityResponse},
    alum::activities::{ActivityRequest, ActivityResponse, date_time},
};

pub mod types;

/// Errores del repositorio de actividades.
#[derive(Debug, Error)]
pub enum ActivityDbError {
    /// SQLite devolvió un error al ejecutar una consulta.
    #[error("error de base de datos")]
    Database(#[from] sqlx::Error),
    /// Una fecha almacenada no tiene el formato ISO local esperado.
    #[error("fecha de actividad inválida")]
    InvalidDateTime(#[from] time::error::Parse),
    /// El alumno indicado no existe.
    #[error("alumno no encontrado")]
    StudentNotFound,
    /// La clase indicada no existe.
    #[error("clase no encontrada")]
    ClassNotFound,
    /// La actividad indicada no existe o no está asociada al alumno o clase.
    #[error("actividad no encontrada")]
    ActivityNotFound,
    /// El tipo de actividad indicado no existe.
    #[error("tipo de actividad no encontrado")]
    ActivityTypeNotFound,
    /// El plan B indicado no existe.
    #[error("plan B no encontrado")]
    PlanBNotFound,
}

/// Lista las actividades de un alumno, opcionalmente filtradas por un rango inclusivo de fechas.
pub async fn list(
    pool: &SqlitePool,
    student_id: &str,
    fecha_inicio: Option<PlainDateTime>,
    fecha_fin: Option<PlainDateTime>,
) -> Result<Vec<ActivityResponse>, ActivityDbError> {
    let mut query = QueryBuilder::<Sqlite>::new(
        "SELECT a.idActividad, a.idTipo, a.FechaInicio, a.FechaFin, a.Descripcion, a.idPlan, ca.completa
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
        .build_query_as::<(
            i64,
            Option<String>,
            String,
            String,
            Option<String>,
            Option<i64>,
            bool,
        )>()
        .fetch_all(pool)
        .await?;
    let ids = rows.iter().map(|row| row.0).collect::<Vec<_>>();
    let mut pictogramas = pictogramas_por_actividad(pool, &ids).await?;

    let mut actividades = Vec::with_capacity(rows.len());
    for (id, tipo, fecha_inicio, fecha_fin, descripcion, planb_id, completa) in rows {
        actividades.push(ActivityResponse {
            id,
            tipo,
            fecha_inicio: parse_datetime(&fecha_inicio)?,
            fecha_fin: parse_datetime(&fecha_fin)?,
            descripcion,
            planb_id,
            completa,
            pictogramas: pictogramas.remove(&id).unwrap_or_default(),
        });
    }
    Ok(actividades)
}

/// Lista las actividades de una clase sin estado de compleción, opcionalmente filtradas por fechas.
pub async fn list_for_class(
    pool: &SqlitePool,
    class_id: i64,
    fecha_inicio: Option<PlainDateTime>,
    fecha_fin: Option<PlainDateTime>,
) -> Result<Vec<ActivityResponse>, ActivityDbError> {
    let mut query = QueryBuilder::<Sqlite>::new(
        "SELECT a.idActividad, a.idTipo, a.FechaInicio, a.FechaFin, a.Descripcion, a.idPlan
         FROM Actividad a
         JOIN Clase_Tiene_Actividad cta ON cta.idActividad = a.idActividad
         WHERE cta.idClase = ",
    );
    query.push_bind(class_id);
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
        .build_query_as::<(
            i64,
            Option<String>,
            String,
            String,
            Option<String>,
            Option<i64>,
        )>()
        .fetch_all(pool)
        .await?;
    let ids = rows.iter().map(|row| row.0).collect::<Vec<_>>();
    let mut pictogramas = pictogramas_por_actividad(pool, &ids).await?;

    let mut actividades = Vec::with_capacity(rows.len());
    for (id, tipo, fecha_inicio, fecha_fin, descripcion, planb_id) in rows {
        actividades.push(ActivityResponse {
            id,
            tipo,
            fecha_inicio: parse_datetime(&fecha_inicio)?,
            fecha_fin: parse_datetime(&fecha_fin)?,
            descripcion,
            planb_id,
            completa: false,
            pictogramas: pictogramas.remove(&id).unwrap_or_default(),
        });
    }
    Ok(actividades)
}

/// Crea una actividad personal asignada a un alumno y devuelve su representación.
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

    let tipo = activity.tipo.as_deref().unwrap_or("personal");
    ensure_activity_type_exists(&mut *transaction, tipo).await?;
    if let Some(planb_id) = activity.planb_id {
        ensure_plan_b_exists(&mut *transaction, planb_id).await?;
    }

    let id = insert_activity(
        &mut transaction,
        tipo,
        activity.fecha_inicio,
        activity.fecha_fin,
        activity.descripcion.as_deref(),
        activity.planb_id,
    )
    .await?;
    sqlx::query(
        "INSERT INTO Alumno_Completa_Actividad (idAlum, idActividad, completa)
         VALUES (?, ?, FALSE)",
    )
    .bind(student_id)
    .bind(id)
    .execute(&mut *transaction)
    .await?;
    insertar_pictogramas(&mut transaction, id, &activity.pictogramas).await?;
    transaction.commit().await?;

    Ok(ActivityResponse {
        id,
        tipo: Some(tipo.to_owned()),
        fecha_inicio: activity.fecha_inicio,
        fecha_fin: activity.fecha_fin,
        descripcion: activity.descripcion.clone(),
        planb_id: activity.planb_id,
        completa: false,
        pictogramas: activity.pictogramas.clone(),
    })
}

/// Crea una actividad asociada a una clase y devuelve su representación.
pub async fn create_for_class(
    pool: &SqlitePool,
    class_id: i64,
    activity: &ActivityRequest,
) -> Result<ActivityResponse, ActivityDbError> {
    let mut transaction = pool.begin().await?;
    let class_exists: bool =
        sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Clase WHERE idClase = ?)")
            .bind(class_id)
            .fetch_one(&mut *transaction)
            .await?;
    if !class_exists {
        return Err(ActivityDbError::ClassNotFound);
    }

    let tipo = activity.tipo.as_deref().unwrap_or("personal");
    ensure_activity_type_exists(&mut *transaction, tipo).await?;
    if let Some(planb_id) = activity.planb_id {
        ensure_plan_b_exists(&mut *transaction, planb_id).await?;
    }

    let id = insert_activity(
        &mut transaction,
        tipo,
        activity.fecha_inicio,
        activity.fecha_fin,
        activity.descripcion.as_deref(),
        activity.planb_id,
    )
    .await?;
    sqlx::query("INSERT INTO Clase_Tiene_Actividad (idClase, idActividad) VALUES (?, ?)")
        .bind(class_id)
        .bind(id)
        .execute(&mut *transaction)
        .await?;
    insertar_pictogramas(&mut transaction, id, &activity.pictogramas).await?;
    transaction.commit().await?;

    Ok(ActivityResponse {
        id,
        tipo: Some(tipo.to_owned()),
        fecha_inicio: activity.fecha_inicio,
        fecha_fin: activity.fecha_fin,
        descripcion: activity.descripcion.clone(),
        planb_id: activity.planb_id,
        completa: false,
        pictogramas: activity.pictogramas.clone(),
    })
}

/// Obtiene una actividad concreta de un alumno, incluyendo su estado de compleción.
pub async fn get(
    pool: &SqlitePool,
    student_id: &str,
    activity_id: i64,
) -> Result<ActivityResponse, ActivityDbError> {
    let row = sqlx::query_as::<
        _,
        (
            i64,
            Option<String>,
            String,
            String,
            Option<String>,
            Option<i64>,
            bool,
        ),
    >(
        "SELECT a.idActividad, a.idTipo, a.FechaInicio, a.FechaFin, a.Descripcion, a.idPlan, ca.completa
         FROM Actividad a
         JOIN Alumno_Completa_Actividad ca ON ca.idActividad = a.idActividad
         WHERE ca.idAlum = ? AND a.idActividad = ?",
    )
    .bind(student_id)
    .bind(activity_id)
    .fetch_optional(pool)
    .await?
    .ok_or(ActivityDbError::ActivityNotFound)?;

    let (id, tipo, fecha_inicio, fecha_fin, descripcion, planb_id, completa) = row;
    let pictogramas = obtener_pictogramas(pool, id).await?;

    Ok(ActivityResponse {
        id,
        tipo,
        fecha_inicio: parse_datetime(&fecha_inicio)?,
        fecha_fin: parse_datetime(&fecha_fin)?,
        descripcion,
        planb_id,
        completa,
        pictogramas,
    })
}

/// Obtiene una actividad concreta asociada a una clase.
pub async fn get_for_class(
    pool: &SqlitePool,
    class_id: i64,
    activity_id: i64,
) -> Result<ActivityResponse, ActivityDbError> {
    let row = sqlx::query_as::<
        _,
        (
            i64,
            Option<String>,
            String,
            String,
            Option<String>,
            Option<i64>,
        ),
    >(
        "SELECT a.idActividad, a.idTipo, a.FechaInicio, a.FechaFin, a.Descripcion, a.idPlan
         FROM Actividad a
         JOIN Clase_Tiene_Actividad cta ON cta.idActividad = a.idActividad
         WHERE cta.idClase = ? AND a.idActividad = ?",
    )
    .bind(class_id)
    .bind(activity_id)
    .fetch_optional(pool)
    .await?
    .ok_or(ActivityDbError::ActivityNotFound)?;

    let (id, tipo, fecha_inicio, fecha_fin, descripcion, planb_id) = row;
    let pictogramas = obtener_pictogramas(pool, id).await?;

    Ok(ActivityResponse {
        id,
        tipo,
        fecha_inicio: parse_datetime(&fecha_inicio)?,
        fecha_fin: parse_datetime(&fecha_fin)?,
        descripcion,
        planb_id,
        completa: false,
        pictogramas,
    })
}

/// Actualiza una actividad de un alumno y reemplaza sus pictogramas.
pub async fn update(
    pool: &SqlitePool,
    student_id: &str,
    activity_id: i64,
    activity: &ActivityRequest,
) -> Result<ActivityResponse, ActivityDbError> {
    let current = get(pool, student_id, activity_id).await?;

    let mut transaction = pool.begin().await?;
    if let Some(tipo) = activity.tipo.as_deref() {
        ensure_activity_type_exists(&mut *transaction, tipo).await?;
    }
    if let Some(planb_id) = activity.planb_id {
        ensure_plan_b_exists(&mut *transaction, planb_id).await?;
    }
    update_activity(&mut transaction, activity_id, activity).await?;
    replace_pictogramas(&mut transaction, activity_id, &activity.pictogramas).await?;
    transaction.commit().await?;

    Ok(ActivityResponse {
        id: activity_id,
        tipo: activity.tipo.clone().or(current.tipo),
        fecha_inicio: activity.fecha_inicio,
        fecha_fin: activity.fecha_fin,
        descripcion: activity.descripcion.clone(),
        planb_id: activity.planb_id,
        completa: current.completa,
        pictogramas: activity.pictogramas.clone(),
    })
}

/// Actualiza una actividad de una clase y reemplaza sus pictogramas.
pub async fn update_for_class(
    pool: &SqlitePool,
    class_id: i64,
    activity_id: i64,
    activity: &ActivityRequest,
) -> Result<ActivityResponse, ActivityDbError> {
    let current = get_for_class(pool, class_id, activity_id).await?;

    let mut transaction = pool.begin().await?;
    if let Some(tipo) = activity.tipo.as_deref() {
        ensure_activity_type_exists(&mut *transaction, tipo).await?;
    }
    if let Some(planb_id) = activity.planb_id {
        ensure_plan_b_exists(&mut *transaction, planb_id).await?;
    }
    update_activity(&mut transaction, activity_id, activity).await?;
    replace_pictogramas(&mut transaction, activity_id, &activity.pictogramas).await?;
    transaction.commit().await?;

    Ok(ActivityResponse {
        id: activity_id,
        tipo: activity.tipo.clone().or(current.tipo),
        fecha_inicio: activity.fecha_inicio,
        fecha_fin: activity.fecha_fin,
        descripcion: activity.descripcion.clone(),
        planb_id: activity.planb_id,
        completa: false,
        pictogramas: activity.pictogramas.clone(),
    })
}

/// Marca una actividad de un alumno como completada o pendiente.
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

/// Lista todas las actividades, opcionalmente filtradas por tipo.
pub async fn list_all(
    pool: &SqlitePool,
    activity_type: Option<&str>,
) -> Result<Vec<AdminActivityResponse>, ActivityDbError> {
    let mut query = QueryBuilder::<Sqlite>::new(
        "SELECT a.idActividad, a.idTipo, a.FechaInicio, a.FechaFin, a.Descripcion, a.idPlan
         FROM Actividad a",
    );
    if let Some(activity_type) = activity_type {
        query.push(" WHERE a.idTipo = ");
        query.push_bind(activity_type);
    }
    query.push(" ORDER BY a.FechaInicio, a.idActividad");

    let rows = query
        .build_query_as::<(
            i64,
            Option<String>,
            String,
            String,
            Option<String>,
            Option<i64>,
        )>()
        .fetch_all(pool)
        .await?;
    let ids = rows.iter().map(|row| row.0).collect::<Vec<_>>();
    let mut pictogramas = pictogramas_por_actividad(pool, &ids).await?;

    let mut activities = Vec::with_capacity(rows.len());
    for (id, tipo, fecha_inicio, fecha_fin, descripcion, planb_id) in rows {
        activities.push(AdminActivityResponse {
            id,
            tipo,
            fecha_inicio: parse_datetime(&fecha_inicio)?,
            fecha_fin: parse_datetime(&fecha_fin)?,
            descripcion,
            planb_id,
            pictogramas: pictogramas.remove(&id).unwrap_or_default(),
        });
    }
    Ok(activities)
}

/// Crea una actividad sin asignar a ningún alumno ni clase.
pub async fn create_unassigned(
    pool: &SqlitePool,
    activity: &AdminActivityRequest,
) -> Result<AdminActivityResponse, ActivityDbError> {
    let mut transaction = pool.begin().await?;
    let type_exists: bool =
        sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Tipo_Actividad WHERE idTipo = ?)")
            .bind(&activity.tipo)
            .fetch_one(&mut *transaction)
            .await?;
    if !type_exists {
        return Err(ActivityDbError::ActivityTypeNotFound);
    }
    if let Some(planb_id) = activity.planb_id {
        ensure_plan_b_exists(&mut *transaction, planb_id).await?;
    }

    let id = insert_activity(
        &mut transaction,
        &activity.tipo,
        activity.fecha_inicio,
        activity.fecha_fin,
        activity.descripcion.as_deref(),
        activity.planb_id,
    )
    .await?;
    insertar_pictogramas(&mut transaction, id, &activity.pictogramas).await?;
    transaction.commit().await?;

    Ok(AdminActivityResponse {
        id,
        tipo: Some(activity.tipo.clone()),
        fecha_inicio: activity.fecha_inicio,
        fecha_fin: activity.fecha_fin,
        descripcion: activity.descripcion.clone(),
        planb_id: activity.planb_id,
        pictogramas: activity.pictogramas.clone(),
    })
}

async fn ensure_activity_type_exists(
    executor: impl sqlx::Executor<'_, Database = sqlx::Sqlite>,
    id: &str,
) -> Result<(), ActivityDbError> {
    let exists: bool =
        sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Tipo_Actividad WHERE idTipo = ?)")
            .bind(id)
            .fetch_one(executor)
            .await?;
    if exists {
        Ok(())
    } else {
        Err(ActivityDbError::ActivityTypeNotFound)
    }
}

async fn ensure_plan_b_exists(
    executor: impl sqlx::Executor<'_, Database = sqlx::Sqlite>,
    id: i64,
) -> Result<(), ActivityDbError> {
    let exists: bool = sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM PlanB WHERE idPlan = ?)")
        .bind(id)
        .fetch_one(executor)
        .await?;
    if exists {
        Ok(())
    } else {
        Err(ActivityDbError::PlanBNotFound)
    }
}

fn parse_datetime(value: &str) -> Result<PlainDateTime, ActivityDbError> {
    date_time::from_iso(value).map_err(ActivityDbError::from)
}

async fn insert_activity(
    transaction: &mut sqlx::Transaction<'_, Sqlite>,
    tipo: &str,
    fecha_inicio: PlainDateTime,
    fecha_fin: PlainDateTime,
    descripcion: Option<&str>,
    planb_id: Option<i64>,
) -> Result<i64, ActivityDbError> {
    let result = sqlx::query(
        "INSERT INTO Actividad (idTipo, FechaInicio, FechaFin, Descripcion, idPlan)
         VALUES (?, ?, ?, ?, ?)",
    )
    .bind(tipo)
    .bind(date_time::to_iso(fecha_inicio))
    .bind(date_time::to_iso(fecha_fin))
    .bind(descripcion)
    .bind(planb_id)
    .execute(&mut **transaction)
    .await?;
    Ok(result.last_insert_rowid())
}

async fn update_activity(
    transaction: &mut sqlx::Transaction<'_, Sqlite>,
    activity_id: i64,
    activity: &ActivityRequest,
) -> Result<(), ActivityDbError> {
    sqlx::query(
        "UPDATE Actividad
         SET idTipo = COALESCE(?, idTipo), FechaInicio = ?, FechaFin = ?, Descripcion = ?, idPlan = ?
         WHERE idActividad = ?",
    )
    .bind(activity.tipo.as_deref())
    .bind(date_time::to_iso(activity.fecha_inicio))
    .bind(date_time::to_iso(activity.fecha_fin))
    .bind(&activity.descripcion)
    .bind(activity.planb_id)
    .bind(activity_id)
    .execute(&mut **transaction)
    .await?;
    Ok(())
}

async fn replace_pictogramas(
    transaction: &mut sqlx::Transaction<'_, Sqlite>,
    activity_id: i64,
    pictogramas: &[u32],
) -> Result<(), ActivityDbError> {
    sqlx::query("DELETE FROM Actividad_Tiene_Picto WHERE idActividad = ?")
        .bind(activity_id)
        .execute(&mut **transaction)
        .await?;
    insertar_pictogramas(transaction, activity_id, pictogramas).await
}

async fn insertar_pictogramas(
    transaction: &mut sqlx::Transaction<'_, Sqlite>,
    activity_id: i64,
    pictogramas: &[u32],
) -> Result<(), ActivityDbError> {
    for (orden, id_pict) in pictogramas.iter().enumerate() {
        sqlx::query(
            "INSERT INTO Actividad_Tiene_Picto (idPict, idActividad, Orden) VALUES (?, ?, ?)",
        )
        .bind(*id_pict)
        .bind(activity_id)
        .bind(orden as i64)
        .execute(&mut **transaction)
        .await?;
    }
    Ok(())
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

async fn pictogramas_por_actividad(
    pool: &SqlitePool,
    ids: &[i64],
) -> Result<HashMap<i64, Vec<u32>>, ActivityDbError> {
    if ids.is_empty() {
        return Ok(HashMap::new());
    }

    let mut query = QueryBuilder::<Sqlite>::new(
        "SELECT idActividad, idPict FROM Actividad_Tiene_Picto WHERE idActividad IN (",
    );
    let mut separated = query.separated(", ");
    for id in ids {
        separated.push_bind(id);
    }
    separated.push_unseparated(") ORDER BY idActividad, Orden");

    let rows = query.build_query_as::<(i64, i64)>().fetch_all(pool).await?;
    let mut pictogramas: HashMap<i64, Vec<u32>> = HashMap::new();
    for (activity_id, pict) in rows {
        pictogramas
            .entry(activity_id)
            .or_default()
            .push(pict as u32);
    }
    Ok(pictogramas)
}

/// Elimina la relación de una actividad con un alumno y borra la actividad si ya no queda asociada a nadie.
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

    let has_student_links: bool = sqlx::query_scalar(
        "SELECT EXISTS(
            SELECT 1
            FROM Alumno_Completa_Actividad
            WHERE idActividad = ?
        )",
    )
    .bind(activity_id)
    .fetch_one(&mut *transaction)
    .await?;
    // Al borrar la actividad, las asignaciones a clases y los pictogramas se
    // eliminan en cascada.
    if !has_student_links {
        delete_activity_row(&mut transaction, activity_id).await?;
    }

    transaction.commit().await?;
    Ok(())
}

/// Desasocia una actividad de una clase y la elimina si ya no queda asociada a alumnos ni clases.
pub async fn delete_for_class(
    pool: &SqlitePool,
    class_id: i64,
    activity_id: i64,
) -> Result<(), ActivityDbError> {
    let mut transaction = pool.begin().await?;
    let activity_exists: bool = sqlx::query_scalar(
        "SELECT EXISTS(
            SELECT 1
            FROM Clase_Tiene_Actividad
            WHERE idClase = ? AND idActividad = ?
        )",
    )
    .bind(class_id)
    .bind(activity_id)
    .fetch_one(&mut *transaction)
    .await?;
    if !activity_exists {
        return Err(ActivityDbError::ActivityNotFound);
    }

    sqlx::query("DELETE FROM Clase_Tiene_Actividad WHERE idClase = ? AND idActividad = ?")
        .bind(class_id)
        .bind(activity_id)
        .execute(&mut *transaction)
        .await?;

    let has_class_links: bool = sqlx::query_scalar(
        "SELECT EXISTS(
            SELECT 1
            FROM Clase_Tiene_Actividad
            WHERE idActividad = ?
        )",
    )
    .bind(activity_id)
    .fetch_one(&mut *transaction)
    .await?;
    let has_student_links: bool = sqlx::query_scalar(
        "SELECT EXISTS(
            SELECT 1
            FROM Alumno_Completa_Actividad
            WHERE idActividad = ?
        )",
    )
    .bind(activity_id)
    .fetch_one(&mut *transaction)
    .await?;
    if !has_class_links && !has_student_links {
        delete_activity_row(&mut transaction, activity_id).await?;
    }

    transaction.commit().await?;
    Ok(())
}

async fn delete_activity_row(
    transaction: &mut sqlx::Transaction<'_, Sqlite>,
    activity_id: i64,
) -> Result<(), ActivityDbError> {
    // Las filas de `Actividad_Tiene_Picto`, `Alumno_Completa_Actividad` y
    // `Clase_Tiene_Actividad` se eliminan en cascada.
    sqlx::query("DELETE FROM Actividad WHERE idActividad = ?")
        .bind(activity_id)
        .execute(&mut **transaction)
        .await?;
    Ok(())
}

/// Indica si el alumno tiene asignada alguna actividad de un tipo concreto.
pub async fn student_has_activity_type(
    pool: &SqlitePool,
    student_id: &str,
    activity_type: &str,
) -> sqlx::Result<bool> {
    sqlx::query_scalar(
        "SELECT EXISTS(
            SELECT 1
            FROM Alumno_Completa_Actividad aca
            JOIN Actividad a ON a.idActividad = aca.idActividad
            WHERE aca.idAlum = ? AND a.idTipo = ?
        )",
    )
    .bind(student_id)
    .bind(activity_type)
    .fetch_one(pool)
    .await
}
