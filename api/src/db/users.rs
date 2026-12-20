//! Repositorio de usuarios, roles y opciones asociadas.

use sqlx::{QueryBuilder, Sqlite, SqlitePool};
use thiserror::Error;
use uuid::Uuid;

use crate::alum::dto::{OpcionesAccesibilidad, OpcionesPersonalizacion};
use crate::auth::UserRole;

/// Usuario con los datos que necesita la administración.
#[derive(Debug)]
pub struct UserRecord {
    /// Identificador del usuario.
    pub id: String,
    /// Nombre de usuario.
    pub username: String,
    /// Rol asignado al usuario.
    pub role: UserRole,
    /// Nombres de las clases a las que pertenece.
    pub classes: Vec<String>,
}

/// Detalle completo de un usuario, incluyendo foto y opciones de alumno.
#[derive(Debug)]
pub struct UserDetailRecord {
    /// Identificador del usuario.
    pub id: String,
    /// Nombre de usuario.
    pub username: String,
    /// Rol asignado al usuario.
    pub role: UserRole,
    /// Foto de perfil cifrada, si existe.
    pub foto: Option<Vec<u8>>,
    /// Nombres de las clases a las que pertenece.
    pub classes: Vec<String>,
    /// Opciones de accesibilidad si el usuario es alumno.
    pub opciones_accesibilidad: Option<OpcionesAccesibilidad>,
    /// Opciones de personalización si el usuario es alumno.
    pub opciones_personalizacion: Option<OpcionesPersonalizacion>,
}

/// Errores generales del repositorio de usuarios.
#[derive(Debug, Error)]
pub enum AdminDbError {
    /// SQLite devolvió un error al ejecutar una consulta.
    #[error("error de base de datos")]
    Database(#[from] sqlx::Error),
    /// Falló una operación auxiliar del repositorio de clases.
    #[error(transparent)]
    Classes(#[from] super::classes::ClassDbError),
    /// El usuario tiene un rol que no está contemplado.
    #[error("rol desconocido para el usuario {user_id}")]
    UnknownRole {
        /// Identificador del usuario con rol desconocido.
        user_id: String,
    },
}

/// Errores al cambiar el rol de un usuario.
#[derive(Debug, Error)]
pub enum UpdateRoleError {
    /// El cambio dejaría el sistema sin ningún administrador.
    #[error("no se puede eliminar el último administrador")]
    LastAdministrator,
    /// El usuario indicado no existe.
    #[error("usuario no encontrado")]
    UserNotFound,
    /// SQLite devolvió un error al ejecutar una consulta.
    #[error(transparent)]
    Database(#[from] sqlx::Error),
}

/// Errores al eliminar un usuario.
#[derive(Debug, Error)]
pub enum DeleteUserError {
    /// El borrado eliminaría el último administrador del sistema.
    #[error("no se puede eliminar el último administrador")]
    LastAdministrator,
    /// El usuario indicado no existe.
    #[error("usuario no encontrado")]
    UserNotFound,
    /// SQLite devolvió un error al ejecutar una consulta.
    #[error(transparent)]
    Database(#[from] sqlx::Error),
}

/// Datos necesarios para crear un usuario con todas sus opciones.
pub struct NewUserWithOptions<'a> {
    /// Nombre de usuario.
    pub username: &'a str,
    /// Hash Argon2 de la contraseña.
    pub password_hash: &'a str,
    /// Foto de perfil cifrada, si existe.
    pub encrypted_photo: Option<Vec<u8>>,
    /// Rol que se asignará al usuario.
    pub role: UserRole,
    /// Tutor al que se asignará el alumno, si procede.
    pub tutor_id: Option<&'a str>,
    /// Opciones de accesibilidad iniciales para un alumno.
    pub opciones_accesibilidad: Option<OpcionesAccesibilidad>,
    /// Opciones de personalización iniciales para un alumno.
    pub opciones_personalizacion: Option<OpcionesPersonalizacion>,
}

/// Crea un usuario con su rol y, opcionalmente, foto y opciones de accesibilidad.
pub async fn create_user(
    pool: &SqlitePool,
    username: &str,
    password_hash: &str,
    encrypted_photo: Option<Vec<u8>>,
    role: UserRole,
    tutor_id: Option<&str>,
    opciones_accesibilidad: Option<OpcionesAccesibilidad>,
) -> std::result::Result<(), AdminDbError> {
    create_user_with_options(
        pool,
        NewUserWithOptions {
            username,
            password_hash,
            encrypted_photo,
            role,
            tutor_id,
            opciones_accesibilidad,
            opciones_personalizacion: None,
        },
    )
    .await
}

/// Crea un usuario con todas sus opciones en una sola transacción.
pub async fn create_user_with_options(
    pool: &SqlitePool,
    user: NewUserWithOptions<'_>,
) -> std::result::Result<(), AdminDbError> {
    let NewUserWithOptions {
        username,
        password_hash,
        encrypted_photo,
        role,
        tutor_id,
        opciones_accesibilidad,
        opciones_personalizacion,
    } = user;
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
            sqlx::query("INSERT INTO Alumno (idAlum, Usuario) VALUES (?, ?)")
                .bind(&user_id)
                .bind(username)
                .execute(&mut *transaction)
                .await?;
            if let Some(tutor_id) = tutor_id {
                sqlx::query("INSERT INTO Tutoria (idTutor, idAlum) VALUES (?, ?)")
                    .bind(tutor_id)
                    .bind(&user_id)
                    .execute(&mut *transaction)
                    .await?;
            }
            let opciones = opciones_accesibilidad.unwrap_or_default();
            let res = sqlx::query(
                "INSERT INTO Opciones_Accesibilidad
                 (independencia, menos_estimulos, alumno_pictogramas, alumno_texto,
                  contraste_alto, transiciones_lentas)
                 VALUES (?, ?, ?, ?, ?, ?)",
            )
            .bind(opciones.independencia)
            .bind(opciones.menos_estimulos)
            .bind(opciones.alumno_pictogramas)
            .bind(opciones.alumno_texto)
            .bind(opciones.contraste_alto)
            .bind(opciones.transiciones_lentas)
            .execute(&mut *transaction)
            .await?;
            let id_acc = res.last_insert_rowid();
            sqlx::query(
                "INSERT INTO Alumno_Tiene_Opciones_Accesibilidad (idAlum, idAcc) VALUES (?, ?)",
            )
            .bind(&user_id)
            .bind(id_acc)
            .execute(&mut *transaction)
            .await?;
            let opciones = opciones_personalizacion.unwrap_or_default();
            let result = sqlx::query(
                "INSERT INTO Opciones_Personalizacion
                 (Confeti, tamano_letra, tema, recordatorio)
                 VALUES (?, ?, ?, ?)",
            )
            .bind(opciones.confeti)
            .bind(opciones.tamano_letra)
            .bind(opciones.tema)
            .bind(opciones.recordatorio)
            .execute(&mut *transaction)
            .await?;
            let id_opc = result.last_insert_rowid();
            sqlx::query(
                "INSERT INTO Alumno_Tiene_Opciones_Personalizacion (idAlum, idOpc)
                 VALUES (?, ?)",
            )
            .bind(&user_id)
            .bind(id_opc)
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
        .build_query_as::<(String, String, Option<String>)>()
        .fetch_all(pool)
        .await?;

    let user_ids = rows.iter().map(|(id, _, _)| id.clone()).collect::<Vec<_>>();
    let classes = super::classes::classes_for_users(pool, &user_ids).await?;
    rows.into_iter()
        .map(|(id, username, role)| {
            let role = match role.as_deref() {
                Some("Admin") => UserRole::Admin,
                Some("Profesor") => UserRole::Profesor,
                Some("Familiar") => UserRole::Familiar,
                Some("Alumno") => UserRole::Alumno,
                None | Some(_) => {
                    return Err(AdminDbError::UnknownRole { user_id: id });
                }
            };
            let user_classes = classes.get(&id).cloned().unwrap_or_default();
            Ok(UserRecord {
                id,
                username,
                role,
                classes: user_classes,
            })
        })
        .collect()
}

/// Obtiene el detalle completo de un usuario por su identificador.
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
            Option<bool>,
            Option<bool>,
            Option<bool>,
            Option<bool>,
            Option<bool>,
            Option<bool>,
            Option<i64>,
            Option<bool>,
            Option<bool>,
            Option<String>,
            Option<bool>,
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
            oa.independencia,
            oa.menos_estimulos,
            oa.alumno_pictogramas,
            oa.alumno_texto,
            oa.contraste_alto,
            oa.transiciones_lentas,
            op.idOpc,
            op.Confeti,
            op.tamano_letra,
            op.tema,
            op.recordatorio
         FROM Usuario u
         LEFT JOIN Alumno al ON al.idAlum = u.uuid
         LEFT JOIN Profesor p ON p.idTutor = u.uuid
         LEFT JOIN Familiar f ON f.idTutor = u.uuid
         LEFT JOIN Administrador ad ON ad.idTutor = u.uuid
         LEFT JOIN Alumno_Tiene_Opciones_Accesibilidad atoa ON atoa.idAlum = al.idAlum
         LEFT JOIN Opciones_Accesibilidad oa ON oa.idAcc = atoa.idAcc
         LEFT JOIN Alumno_Tiene_Opciones_Personalizacion atop ON atop.idAlum = al.idAlum
         LEFT JOIN Opciones_Personalizacion op ON op.idOpc = atop.idOpc
         WHERE u.uuid = ?",
    )
    .bind(id)
    .fetch_optional(pool)
    .await?;

    let row = row
        .map(
            |(
                id,
                username,
                foto,
                role,
                independencia,
                menos_estimulos,
                alumno_pictogramas,
                alumno_texto,
                contraste_alto,
                transiciones_lentas,
                id_opc,
                confeti,
                tamano_letra,
                tema,
                recordatorio,
            )| {
                let role = match role.as_deref() {
                    Some("Admin") => UserRole::Admin,
                    Some("Profesor") => UserRole::Profesor,
                    Some("Familiar") => UserRole::Familiar,
                    Some("Alumno") => UserRole::Alumno,
                    None | Some(_) => {
                        return Err(AdminDbError::UnknownRole { user_id: id });
                    }
                };
                let opciones_accesibilidad = match role {
                    UserRole::Alumno => {
                        let defaults = OpcionesAccesibilidad::default();
                        Some(OpcionesAccesibilidad {
                            independencia: independencia.unwrap_or(defaults.independencia),
                            menos_estimulos: menos_estimulos.unwrap_or(defaults.menos_estimulos),
                            alumno_pictogramas: alumno_pictogramas
                                .unwrap_or(defaults.alumno_pictogramas),
                            alumno_texto: alumno_texto.unwrap_or(defaults.alumno_texto),
                            contraste_alto: contraste_alto.unwrap_or(defaults.contraste_alto),
                            transiciones_lentas: transiciones_lentas
                                .unwrap_or(defaults.transiciones_lentas),
                        })
                    }
                    _ => None,
                };
                let opciones_personalizacion = match role {
                    UserRole::Alumno => Some(match id_opc {
                        Some(_) => OpcionesPersonalizacion {
                            confeti: confeti.unwrap_or_default(),
                            tamano_letra: tamano_letra.unwrap_or_default(),
                            tema,
                            recordatorio: recordatorio.unwrap_or_default(),
                        },
                        None => OpcionesPersonalizacion::default(),
                    }),
                    _ => None,
                };
                Ok(UserDetailRecord {
                    id,
                    username,
                    role,
                    foto,
                    classes: Vec::new(),
                    opciones_accesibilidad,
                    opciones_personalizacion,
                })
            },
        )
        .transpose()?;

    let Some(mut user) = row else {
        return Ok(None);
    };
    user.classes = super::classes::classes_for_user(pool, id).await?;
    Ok(Some(user))
}

/// Actualiza los datos básicos y opciones de accesibilidad de un usuario.
pub async fn update_user(
    pool: &SqlitePool,
    id: &str,
    username: Option<&str>,
    encrypted_photo: Option<&[u8]>,
    opciones_accesibilidad: Option<OpcionesAccesibilidad>,
    role: UserRole,
) -> std::result::Result<(), AdminDbError> {
    update_user_with_options(
        pool,
        id,
        username,
        encrypted_photo,
        opciones_accesibilidad,
        None,
        role,
    )
    .await
}

/// Actualiza los datos y todas las opciones de un usuario en una transacción.
pub async fn update_user_with_options(
    pool: &SqlitePool,
    id: &str,
    username: Option<&str>,
    encrypted_photo: Option<&[u8]>,
    opciones_accesibilidad: Option<OpcionesAccesibilidad>,
    opciones_personalizacion: Option<OpcionesPersonalizacion>,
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

    if let (Some(opciones), UserRole::Alumno) = (opciones_accesibilidad, role) {
        let existing_id_acc: Option<i64> = sqlx::query_scalar(
            "SELECT idAcc FROM Alumno_Tiene_Opciones_Accesibilidad WHERE idAlum = ?",
        )
        .bind(id)
        .fetch_optional(&mut *transaction)
        .await?;

        if let Some(id_acc) = existing_id_acc {
            sqlx::query(
                "UPDATE Opciones_Accesibilidad
                 SET independencia = ?, menos_estimulos = ?, alumno_pictogramas = ?,
                     alumno_texto = ?, contraste_alto = ?, transiciones_lentas = ?
                 WHERE idAcc = ?",
            )
            .bind(opciones.independencia)
            .bind(opciones.menos_estimulos)
            .bind(opciones.alumno_pictogramas)
            .bind(opciones.alumno_texto)
            .bind(opciones.contraste_alto)
            .bind(opciones.transiciones_lentas)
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
            .bind(opciones.independencia)
            .bind(opciones.menos_estimulos)
            .bind(opciones.alumno_pictogramas)
            .bind(opciones.alumno_texto)
            .bind(opciones.contraste_alto)
            .bind(opciones.transiciones_lentas)
            .execute(&mut *transaction)
            .await?;
            let id_acc = res.last_insert_rowid();
            sqlx::query(
                "INSERT INTO Alumno_Tiene_Opciones_Accesibilidad (idAlum, idAcc) VALUES (?, ?)",
            )
            .bind(id)
            .bind(id_acc)
            .execute(&mut *transaction)
            .await?;
        }
    }

    if let (Some(opciones), UserRole::Alumno) = (opciones_personalizacion, role) {
        let existing_id_opc: Option<i64> = sqlx::query_scalar(
            "SELECT idOpc FROM Alumno_Tiene_Opciones_Personalizacion WHERE idAlum = ?",
        )
        .bind(id)
        .fetch_optional(&mut *transaction)
        .await?;

        if let Some(id_opc) = existing_id_opc {
            sqlx::query(
                "UPDATE Opciones_Personalizacion
                 SET Confeti = ?, tamano_letra = ?, tema = ?, recordatorio = ?
                 WHERE idOpc = ?",
            )
            .bind(opciones.confeti)
            .bind(opciones.tamano_letra)
            .bind(opciones.tema)
            .bind(opciones.recordatorio)
            .bind(id_opc)
            .execute(&mut *transaction)
            .await?;
        } else {
            let result = sqlx::query(
                "INSERT INTO Opciones_Personalizacion
                 (Confeti, tamano_letra, tema, recordatorio)
                 VALUES (?, ?, ?, ?)",
            )
            .bind(opciones.confeti)
            .bind(opciones.tamano_letra)
            .bind(opciones.tema)
            .bind(opciones.recordatorio)
            .execute(&mut *transaction)
            .await?;
            let id_opc = result.last_insert_rowid();
            sqlx::query(
                "INSERT INTO Alumno_Tiene_Opciones_Personalizacion (idAlum, idOpc)
                 VALUES (?, ?)",
            )
            .bind(id)
            .bind(id_opc)
            .execute(&mut *transaction)
            .await?;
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

/// Actualiza el hash de la contraseña de un usuario.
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

/// Cambia el rol de un usuario respetando la protección del último administrador.
pub async fn update_role(
    pool: &SqlitePool,
    id: &str,
    role: UserRole,
) -> std::result::Result<(), UpdateRoleError> {
    let mut transaction = pool.begin().await.map_err(UpdateRoleError::Database)?;
    let (username, current_role) = sqlx::query_as::<_, (String, Option<String>)>(
        "SELECT
            u.Usuario,
            CASE
                WHEN ad.idTutor IS NOT NULL THEN 'Admin'
                WHEN p.idTutor IS NOT NULL THEN 'Profesor'
                WHEN f.idTutor IS NOT NULL THEN 'Familiar'
                WHEN al.idAlum IS NOT NULL THEN 'Alumno'
                ELSE NULL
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
    let personalization_id: Option<i64> = sqlx::query_scalar(
        "SELECT idOpc FROM Alumno_Tiene_Opciones_Personalizacion WHERE idAlum = ?",
    )
    .bind(id)
    .fetch_optional(&mut *transaction)
    .await
    .map_err(UpdateRoleError::Database)?;
    sqlx::query("DELETE FROM Alumno_Tiene_Opciones_Personalizacion WHERE idAlum = ?")
        .bind(id)
        .execute(&mut *transaction)
        .await
        .map_err(UpdateRoleError::Database)?;
    if let Some(personalization_id) = personalization_id {
        sqlx::query("DELETE FROM Opciones_Personalizacion WHERE idOpc = ?")
            .bind(personalization_id)
            .execute(&mut *transaction)
            .await
            .map_err(UpdateRoleError::Database)?;
    }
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

            let has_options: bool = sqlx::query_scalar(
                "SELECT EXISTS(SELECT 1 FROM Alumno_Tiene_Opciones_Accesibilidad WHERE idAlum = ?)",
            )
            .bind(id)
            .fetch_one(&mut *transaction)
            .await
            .map_err(UpdateRoleError::Database)?;

            if !has_options {
                let default_opts = OpcionesAccesibilidad::default();
                let res = sqlx::query(
                    "INSERT INTO Opciones_Accesibilidad
                     (independencia, menos_estimulos, alumno_pictogramas, alumno_texto,
                      contraste_alto, transiciones_lentas)
                     VALUES (?, ?, ?, ?, ?, ?)",
                )
                .bind(default_opts.independencia)
                .bind(default_opts.menos_estimulos)
                .bind(default_opts.alumno_pictogramas)
                .bind(default_opts.alumno_texto)
                .bind(default_opts.contraste_alto)
                .bind(default_opts.transiciones_lentas)
                .execute(&mut *transaction)
                .await
                .map_err(UpdateRoleError::Database)?;
                let id_acc = res.last_insert_rowid();
                sqlx::query(
                    "INSERT INTO Alumno_Tiene_Opciones_Accesibilidad (idAlum, idAcc) VALUES (?, ?)",
                )
                .bind(id)
                .bind(id_acc)
                .execute(&mut *transaction)
                .await
                .map_err(UpdateRoleError::Database)?;
            }

            let default_options = OpcionesPersonalizacion::default();
            let result = sqlx::query(
                "INSERT INTO Opciones_Personalizacion
                 (Confeti, tamano_letra, tema, recordatorio)
                 VALUES (?, ?, ?, ?)",
            )
            .bind(default_options.confeti)
            .bind(default_options.tamano_letra)
            .bind(default_options.tema)
            .bind(default_options.recordatorio)
            .execute(&mut *transaction)
            .await
            .map_err(UpdateRoleError::Database)?;
            sqlx::query(
                "INSERT INTO Alumno_Tiene_Opciones_Personalizacion (idAlum, idOpc)
                 VALUES (?, ?)",
            )
            .bind(id)
            .bind(result.last_insert_rowid())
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

/// Elimina una cuenta y todos sus datos asociados.
///
/// Las sesiones abiertas dejan de ser válidas porque `axum-login` vuelve a
/// buscar el usuario en cada petición y ya no existe.
pub async fn delete_user(pool: &SqlitePool, id: &str) -> std::result::Result<(), DeleteUserError> {
    let mut transaction = pool.begin().await.map_err(DeleteUserError::Database)?;
    let user_exists: bool =
        sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Usuario WHERE uuid = ?)")
            .bind(id)
            .fetch_one(&mut *transaction)
            .await
            .map_err(DeleteUserError::Database)?;
    if !user_exists {
        return Err(DeleteUserError::UserNotFound);
    }

    let is_admin: bool =
        sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Administrador WHERE idTutor = ?)")
            .bind(id)
            .fetch_one(&mut *transaction)
            .await
            .map_err(DeleteUserError::Database)?;
    if is_admin {
        let admin_count: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM Administrador")
            .fetch_one(&mut *transaction)
            .await
            .map_err(DeleteUserError::Database)?;
        if admin_count <= 1 {
            return Err(DeleteUserError::LastAdministrator);
        }
    }

    // Los planes del tutor no se borran en cascada; se desasocian de sus
    // actividades para no perderlas y se eliminan los planes.
    sqlx::query(
        "UPDATE Actividad
         SET idPlan = NULL
         WHERE idPlan IN (SELECT idPlan FROM PlanB WHERE idTutor = ?)",
    )
    .bind(id)
    .execute(&mut *transaction)
    .await
    .map_err(DeleteUserError::Database)?;
    sqlx::query("DELETE FROM PlanB WHERE idTutor = ?")
        .bind(id)
        .execute(&mut *transaction)
        .await
        .map_err(DeleteUserError::Database)?;

    // Las filas de rol de tutor deben borrarse antes que `Tutor`, porque sus
    // claves foráneas no tienen borrado en cascada.
    for table in ["Profesor", "Familiar", "Administrador"] {
        sqlx::query(&format!("DELETE FROM {table} WHERE idTutor = ?"))
            .bind(id)
            .execute(&mut *transaction)
            .await
            .map_err(DeleteUserError::Database)?;
    }
    sqlx::query("DELETE FROM Tutor WHERE idTutor = ?")
        .bind(id)
        .execute(&mut *transaction)
        .await
        .map_err(DeleteUserError::Database)?;

    // `Alumno` arrastra en cascada tutorías, clases, opciones y actividades.
    sqlx::query("DELETE FROM Alumno WHERE idAlum = ?")
        .bind(id)
        .execute(&mut *transaction)
        .await
        .map_err(DeleteUserError::Database)?;

    sqlx::query("DELETE FROM Usuario WHERE uuid = ?")
        .bind(id)
        .execute(&mut *transaction)
        .await
        .map_err(DeleteUserError::Database)?;

    transaction
        .commit()
        .await
        .map_err(DeleteUserError::Database)?;
    Ok(())
}
