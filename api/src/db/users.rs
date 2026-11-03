use sqlx::{QueryBuilder, Sqlite, SqlitePool};
use thiserror::Error;
use uuid::Uuid;

use crate::auth::UserRole;

/// Usuario con los datos que necesita la administración.
#[derive(Debug)]
pub struct UserRecord {
    pub id: String,
    pub username: String,
    pub role: UserRole,
    pub class: Option<String>,
}

#[derive(Debug)]
pub struct UserDetailRecord {
    pub id: String,
    pub username: String,
    pub role: UserRole,
    pub foto: Option<Vec<u8>>,
    pub class: Option<String>,
}

#[derive(Debug, Error)]
pub enum AdminDbError {
    #[error("error de base de datos")]
    Database(#[from] sqlx::Error),
    #[error("el alumno necesita una clase")]
    StudentNeedsClass,
    #[error("rol desconocido para el usuario {user_id}")]
    UnknownRole { user_id: String },
}

#[derive(Debug, Error)]
pub enum UpdateRoleError {
    #[error("no se puede eliminar el último administrador")]
    LastAdministrator,
    #[error("el alumno necesita una clase")]
    StudentNeedsClass,
    #[error("usuario no encontrado")]
    UserNotFound,
    #[error(transparent)]
    Database(#[from] sqlx::Error),
}

pub async fn create_user(
    pool: &SqlitePool,
    username: &str,
    password_hash: &str,
    encrypted_photo: Option<Vec<u8>>,
    role: UserRole,
    class: Option<&str>,
) -> std::result::Result<(), AdminDbError> {
    let user_id = Uuid::new_v4().to_string();
    let mut transaction = pool.begin().await?;
    sqlx::query("INSERT INTO Usuario (uuid, foto, Usuario, Contrasena) VALUES (?, ?, ?, ?)")
        .bind(&user_id)
        .bind(encrypted_photo)
        .bind(username)
        .bind(password_hash)
        .execute(&mut *transaction)
        .await?;

    match role {
        UserRole::Alumno => {
            let class = class.ok_or(AdminDbError::StudentNeedsClass)?;
            sqlx::query("INSERT INTO Alumno (idAlum, Usuario) VALUES (?, ?)")
                .bind(&user_id)
                .bind(username)
                .execute(&mut *transaction)
                .await?;
            sqlx::query("INSERT INTO Clase_Tiene_Alumno (idClase, idAlum) VALUES (?, ?)")
                .bind(class)
                .bind(&user_id)
                .execute(&mut *transaction)
                .await?;
        }
        UserRole::Admin | UserRole::Profesor | UserRole::Familiar => {
            sqlx::query("INSERT INTO Tutor (idTutor, Usuario) VALUES (?, ?)")
                .bind(&user_id)
                .bind(username)
                .execute(&mut *transaction)
                .await?;

            match role {
                UserRole::Admin => {
                    sqlx::query("INSERT INTO Administrador (idTutor) VALUES (?)")
                        .bind(&user_id)
                        .execute(&mut *transaction)
                        .await?;
                }
                UserRole::Profesor => {
                    sqlx::query("INSERT INTO Profesor (idTutor) VALUES (?)")
                        .bind(&user_id)
                        .execute(&mut *transaction)
                        .await?;
                    if let Some(class) = class {
                        sqlx::query(
                            "INSERT INTO Clase_Tiene_Profesor (idClase, idProfesor) VALUES (?, ?)",
                        )
                        .bind(class)
                        .bind(&user_id)
                        .execute(&mut *transaction)
                        .await?;
                    }
                }
                UserRole::Familiar => {
                    sqlx::query("INSERT INTO Familiar (idTutor) VALUES (?)")
                        .bind(&user_id)
                        .execute(&mut *transaction)
                        .await?;
                }
                UserRole::Alumno => unreachable!(),
            }
        }
    }

    transaction.commit().await?;
    Ok(())
}

/// Obtiene todos los usuarios y su información de perfil administrativa.
pub async fn get_users(
    pool: &SqlitePool,
    username: Option<&str>,
    role: Option<UserRole>,
) -> std::result::Result<Vec<UserRecord>, AdminDbError> {
    let username_filter = username.map(|value| format!("%{value}%"));
    let role_filter = role.map(|role| match role {
        UserRole::Admin => "Admin",
        UserRole::Profesor => "Profesor",
        UserRole::Familiar => "Familiar",
        UserRole::Alumno => "Alumno",
    });
    let mut query = QueryBuilder::<Sqlite>::new(
        "SELECT
        u.uuid,
        u.Usuario,
        CASE
                WHEN ad.idTutor IS NOT NULL THEN 'Admin'
                WHEN p.idTutor IS NOT NULL THEN 'Profesor'
                WHEN f.idTutor IS NOT NULL THEN 'Familiar'
                WHEN al.idAlum IS NOT NULL THEN 'Alumno'
                ELSE NULL
            END,
            CASE
                WHEN al.idAlum IS NOT NULL THEN (
                    SELECT c.nombre FROM Clase c
                    JOIN Clase_Tiene_Alumno ca ON ca.idClase = c.idClase
                    WHERE ca.idAlum = al.idAlum
                )
                WHEN p.idTutor IS NOT NULL THEN (
                    SELECT c.nombre FROM Clase c
                    JOIN Clase_Tiene_Profesor cp ON cp.idClase = c.idClase
                    WHERE cp.idProfesor = p.idTutor
                )
            END
         FROM Usuario u
         LEFT JOIN Alumno al ON al.idAlum = u.uuid
         LEFT JOIN Profesor p ON p.idTutor = u.uuid
         LEFT JOIN Familiar f ON f.idTutor = u.uuid
         LEFT JOIN Administrador ad ON ad.idTutor = u.uuid",
    );
    query.push(" WHERE 1 = 1");
    if let Some(username_filter) = username_filter {
        query
            .push(" AND u.Usuario LIKE ")
            .push_bind(username_filter);
    }
    if let Some(role_filter) = role_filter {
        query
            .push(
                " AND CASE
                    WHEN ad.idTutor IS NOT NULL THEN 'Admin'
                    WHEN p.idTutor IS NOT NULL THEN 'Profesor'
                    WHEN f.idTutor IS NOT NULL THEN 'Familiar'
                    WHEN al.idAlum IS NOT NULL THEN 'Alumno'
                    ELSE NULL
                END = ",
            )
            .push_bind(role_filter);
    }
    query.push(" ORDER BY u.Usuario");
    let rows = query
        .build_query_as::<(String, String, Option<String>, Option<String>)>()
        .fetch_all(pool)
        .await?;

    rows.into_iter()
        .map(|(id, username, role, class)| {
            let role = match role.as_deref() {
                Some("Admin") => UserRole::Admin,
                Some("Profesor") => UserRole::Profesor,
                Some("Familiar") => UserRole::Familiar,
                Some("Alumno") => UserRole::Alumno,
                None | Some(_) => {
                    return Err(AdminDbError::UnknownRole { user_id: id });
                }
            };
            Ok(UserRecord {
                id,
                username,
                role,
                class,
            })
        })
        .collect()
}

pub async fn get_user(
    pool: &SqlitePool,
    id: &str,
) -> std::result::Result<Option<UserDetailRecord>, AdminDbError> {
    let row = sqlx::query_as::<
        _,
        (
            String,
            String,
            Option<Vec<u8>>,
            Option<String>,
            Option<String>,
        ),
    >(
        "SELECT
            u.uuid,
            u.Usuario,
            u.foto,
            CASE
                WHEN ad.idTutor IS NOT NULL THEN 'Admin'
                WHEN p.idTutor IS NOT NULL THEN 'Profesor'
                WHEN f.idTutor IS NOT NULL THEN 'Familiar'
                WHEN al.idAlum IS NOT NULL THEN 'Alumno'
                ELSE NULL
            END,
            CASE
                WHEN al.idAlum IS NOT NULL THEN (
                    SELECT c.nombre FROM Clase c
                    JOIN Clase_Tiene_Alumno ca ON ca.idClase = c.idClase
                    WHERE ca.idAlum = al.idAlum
                )
                WHEN p.idTutor IS NOT NULL THEN (
                    SELECT c.nombre FROM Clase c
                    JOIN Clase_Tiene_Profesor cp ON cp.idClase = c.idClase
                    WHERE cp.idProfesor = p.idTutor
                )
            END
         FROM Usuario u
         LEFT JOIN Alumno al ON al.idAlum = u.uuid
         LEFT JOIN Profesor p ON p.idTutor = u.uuid
         LEFT JOIN Familiar f ON f.idTutor = u.uuid
         LEFT JOIN Administrador ad ON ad.idTutor = u.uuid
         WHERE u.uuid = ?",
    )
    .bind(id)
    .fetch_optional(pool)
    .await?;

    row.map(|(id, username, foto, role, class)| {
        let role = match role.as_deref() {
            Some("Admin") => UserRole::Admin,
            Some("Profesor") => UserRole::Profesor,
            Some("Familiar") => UserRole::Familiar,
            Some("Alumno") => UserRole::Alumno,
            None | Some(_) => {
                return Err(AdminDbError::UnknownRole { user_id: id });
            }
        };
        Ok(UserDetailRecord {
            id,
            username,
            role,
            foto,
            class,
        })
    })
    .transpose()
}

pub async fn update_user(
    pool: &SqlitePool,
    id: &str,
    username: Option<&str>,
    encrypted_photo: Option<&[u8]>,
    class: Option<&str>,
    role: UserRole,
) -> std::result::Result<(), AdminDbError> {
    let mut transaction = pool.begin().await?;
    if username.is_some() || encrypted_photo.is_some() {
        sqlx::query(
            "UPDATE Usuario SET
                Usuario = COALESCE(?, Usuario),
                foto = COALESCE(?, foto)
             WHERE uuid = ?",
        )
        .bind(username)
        .bind(encrypted_photo)
        .bind(id)
        .execute(&mut *transaction)
        .await?;
    }

    if let Some(class) = class {
        match role {
            UserRole::Alumno => {
                sqlx::query("DELETE FROM Clase_Tiene_Alumno WHERE idAlum = ?")
                    .bind(id)
                    .execute(&mut *transaction)
                    .await?;
                sqlx::query("INSERT INTO Clase_Tiene_Alumno (idClase, idAlum) VALUES (?, ?)")
                    .bind(class)
                    .bind(id)
                    .execute(&mut *transaction)
                    .await?;
            }
            UserRole::Profesor => {
                sqlx::query("DELETE FROM Clase_Tiene_Profesor WHERE idProfesor = ?")
                    .bind(id)
                    .execute(&mut *transaction)
                    .await?;
                sqlx::query("INSERT INTO Clase_Tiene_Profesor (idClase, idProfesor) VALUES (?, ?)")
                    .bind(class)
                    .bind(id)
                    .execute(&mut *transaction)
                    .await?;
            }
            _ => {}
        }
    }

    if let Some(username) = username {
        sqlx::query("UPDATE Tutor SET Usuario = ? WHERE idTutor = ?")
            .bind(username)
            .bind(id)
            .execute(&mut *transaction)
            .await?;
        sqlx::query("UPDATE Alumno SET Usuario = ? WHERE idAlum = ?")
            .bind(username)
            .bind(id)
            .execute(&mut *transaction)
            .await?;
    }

    transaction.commit().await?;
    Ok(())
}

pub async fn update_password(
    pool: &SqlitePool,
    id: &str,
    password_hash: &str,
) -> std::result::Result<(), AdminDbError> {
    sqlx::query("UPDATE Usuario SET Contrasena = ? WHERE uuid = ?")
        .bind(password_hash)
        .bind(id)
        .execute(pool)
        .await?;
    Ok(())
}

pub async fn update_role(
    pool: &SqlitePool,
    id: &str,
    role: UserRole,
    class: Option<&str>,
) -> std::result::Result<(), UpdateRoleError> {
    let mut transaction = pool.begin().await.map_err(UpdateRoleError::Database)?;
    let (username, current_role, current_class) =
        sqlx::query_as::<_, (String, Option<String>, Option<String>)>(
            "SELECT
            u.Usuario,
            CASE
                WHEN ad.idTutor IS NOT NULL THEN 'Admin'
                WHEN p.idTutor IS NOT NULL THEN 'Profesor'
                WHEN f.idTutor IS NOT NULL THEN 'Familiar'
                WHEN al.idAlum IS NOT NULL THEN 'Alumno'
                ELSE NULL
            END,
            CASE
                WHEN al.idAlum IS NOT NULL THEN (
                    SELECT CAST(idClase AS TEXT)
                    FROM Clase_Tiene_Alumno
                    WHERE idAlum = al.idAlum
                    LIMIT 1
                )
                WHEN p.idTutor IS NOT NULL THEN (
                    SELECT CAST(idClase AS TEXT)
                    FROM Clase_Tiene_Profesor
                    WHERE idProfesor = p.idTutor
                    LIMIT 1
                )
            END
         FROM Usuario u
         LEFT JOIN Alumno al ON al.idAlum = u.uuid
         LEFT JOIN Profesor p ON p.idTutor = u.uuid
         LEFT JOIN Familiar f ON f.idTutor = u.uuid
         LEFT JOIN Administrador ad ON ad.idTutor = u.uuid
         WHERE u.uuid = ?",
        )
        .bind(id)
        .fetch_optional(&mut *transaction)
        .await
        .map_err(UpdateRoleError::Database)?
        .ok_or(UpdateRoleError::UserNotFound)?;

    if current_role.as_deref() == Some("Admin") && !matches!(role, UserRole::Admin) {
        let admin_count: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM Administrador")
            .fetch_one(&mut *transaction)
            .await
            .map_err(UpdateRoleError::Database)?;
        if admin_count <= 1 {
            return Err(UpdateRoleError::LastAdministrator);
        }
    }

    let class = class.or(current_class.as_deref());
    if matches!(role, UserRole::Alumno) && class.is_none() {
        return Err(UpdateRoleError::StudentNeedsClass);
    }

    sqlx::query("DELETE FROM Administrador WHERE idTutor = ?")
        .bind(id)
        .execute(&mut *transaction)
        .await
        .map_err(UpdateRoleError::Database)?;
    sqlx::query("DELETE FROM Profesor WHERE idTutor = ?")
        .bind(id)
        .execute(&mut *transaction)
        .await
        .map_err(UpdateRoleError::Database)?;
    sqlx::query("DELETE FROM Familiar WHERE idTutor = ?")
        .bind(id)
        .execute(&mut *transaction)
        .await
        .map_err(UpdateRoleError::Database)?;
    sqlx::query("DELETE FROM Tutor WHERE idTutor = ?")
        .bind(id)
        .execute(&mut *transaction)
        .await
        .map_err(UpdateRoleError::Database)?;
    sqlx::query("DELETE FROM Alumno WHERE idAlum = ?")
        .bind(id)
        .execute(&mut *transaction)
        .await
        .map_err(UpdateRoleError::Database)?;

    match role {
        UserRole::Alumno => {
            sqlx::query("INSERT INTO Alumno (idAlum, Usuario) VALUES (?, ?)")
                .bind(id)
                .bind(&username)
                .execute(&mut *transaction)
                .await
                .map_err(UpdateRoleError::Database)?;
            sqlx::query("INSERT INTO Clase_Tiene_Alumno (idClase, idAlum) VALUES (?, ?)")
                .bind(class)
                .bind(id)
                .execute(&mut *transaction)
                .await
                .map_err(UpdateRoleError::Database)?;
        }
        UserRole::Admin | UserRole::Profesor | UserRole::Familiar => {
            sqlx::query("INSERT INTO Tutor (idTutor, Usuario) VALUES (?, ?)")
                .bind(id)
                .bind(&username)
                .execute(&mut *transaction)
                .await
                .map_err(UpdateRoleError::Database)?;
            match role {
                UserRole::Admin => {
                    sqlx::query("INSERT INTO Administrador (idTutor) VALUES (?)")
                        .bind(id)
                        .execute(&mut *transaction)
                        .await
                        .map_err(UpdateRoleError::Database)?;
                }
                UserRole::Profesor => {
                    sqlx::query("INSERT INTO Profesor (idTutor) VALUES (?)")
                        .bind(id)
                        .execute(&mut *transaction)
                        .await
                        .map_err(UpdateRoleError::Database)?;
                    if let Some(class) = class {
                        sqlx::query(
                            "INSERT INTO Clase_Tiene_Profesor (idClase, idProfesor) VALUES (?, ?)",
                        )
                        .bind(class)
                        .bind(id)
                        .execute(&mut *transaction)
                        .await
                        .map_err(UpdateRoleError::Database)?;
                    }
                }
                UserRole::Familiar => {
                    sqlx::query("INSERT INTO Familiar (idTutor) VALUES (?)")
                        .bind(id)
                        .execute(&mut *transaction)
                        .await
                        .map_err(UpdateRoleError::Database)?;
                }
                UserRole::Alumno => unreachable!(),
            }
        }
    }

    transaction
        .commit()
        .await
        .map_err(UpdateRoleError::Database)?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use sqlx::sqlite::SqlitePoolOptions;

    use super::{create_user, get_users};
    use crate::auth::UserRole;

    #[tokio::test]
    async fn get_users_returns_role_and_class() {
        let pool = SqlitePoolOptions::new()
            .max_connections(1)
            .connect("sqlite::memory:")
            .await
            .expect("database should be available");
        sqlx::raw_sql(include_str!("../../../SQL/creacionTablas.sql"))
            .execute(&pool)
            .await
            .expect("schema should be created");

        sqlx::query("INSERT INTO Usuario (uuid, Usuario, Contrasena) VALUES (?, ?, ?)")
            .bind("student")
            .bind("student")
            .bind("hash")
            .execute(&pool)
            .await
            .expect("user should be inserted");
        sqlx::query("INSERT INTO Alumno (idAlum, Usuario) VALUES (?, ?)")
            .bind("student")
            .bind("student")
            .execute(&pool)
            .await
            .expect("student should be inserted");
        sqlx::query("INSERT INTO Clase (idClase, nombre) VALUES (?, ?)")
            .bind(1)
            .bind("Primero")
            .execute(&pool)
            .await
            .expect("class should be inserted");
        sqlx::query("INSERT INTO Clase_Tiene_Alumno (idClase, idAlum) VALUES (?, ?)")
            .bind(1)
            .bind("student")
            .execute(&pool)
            .await
            .expect("student class should be inserted");

        let users = get_users(&pool, None, None)
            .await
            .expect("query should succeed");

        assert_eq!(users.len(), 1);
        assert_eq!(users[0].id, "student");
        assert!(matches!(users[0].role, UserRole::Alumno));
        assert_eq!(users[0].class.as_deref(), Some("Primero"));
    }

    #[tokio::test]
    async fn create_user_inserts_the_user_with_its_photo() {
        let pool = SqlitePoolOptions::new()
            .max_connections(1)
            .connect("sqlite::memory:")
            .await
            .expect("database should be available");
        sqlx::raw_sql(include_str!("../../../SQL/creacionTablas.sql"))
            .execute(&pool)
            .await
            .expect("schema should be created");

        create_user(
            &pool,
            "new-user",
            "password-hash",
            Some(vec![1, 2, 3]),
            UserRole::Admin,
            None,
        )
        .await
        .expect("user should be created");

        let user = sqlx::query_as::<_, (String, Option<Vec<u8>>, String)>(
            "SELECT Usuario, foto, Contrasena FROM Usuario WHERE Usuario = ?",
        )
        .bind("new-user")
        .fetch_one(&pool)
        .await
        .expect("created user should be queryable");

        assert_eq!(user.0, "new-user");
        assert_eq!(user.1, Some(vec![1, 2, 3]));
        assert_eq!(user.2, "password-hash");
        assert_eq!(
            sqlx::query_scalar::<_, i64>(
                "SELECT COUNT(*) FROM Administrador WHERE idTutor = (
                    SELECT uuid FROM Usuario WHERE Usuario = ?
                )",
            )
            .bind("new-user")
            .fetch_one(&pool)
            .await
            .expect("administrator row should be queryable"),
            1
        );
    }
}
