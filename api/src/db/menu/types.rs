use sqlx::SqlitePool;
use thiserror::Error;

#[derive(Debug, Clone)]
pub struct MenuTypeRecord {
    pub id: String,
}

#[derive(Debug, Error)]
pub enum MenuTypeDbError {
    #[error("tipo de menú no encontrado")]
    NotFound,
    #[error("ya existe un tipo de menú con ese identificador")]
    AlreadyExists,
    #[error("el tipo de menú está en uso")]
    InUse,
    #[error("error de base de datos")]
    Database(#[from] sqlx::Error),
}

pub async fn list_menu_types(pool: &SqlitePool) -> Result<Vec<MenuTypeRecord>, MenuTypeDbError> {
    let rows = sqlx::query_scalar::<_, String>("SELECT idMenu FROM Tipo_Menu ORDER BY idMenu")
        .fetch_all(pool)
        .await?;

    Ok(rows.into_iter().map(|id| MenuTypeRecord { id }).collect())
}

pub async fn get_menu_type(
    pool: &SqlitePool,
    id: &str,
) -> Result<Option<MenuTypeRecord>, MenuTypeDbError> {
    let id = sqlx::query_scalar::<_, String>("SELECT idMenu FROM Tipo_Menu WHERE idMenu = ?")
        .bind(id)
        .fetch_optional(pool)
        .await?;

    Ok(id.map(|id| MenuTypeRecord { id }))
}

pub async fn create_menu_type(
    pool: &SqlitePool,
    id: &str,
) -> Result<MenuTypeRecord, MenuTypeDbError> {
    if menu_type_exists(pool, id).await? {
        return Err(MenuTypeDbError::AlreadyExists);
    }

    sqlx::query("INSERT INTO Tipo_Menu (idMenu) VALUES (?)")
        .bind(id)
        .execute(pool)
        .await?;

    Ok(MenuTypeRecord { id: id.to_owned() })
}

pub async fn rename_menu_type(
    pool: &SqlitePool,
    old_id: &str,
    new_id: &str,
) -> Result<(), MenuTypeDbError> {
    let mut transaction = pool.begin().await?;
    if !menu_type_exists(&mut *transaction, old_id).await? {
        return Err(MenuTypeDbError::NotFound);
    }
    if old_id == new_id {
        return Ok(());
    }
    if menu_type_exists(&mut *transaction, new_id).await? {
        return Err(MenuTypeDbError::AlreadyExists);
    }

    // Se crea primero el identificador nuevo para que los alumnos puedan
    // apuntar a él sin violar la clave foránea y después se elimina el antiguo.
    sqlx::query("INSERT INTO Tipo_Menu (idMenu) VALUES (?)")
        .bind(new_id)
        .execute(&mut *transaction)
        .await?;
    sqlx::query("UPDATE Alumno_Menu SET idMenu = ? WHERE idMenu = ?")
        .bind(new_id)
        .bind(old_id)
        .execute(&mut *transaction)
        .await?;
    sqlx::query("DELETE FROM Tipo_Menu WHERE idMenu = ?")
        .bind(old_id)
        .execute(&mut *transaction)
        .await?;

    transaction.commit().await?;
    Ok(())
}

pub async fn delete_menu_type(pool: &SqlitePool, id: &str) -> Result<(), MenuTypeDbError> {
    let mut transaction = pool.begin().await?;
    if !menu_type_exists(&mut *transaction, id).await? {
        return Err(MenuTypeDbError::NotFound);
    }
    let in_use: bool =
        sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Alumno_Menu WHERE idMenu = ?)")
            .bind(id)
            .fetch_one(&mut *transaction)
            .await?;
    if in_use {
        return Err(MenuTypeDbError::InUse);
    }

    sqlx::query("DELETE FROM Tipo_Menu WHERE idMenu = ?")
        .bind(id)
        .execute(&mut *transaction)
        .await?;

    transaction.commit().await?;
    Ok(())
}

async fn menu_type_exists(
    executor: impl sqlx::Executor<'_, Database = sqlx::Sqlite>,
    id: &str,
) -> Result<bool, sqlx::Error> {
    sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM Tipo_Menu WHERE idMenu = ?)")
        .bind(id)
        .fetch_one(executor)
        .await
}
