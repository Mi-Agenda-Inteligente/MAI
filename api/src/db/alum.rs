//! Repositorio de alumnos, tutorías y opciones de accesibilidad.

use sqlx::SqlitePool;
use thiserror::Error;

use super::users::UserRecord;
use crate::alum::dto::OpcionesAccesibilidad;
use crate::auth::UserRole;

/// Errores del repositorio de alumnos, tutores y opciones.
#[derive(Debug, Error)]
pub enum AlumDbError {
    /// SQLite devolvió un error al ejecutar una consulta.
    #[error("error de base de datos")]
    Database(#[from] sqlx::Error),
    /// Falló una operación auxiliar del repositorio de clases.
    #[error(transparent)]
    Classes(#[from] super::classes::ClassDbError),
    /// El tutor indicado no existe.
    #[error("el tutor no existe")]
    TutorNotFound,
    /// El alumno indicado no existe.
    #[error("el alumno no existe")]
    StudentNotFound,
    /// El usuario tiene un rol que no está contemplado.
    #[error("rol desconocido para el usuario {user_id}")]
    UnknownRole {
        /// Identificador del usuario con rol desconocido.
        user_id: String,
    },
}

/// Lista los alumnos asignados a un tutor, ordenados por nombre de usuario.
pub async fn get_students(
    pool: &SqlitePool,
    tutor_id: &str,
) -> Result<Vec<UserRecord>, AlumDbError> {
    let rows = sqlx::query_as::<_, (String, String)>(
        "SELECT u.uuid, u.Usuario
         FROM Tutoria t
         JOIN Alumno a ON a.idAlum = t.idAlum
         JOIN Usuario u ON u.uuid = a.idAlum
         WHERE t.idTutor = ?
         ORDER BY u.Usuario",
    )
    .bind(tutor_id)
    .fetch_all(pool)
    .await?;

    let student_ids = rows.iter().map(|(id, _)| id.clone()).collect::<Vec<_>>();
    let classes = super::classes::classes_for_users(pool, &student_ids).await?;
    rows.into_iter()
        .map(|(id, username)| {
            let student_classes = classes.get(&id).cloned().unwrap_or_default();
            Ok(UserRecord {
                id,
                username,
                role: UserRole::Alumno,
                classes: student_classes,
            })
        })
        .collect()
}

/// Asigna un alumno a un tutor de forma idempotente.
pub async fn assign_student(
    pool: &SqlitePool,
    tutor_id: &str,
    student_id: &str,
) -> Result<(), AlumDbError> {
    let tutor_exists: bool =
        sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Tutor WHERE idTutor = ?)")
            .bind(tutor_id)
            .fetch_one(pool)
            .await?;
    if !tutor_exists {
        return Err(AlumDbError::TutorNotFound);
    }

    let student_exists: bool =
        sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Alumno WHERE idAlum = ?)")
            .bind(student_id)
            .fetch_one(pool)
            .await?;
    if !student_exists {
        return Err(AlumDbError::StudentNotFound);
    }

    sqlx::query("INSERT OR IGNORE INTO Tutoria (idTutor, idAlum) VALUES (?, ?)")
        .bind(tutor_id)
        .bind(student_id)
        .execute(pool)
        .await?;
    Ok(())
}

/// Comprueba si un tutor tiene asignado a un alumno.
pub async fn is_tutor_of(
    pool: &SqlitePool,
    tutor_id: &str,
    student_id: &str,
) -> Result<bool, AlumDbError> {
    Ok(sqlx::query_scalar(
        "SELECT EXISTS(
            SELECT 1 FROM Tutoria
            WHERE idTutor = ? AND idAlum = ?
        )",
    )
    .bind(tutor_id)
    .bind(student_id)
    .fetch_one(pool)
    .await?)
}

/// Indica si un alumno tiene activada la opción de independencia.
pub async fn has_independence(pool: &SqlitePool, student_id: &str) -> Result<bool, AlumDbError> {
    let student_exists: bool =
        sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Alumno WHERE idAlum = ?)")
            .bind(student_id)
            .fetch_one(pool)
            .await?;
    if !student_exists {
        return Err(AlumDbError::StudentNotFound);
    }

    let independencia: Option<bool> = sqlx::query_scalar(
        "SELECT oa.independencia
         FROM Alumno_Tiene_Opciones_Accesibilidad atoa
         JOIN Opciones_Accesibilidad oa ON oa.idAcc = atoa.idAcc
         WHERE atoa.idAlum = ?",
    )
    .bind(student_id)
    .fetch_optional(pool)
    .await?;

    Ok(independencia.unwrap_or(false))
}

/// Obtiene las opciones de accesibilidad de un alumno, si tiene.
pub async fn get_accessibility_options(
    pool: &SqlitePool,
    student_id: &str,
) -> Result<Option<OpcionesAccesibilidad>, AlumDbError> {
    let student_exists: bool =
        sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Alumno WHERE idAlum = ?)")
            .bind(student_id)
            .fetch_one(pool)
            .await?;
    if !student_exists {
        return Err(AlumDbError::StudentNotFound);
    }

    let options = sqlx::query_as::<
        _,
        (
            Option<bool>,
            Option<bool>,
            Option<bool>,
            Option<bool>,
            Option<bool>,
            Option<bool>,
        ),
    >(
        "SELECT o.independencia, o.menos_estimulos, o.alumno_pictogramas,
                o.alumno_texto, o.contraste_alto, o.transiciones_lentas
         FROM Alumno_Tiene_Opciones_Accesibilidad a
         JOIN Opciones_Accesibilidad o ON o.idAcc = a.idAcc
         WHERE a.idAlum = ?",
    )
    .bind(student_id)
    .fetch_optional(pool)
    .await?;

    Ok(options.map(
        |(
            independencia,
            menos_estimulos,
            alumno_pictogramas,
            alumno_texto,
            contraste_alto,
            transiciones_lentas,
        )| {
            let defaults = OpcionesAccesibilidad::default();
            OpcionesAccesibilidad {
                independencia: independencia.unwrap_or(defaults.independencia),
                menos_estimulos: menos_estimulos.unwrap_or(defaults.menos_estimulos),
                alumno_pictogramas: alumno_pictogramas.unwrap_or(defaults.alumno_pictogramas),
                alumno_texto: alumno_texto.unwrap_or(defaults.alumno_texto),
                contraste_alto: contraste_alto.unwrap_or(defaults.contraste_alto),
                transiciones_lentas: transiciones_lentas.unwrap_or(defaults.transiciones_lentas),
            }
        },
    ))
}

/// Crea o actualiza las opciones de accesibilidad de un alumno.
pub async fn set_accessibility_options(
    pool: &SqlitePool,
    student_id: &str,
    options: OpcionesAccesibilidad,
) -> Result<(), AlumDbError> {
    let student_exists: bool =
        sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Alumno WHERE idAlum = ?)")
            .bind(student_id)
            .fetch_one(pool)
            .await?;
    if !student_exists {
        return Err(AlumDbError::StudentNotFound);
    }

    let mut transaction = pool.begin().await?;
    let existing_id_acc: Option<i64> = sqlx::query_scalar(
        "SELECT idAcc FROM Alumno_Tiene_Opciones_Accesibilidad WHERE idAlum = ?",
    )
    .bind(student_id)
    .fetch_optional(&mut *transaction)
    .await?;

    if let Some(id_acc) = existing_id_acc {
        sqlx::query(
            "UPDATE Opciones_Accesibilidad
             SET independencia = ?, menos_estimulos = ?, alumno_pictogramas = ?,
                 alumno_texto = ?, contraste_alto = ?, transiciones_lentas = ?
             WHERE idAcc = ?",
        )
        .bind(options.independencia)
        .bind(options.menos_estimulos)
        .bind(options.alumno_pictogramas)
        .bind(options.alumno_texto)
        .bind(options.contraste_alto)
        .bind(options.transiciones_lentas)
        .bind(id_acc)
        .execute(&mut *transaction)
        .await?;
    } else {
        let res = sqlx::query(
            "INSERT INTO Opciones_Accesibilidad
             (independencia, menos_estimulos, alumno_pictogramas, alumno_texto,
              contraste_alto, transiciones_lentas)
             VALUES (?, ?, ?, ?, ?, ?)",
        )
        .bind(options.independencia)
        .bind(options.menos_estimulos)
        .bind(options.alumno_pictogramas)
        .bind(options.alumno_texto)
        .bind(options.contraste_alto)
        .bind(options.transiciones_lentas)
        .execute(&mut *transaction)
        .await?;
        let id_acc = res.last_insert_rowid();
        sqlx::query(
            "INSERT INTO Alumno_Tiene_Opciones_Accesibilidad (idAlum, idAcc) VALUES (?, ?)",
        )
        .bind(student_id)
        .bind(id_acc)
        .execute(&mut *transaction)
        .await?;
    }

    transaction.commit().await?;
    Ok(())
}
