//! Repositorio de menús de comedor asignados a alumnos.

use sqlx::SqlitePool;
use thiserror::Error;

pub mod types;

/// Alumno junto con su menú asignado (si tiene) y su alias.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct StudentMenuRecord {
    /// Identificador del alumno.
    pub id_alum: String,
    /// Identificador del tipo de menú asignado, si tiene uno.
    pub id_menu: Option<String>,
    /// Alias del alumno o su nombre de usuario si no tiene alias.
    pub alias: String,
}

/// Errores del repositorio de menús de comedor.
#[derive(Debug, Error)]
pub enum StudentMenuDbError {
    /// El alumno indicado no existe.
    #[error("alumno no encontrado")]
    StudentNotFound,
    /// El tipo de menú indicado no existe.
    #[error("tipo de menú no encontrado")]
    MenuTypeNotFound,
    /// SQLite devolvió un error al ejecutar una consulta.
    #[error("error de base de datos")]
    Database(#[from] sqlx::Error),
}

/// Lista alumnos con su menú asignado y su alias, opcionalmente filtrados por
/// clase.
///
/// Si un alumno no tiene menú asignado, `id_menu` es `None`. Si el alumno no
/// tiene alias, se usa su nombre de usuario.
pub async fn list_student_menus(
    pool: &SqlitePool,
    class_id: Option<i64>,
) -> sqlx::Result<Vec<StudentMenuRecord>> {
    let rows = if let Some(class_id) = class_id {
        sqlx::query_as::<_, (String, Option<String>, String)>(
            "SELECT a.idAlum, am.idMenu,
                    COALESCE(NULLIF(a.alias, ''), u.Usuario)
             FROM Clase_Tiene_Alumno ca
             JOIN Alumno a ON a.idAlum = ca.idAlum
             JOIN Usuario u ON u.uuid = a.idAlum
             LEFT JOIN Alumno_Menu am ON am.idAlum = a.idAlum
             WHERE ca.idClase = ?
             ORDER BY a.idAlum",
        )
        .bind(class_id)
        .fetch_all(pool)
        .await?
    } else {
        sqlx::query_as::<_, (String, Option<String>, String)>(
            "SELECT a.idAlum, am.idMenu,
                    COALESCE(NULLIF(a.alias, ''), u.Usuario)
             FROM Alumno a
             JOIN Usuario u ON u.uuid = a.idAlum
             LEFT JOIN Alumno_Menu am ON am.idAlum = a.idAlum
             ORDER BY a.idAlum",
        )
        .fetch_all(pool)
        .await?
    };

    Ok(rows
        .into_iter()
        .map(|(id_alum, id_menu, alias)| StudentMenuRecord {
            id_alum,
            id_menu,
            alias,
        })
        .collect())
}

/// Asigna o actualiza el tipo de menú de un alumno.
pub async fn assign_student_menu(
    pool: &SqlitePool,
    student_id: &str,
    menu_id: &str,
) -> Result<(), StudentMenuDbError> {
    let mut transaction = pool.begin().await?;
    let student_exists: bool =
        sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Alumno WHERE idAlum = ?)")
            .bind(student_id)
            .fetch_one(&mut *transaction)
            .await?;
    if !student_exists {
        return Err(StudentMenuDbError::StudentNotFound);
    }
    let menu_type_exists: bool =
        sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Tipo_Menu WHERE idMenu = ?)")
            .bind(menu_id)
            .fetch_one(&mut *transaction)
            .await?;
    if !menu_type_exists {
        return Err(StudentMenuDbError::MenuTypeNotFound);
    }

    sqlx::query(
        "INSERT INTO Alumno_Menu (idAlum, idMenu) VALUES (?, ?)
         ON CONFLICT(idAlum) DO UPDATE SET idMenu = excluded.idMenu",
    )
    .bind(student_id)
    .bind(menu_id)
    .execute(&mut *transaction)
    .await?;

    transaction.commit().await?;
    Ok(())
}
