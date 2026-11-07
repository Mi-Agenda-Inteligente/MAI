#[cfg(debug_assertions)]
use std::path::Path;
use thiserror::Error;
use tokio::net::TcpListener;

#[derive(Debug, Error)]
enum StartupError {
    #[cfg(debug_assertions)]
    #[error(transparent)]
    Dotenv(#[from] dotenvy::Error),
    #[error(transparent)]
    Database(#[from] api::db::DbError),
    #[error(transparent)]
    Build(#[from] api::BuildError),
    #[error(transparent)]
    Crypto(#[from] api::crypto::CryptoError),
    #[cfg(debug_assertions)]
    #[error(transparent)]
    Dialoguer(#[from] dialoguer::Error),
    #[error(transparent)]
    Io(#[from] std::io::Error),
    #[cfg(debug_assertions)]
    #[error("se canceló la configuración de ENCRYPTION_KEY")]
    SetupDeclined,
}

#[tokio::main]
async fn main() -> Result<(), StartupError> {
    #[cfg(debug_assertions)]
    let encryption_key = {
        if let Err(error) = dotenvy::dotenv()
            && !error.not_found()
        {
            return Err(StartupError::Dotenv(error));
        }

        match api::crypto::EncryptionKey::from_env() {
            Ok(key) => key,
            Err(api::crypto::CryptoError::MissingEnvironment(_)) => setup_debug().await?,
            Err(error) => return Err(StartupError::Crypto(error)),
        }
    };

    #[cfg(not(debug_assertions))]
    let encryption_key = match api::crypto::EncryptionKey::from_env() {
        Ok(key) => key,
        Err(error) => {
            print_release_setup();
            return Err(StartupError::Crypto(error));
        }
    };

    let connection_pool = api::db::connect().await?;
    let app = api::build_app_with_key(connection_pool, encryption_key).await?;

    let listener = TcpListener::bind("0.0.0.0:3000").await?;
    println!("Servidor en http://localhost:3000");
    println!("Documentación en http://localhost:3000/docs");
    println!(
        "Documentación en http://{}:3000/docs",
        local_ip_address::local_ip().unwrap()
    );
    axum::serve(listener, app).await?;

    Ok(())
}

#[cfg(debug_assertions)]
async fn setup_debug() -> Result<api::crypto::EncryptionKey, StartupError> {
    use dialoguer::Confirm;

    let generate = Confirm::new()
        .with_prompt("Falta ENCRYPTION_KEY. ¿Quieres generar y guardar un archivo .env?")
        .default(true)
        .interact()?;
    if !generate {
        eprintln!("Configura ENCRYPTION_KEY con una clave AES-256 de 64 caracteres hexadecimales.");
        return Err(StartupError::SetupDeclined);
    }

    let key = api::crypto::EncryptionKey::generate_hex()?;
    write_env_key(&key)?;
    println!("Clave AES-256 guardada en .env (permisos privados).");

    let regenerate = Confirm::new()
        .with_prompt("¿Quieres regenerar la base de datos? Esto eliminará los datos existentes.")
        .interact()?;
    if regenerate {
        let make_backup = Confirm::new()
            .with_prompt("¿Quieres hacer una copia de seguridad antes de regenerarla?")
            .default(true)
            .interact()?;
        if make_backup {
            match api::db::backup_database().await? {
                Some(path) => println!("Copia de seguridad creada en {}", path.display()),
                None => println!("No existe una base de datos en disco que respaldar."),
            }
        }

        api::db::regenerate_database().await?;
        println!("Base de datos regenerada.");
    } else if api::db::database_path()?.exists() {
        eprintln!(
            "Aviso: una clave nueva no podrá descifrar fotos guardadas con la clave anterior."
        );
    }

    api::crypto::EncryptionKey::from_hex(&key).map_err(StartupError::Crypto)
}

#[cfg(debug_assertions)]
fn write_env_key(key: &str) -> Result<(), StartupError> {
    api::startup::write_encryption_key_file(Path::new(".env"), key)?;
    Ok(())
}

#[cfg(not(debug_assertions))]
fn print_release_setup() {
    eprintln!("ENCRYPTION_KEY falta o no es válida.");
    eprintln!("Genera una clave AES-256 con: openssl rand -hex 32");
    eprintln!("Después configúrala en el entorno del proceso:");
    eprintln!("  export ENCRYPTION_KEY=\"<64 caracteres hexadecimales>\"");
    eprintln!("Variables opcionales:");
    eprintln!("  export DATABASE_URL=\"sqlite:///ruta/absoluta/mai.db\"");
    eprintln!("  export CORS_ORIGINS=\"https://frontend.example.com\"");
    eprintln!(
        "En producción, usa un gestor de secretos o la configuración protegida del servicio; no guardes la clave en el código, logs o repositorio."
    );
    eprintln!("Restringe CORS_ORIGINS y protege también la base y sus copias de seguridad.");
}
