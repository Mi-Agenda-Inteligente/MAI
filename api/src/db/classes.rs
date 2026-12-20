//! Repositorio de clases y sus miembros.

use std::collections::HashMap;

use sqlx::{QueryBuilder, Sqlite, SqlitePool};
use thiserror::Error;

use crate::auth::UserRole;

/// Clase almacenada en la base de datos.
#[derive(Debug, Clone)]
pub struct ClassRecord {
    /// Identificador interno de la clase.
    pub id: i64,
    /// Nombre visible de la clase.
    pub nombre: String,
}

/// Miembro de una clase.
#[derive(Debug, Clone)]
pub struct ClassMemberRecord {
    /// Identificador del usuario miembro.
    pub id: String,
    /// Nombre de usuario del miembro.
    pub username: String,
}

/// Errores del repositorio de clases.
#[derive(Debug, Error)]
pub enum ClassDbError {
    /// La clase indicada no existe.
    #[error("clase no encontrada")]
    NotFound,
    /// El usuario indicado no existe.
    #[error("usuario no encontrado")]
    MemberNotFound,
    /// El usuario no tiene el rol necesario para pertenecer a la clase.
    #[error("el usuario no tiene el rol requerido para pertenecer a la clase")]
    WrongMemberRole,
    /// El rol del usuario no puede pertenecer a clases.
    #[error("el usuario no puede pertenecer a clases")]
    UnsupportedRole,
    /// SQLite devolvió un error al ejecutar una consulta.
    #[error("error de base de datos")]
    Database(#[from] sqlx::Error),
}

/// Lista todas las clases o solo aquellas a las que pertenece un profesor.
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

/// Busca una clase por su identificador.
pub async fn get_class(pool: &SqlitePool, id: i64) -> Result<Option<ClassRecord>, ClassDbError> {
    let row =
        sqlx::query_as::<_, (i64, String)>("SELECT idClase, nombre FROM Clase WHERE idClase = ?")
            .bind(id)
            .fetch_optional(pool)
            .await?;

    Ok(row.map(|(id, nombre)| ClassRecord { id, nombre }))
}

/// Comprueba si un profesor pertenece a una clase.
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

/// Comprueba si un alumno pertenece a una clase.
pub async fn student_belongs_to_class(
    pool: &SqlitePool,
    student_id: &str,
    class_id: i64,
) -> Result<bool, ClassDbError> {
    sqlx::query_scalar(
        "SELECT EXISTS(
            SELECT 1 FROM Clase_Tiene_Alumno
            WHERE idClase = ? AND idAlum = ?
        )",
    )
    .bind(class_id)
    .bind(student_id)
    .fetch_one(pool)
    .await
    .map_err(ClassDbError::from)
}

/// Lista los alumnos o profesores de una clase, ordenados por nombre de usuario.
pub async fn class_members(
    pool: &SqlitePool,
    class_id: i64,
    role: UserRole,
) -> Result<Vec<ClassMemberRecord>, ClassDbError> {
    let class_exists: bool =
        sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Clase WHERE idClase = ?)")
            .bind(class_id)
            .fetch_one(pool)
            .await?;
    if !class_exists {
        return Err(ClassDbError::NotFound);
    }

    let rows = match role {
        UserRole::Alumno => {
            sqlx::query_as::<_, (String, String)>(
                "SELECT u.uuid, u.Usuario
             FROM Clase_Tiene_Alumno ca
             JOIN Alumno a ON a.idAlum = ca.idAlum
             JOIN Usuario u ON u.uuid = a.idAlum
             WHERE ca.idClase = ?
             ORDER BY u.Usuario, u.uuid",
            )
            .bind(class_id)
            .fetch_all(pool)
            .await?
        }
        UserRole::Profesor => {
            sqlx::query_as::<_, (String, String)>(
                "SELECT u.uuid, u.Usuario
             FROM Clase_Tiene_Profesor cp
             JOIN Profesor p ON p.idTutor = cp.idProfesor
             JOIN Usuario u ON u.uuid = p.idTutor
             WHERE cp.idClase = ?
             ORDER BY u.Usuario, u.uuid",
            )
            .bind(class_id)
            .fetch_all(pool)
            .await?
        }
        UserRole::Admin | UserRole::Familiar => return Err(ClassDbError::UnsupportedRole),
    };

    Ok(rows
        .into_iter()
        .map(|(id, username)| ClassMemberRecord { id, username })
        .collect())
}

/// Añade varios alumnos o profesores a una clase de forma atómica.
pub async fn add_members_to_class(
    pool: &SqlitePool,
    class_id: i64,
    role: UserRole,
    member_ids: &[String],
) -> Result<(), ClassDbError> {
    let (membership_table, member_column, role_table, role_column) = match role {
        UserRole::Alumno => ("Clase_Tiene_Alumno", "idAlum", "Alumno", "idAlum"),
        UserRole::Profesor => ("Clase_Tiene_Profesor", "idProfesor", "Profesor", "idTutor"),
        UserRole::Admin | UserRole::Familiar => return Err(ClassDbError::UnsupportedRole),
    };

    let mut transaction = pool.begin().await?;
    ensure_class_exists(&mut transaction, class_id).await?;
    validate_class_members(&mut transaction, member_ids, role_table, role_column).await?;

    for member_id in member_ids {
        sqlx::query(&format!(
            "INSERT OR IGNORE INTO {membership_table} (idClase, {member_column}) VALUES (?, ?)"
        ))
        .bind(class_id)
        .bind(member_id)
        .execute(&mut *transaction)
        .await?;
    }
    transaction.commit().await?;
    Ok(())
}

/// Elimina varios alumnos o profesores de una clase de forma atómica.
pub async fn remove_members_from_class(
    pool: &SqlitePool,
    class_id: i64,
    role: UserRole,
    member_ids: &[String],
) -> Result<(), ClassDbError> {
    let (membership_table, member_column, role_table, role_column) = match role {
        UserRole::Alumno => ("Clase_Tiene_Alumno", "idAlum", "Alumno", "idAlum"),
        UserRole::Profesor => ("Clase_Tiene_Profesor", "idProfesor", "Profesor", "idTutor"),
        UserRole::Admin | UserRole::Familiar => return Err(ClassDbError::UnsupportedRole),
    };

    let mut transaction = pool.begin().await?;
    ensure_class_exists(&mut transaction, class_id).await?;
    validate_class_members(&mut transaction, member_ids, role_table, role_column).await?;

    for member_id in member_ids {
        sqlx::query(&format!(
            "DELETE FROM {membership_table} WHERE idClase = ? AND {member_column} = ?"
        ))
        .bind(class_id)
        .bind(member_id)
        .execute(&mut *transaction)
        .await?;
    }
    transaction.commit().await?;
    Ok(())
}

async fn ensure_class_exists(
    transaction: &mut sqlx::Transaction<'_, Sqlite>,
    class_id: i64,
) -> Result<(), ClassDbError> {
    let exists: bool = sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Clase WHERE idClase = ?)")
        .bind(class_id)
        .fetch_one(&mut **transaction)
        .await?;
    if !exists {
        return Err(ClassDbError::NotFound);
    }
    Ok(())
}

async fn validate_class_members(
    transaction: &mut sqlx::Transaction<'_, Sqlite>,
    member_ids: &[String],
    role_table: &str,
    role_column: &str,
) -> Result<(), ClassDbError> {
    for member_id in member_ids {
        let user_exists: bool =
            sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Usuario WHERE uuid = ?)")
                .bind(member_id)
                .fetch_one(&mut **transaction)
                .await?;
        if !user_exists {
            return Err(ClassDbError::MemberNotFound);
        }

        let has_role: bool = sqlx::query_scalar(&format!(
            "SELECT EXISTS(SELECT 1 FROM {role_table} WHERE {role_column} = ?)"
        ))
        .bind(member_id)
        .fetch_one(&mut **transaction)
        .await?;
        if !has_role {
            return Err(ClassDbError::WrongMemberRole);
        }
    }
    Ok(())
}

/// Devuelve los nombres de las clases a las que pertenece un usuario.
pub async fn classes_for_user(
    pool: &SqlitePool,
    user_id: &str,
) -> Result<Vec<String>, ClassDbError> {
    let mut classes = classes_for_users(pool, &[user_id.to_owned()]).await?;
    Ok(classes.remove(user_id).unwrap_or_default())
}

/// Devuelve los nombres de las clases de varios usuarios agrupados por identificador.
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

/// Añade un usuario a una clase si esta existe y el rol es compatible.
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

/// Añade un usuario a varias clases de forma atómica.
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

/// Elimina un usuario de una clase si esta existe y el rol es compatible.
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

/// Elimina a un usuario de todas las clases a las que pertenece.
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

/// Crea una clase con el nombre indicado y devuelve su identificador.
pub async fn create_class(pool: &SqlitePool, nombre: &str) -> Result<i64, ClassDbError> {
    let result = sqlx::query("INSERT INTO Clase (nombre) VALUES (?)")
        .bind(nombre)
        .execute(pool)
        .await?;
    Ok(result.last_insert_rowid())
}

/// Cambia el nombre de una clase o devuelve `NotFound` si no existe.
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

/// Elimina una clase y sus asociaciones de alumnos y profesores.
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
