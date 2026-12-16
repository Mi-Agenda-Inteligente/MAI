use sqlx::SqlitePool;
use thiserror::Error;

/// Alumno junto con su menú asignado (si tiene) y su alias.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct StudentMenuRecord {
    pub id_alum: String,
    pub id_menu: Option<String>,
    pub alias: String,
}

#[derive(Debug, Error)]
pub enum StudentMenuDbError {
    #[error("alumno no encontrado")]
    StudentNotFound,
    #[error("tipo de menú no encontrado")]
    MenuTypeNotFound,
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

/// Indica si el alumno tiene asignada alguna actividad de tipo `comedor`.
pub async fn student_has_comedor_activity(
    pool: &SqlitePool,
    student_id: &str,
) -> sqlx::Result<bool> {
    sqlx::query_scalar(
        "SELECT EXISTS(
            SELECT 1
            FROM Alumno_Completa_Actividad aca
            JOIN Actividad a ON a.idActividad = aca.idActividad
            WHERE aca.idAlum = ? AND a.idTipo = 'comedor'
        )",
    )
    .bind(student_id)
    .fetch_one(pool)
    .await
}
