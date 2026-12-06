use std::collections::HashMap;

use sqlx::{QueryBuilder, Sqlite, SqlitePool};
use thiserror::Error;

use crate::auth::UserRole;

#[derive(Debug, Clone)]
pub struct ClassRecord {
    pub id: i64,
    pub nombre: String,
}

#[derive(Debug, Error)]
pub enum ClassDbError {
    #[error("clase no encontrada")]
    NotFound,
    #[error("el usuario no puede pertenecer a clases")]
    UnsupportedRole,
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

pub async fn classes_for_user(
    pool: &SqlitePool,
    user_id: &str,
) -> Result<Vec<String>, ClassDbError> {
    let rows = sqlx::query_as::<_, (String,)>(
        "SELECT c.nombre
         FROM Clase c
         JOIN (
             SELECT idClase, idAlum AS user_id FROM Clase_Tiene_Alumno
             UNION ALL
             SELECT idClase, idProfesor AS user_id FROM Clase_Tiene_Profesor
         ) memberships ON memberships.idClase = c.idClase
         WHERE memberships.user_id = ?
         ORDER BY c.nombre, c.idClase",
    )
    .bind(user_id)
    .fetch_all(pool)
    .await?;
    Ok(rows.into_iter().map(|(nombre,)| nombre).collect())
}

pub async fn classes_for_users(
    pool: &SqlitePool,
    user_ids: &[String],
) -> Result<HashMap<String, Vec<String>>, ClassDbError> {
    if user_ids.is_empty() {
        return Ok(HashMap::new());
    }

    let mut query = QueryBuilder::<Sqlite>::new(
        "SELECT memberships.user_id, c.nombre
         FROM Clase c
         JOIN (
             SELECT idClase, idAlum AS user_id FROM Clase_Tiene_Alumno
             UNION ALL
             SELECT idClase, idProfesor AS user_id FROM Clase_Tiene_Profesor
         ) memberships ON memberships.idClase = c.idClase
         WHERE memberships.user_id IN (",
    );
    let mut separated = query.separated(", ");
    for user_id in user_ids {
        separated.push_bind(user_id);
    }
    separated.push_unseparated(") ORDER BY memberships.user_id, c.nombre, c.idClase");

    let rows = query
        .build_query_as::<(String, String)>()
        .fetch_all(pool)
        .await?;
    let mut classes: HashMap<String, Vec<String>> = HashMap::new();
    for (user_id, nombre) in rows {
        classes.entry(user_id).or_default().push(nombre);
    }
    Ok(classes)
}

pub async fn add_user_to_class(
    pool: &SqlitePool,
    user_id: &str,
    role: UserRole,
    class_id: i64,
) -> Result<(), ClassDbError> {
    let (table, user_column) = match role {
        UserRole::Alumno => ("Clase_Tiene_Alumno", "idAlum"),
        UserRole::Profesor => ("Clase_Tiene_Profesor", "idProfesor"),
        UserRole::Admin | UserRole::Familiar => return Err(ClassDbError::UnsupportedRole),
    };
    let class_exists: bool =
        sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Clase WHERE idClase = ?)")
            .bind(class_id)
            .fetch_one(pool)
            .await?;
    if !class_exists {
        return Err(ClassDbError::NotFound);
    }

    sqlx::query(&format!(
        "INSERT OR IGNORE INTO {table} (idClase, {user_column}) VALUES (?, ?)"
    ))
    .bind(class_id)
    .bind(user_id)
    .execute(pool)
    .await?;
    Ok(())
}

pub async fn add_user_to_classes(
    pool: &SqlitePool,
    user_id: &str,
    role: UserRole,
    class_ids: &[i64],
) -> Result<(), ClassDbError> {
    let (table, user_column) = match role {
        UserRole::Alumno => ("Clase_Tiene_Alumno", "idAlum"),
        UserRole::Profesor => ("Clase_Tiene_Profesor", "idProfesor"),
        UserRole::Admin | UserRole::Familiar => return Err(ClassDbError::UnsupportedRole),
    };

    let mut transaction = pool.begin().await?;
    for class_id in class_ids {
        let class_exists: bool =
            sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Clase WHERE idClase = ?)")
                .bind(class_id)
                .fetch_one(&mut *transaction)
                .await?;
        if !class_exists {
            return Err(ClassDbError::NotFound);
        }
    }

    for class_id in class_ids {
        sqlx::query(&format!(
            "INSERT OR IGNORE INTO {table} (idClase, {user_column}) VALUES (?, ?)"
        ))
        .bind(class_id)
        .bind(user_id)
        .execute(&mut *transaction)
        .await?;
    }
    transaction.commit().await?;
    Ok(())
}

pub async fn remove_user_from_class(
    pool: &SqlitePool,
    user_id: &str,
    role: UserRole,
    class_id: i64,
) -> Result<(), ClassDbError> {
    let (table, user_column) = match role {
        UserRole::Alumno => ("Clase_Tiene_Alumno", "idAlum"),
        UserRole::Profesor => ("Clase_Tiene_Profesor", "idProfesor"),
        UserRole::Admin | UserRole::Familiar => return Err(ClassDbError::UnsupportedRole),
    };
    let class_exists: bool =
        sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Clase WHERE idClase = ?)")
            .bind(class_id)
            .fetch_one(pool)
            .await?;
    if !class_exists {
        return Err(ClassDbError::NotFound);
    }

    sqlx::query(&format!(
        "DELETE FROM {table} WHERE idClase = ? AND {user_column} = ?"
    ))
    .bind(class_id)
    .bind(user_id)
    .execute(pool)
    .await?;
    Ok(())
}

pub async fn remove_user_from_all_classes(
    pool: &SqlitePool,
    user_id: &str,
    role: UserRole,
) -> Result<(), ClassDbError> {
    let (table, user_column) = match role {
        UserRole::Alumno => ("Clase_Tiene_Alumno", "idAlum"),
        UserRole::Profesor => ("Clase_Tiene_Profesor", "idProfesor"),
        UserRole::Admin | UserRole::Familiar => return Err(ClassDbError::UnsupportedRole),
    };

    sqlx::query(&format!("DELETE FROM {table} WHERE {user_column} = ?"))
        .bind(user_id)
        .execute(pool)
        .await?;
    Ok(())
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
