use sqlx::SqlitePool;
use thiserror::Error;

#[derive(Debug, Clone)]
pub struct ClassRecord {
    pub id: i64,
    pub nombre: String,
}

#[derive(Debug, Error)]
pub enum ClassDbError {
    #[error("clase no encontrada")]
    NotFound,
    #[error("error de base de datos")]
    Database(#[from] sqlx::Error),
}

pub async fn list_classes(
    pool: &SqlitePool,
    professor_id: Option<&str>,
) -> Result<Vec<ClassRecord>, ClassDbError> {
    let rows = if let Some(professor_id) = professor_id {
        sqlx::query_as::<_, (i64, String)>(
            "SELECT c.idClase, c.nombre
             FROM Clase c
             JOIN Clase_Tiene_Profesor cp ON cp.idClase = c.idClase
             WHERE cp.idProfesor = ?
             ORDER BY c.nombre, c.idClase",
        )
        .bind(professor_id)
        .fetch_all(pool)
        .await?
    } else {
        sqlx::query_as::<_, (i64, String)>(
            "SELECT idClase, nombre FROM Clase ORDER BY nombre, idClase",
        )
        .fetch_all(pool)
        .await?
    };

    Ok(rows
        .into_iter()
        .map(|(id, nombre)| ClassRecord { id, nombre })
        .collect())
}

pub async fn get_class(pool: &SqlitePool, id: i64) -> Result<Option<ClassRecord>, ClassDbError> {
    let row =
        sqlx::query_as::<_, (i64, String)>("SELECT idClase, nombre FROM Clase WHERE idClase = ?")
            .bind(id)
            .fetch_optional(pool)
            .await?;

    Ok(row.map(|(id, nombre)| ClassRecord { id, nombre }))
}

pub async fn professor_belongs_to_class(
    pool: &SqlitePool,
    professor_id: &str,
    class_id: i64,
) -> Result<bool, ClassDbError> {
    sqlx::query_scalar(
        "SELECT EXISTS(
            SELECT 1 FROM Clase_Tiene_Profesor
            WHERE idClase = ? AND idProfesor = ?
        )",
    )
    .bind(class_id)
    .bind(professor_id)
    .fetch_one(pool)
    .await
    .map_err(ClassDbError::from)
}

pub async fn create_class(pool: &SqlitePool, nombre: &str) -> Result<i64, ClassDbError> {
    let result = sqlx::query("INSERT INTO Clase (nombre) VALUES (?)")
        .bind(nombre)
        .execute(pool)
        .await?;
    Ok(result.last_insert_rowid())
}

pub async fn rename_class(pool: &SqlitePool, id: i64, nombre: &str) -> Result<(), ClassDbError> {
    let result = sqlx::query("UPDATE Clase SET nombre = ? WHERE idClase = ?")
        .bind(nombre)
        .bind(id)
        .execute(pool)
        .await?;
    if result.rows_affected() == 0 {
        return Err(ClassDbError::NotFound);
    }
    Ok(())
}

pub async fn delete_class(pool: &SqlitePool, id: i64) -> Result<(), ClassDbError> {
    let mut transaction = pool.begin().await?;
    let exists: bool = sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Clase WHERE idClase = ?)")
        .bind(id)
        .fetch_one(&mut *transaction)
        .await?;
    if !exists {
        return Err(ClassDbError::NotFound);
    }

    sqlx::query("DELETE FROM Clase WHERE idClase = ?")
        .bind(id)
        .execute(&mut *transaction)
        .await?;

    transaction.commit().await?;
    Ok(())
}
