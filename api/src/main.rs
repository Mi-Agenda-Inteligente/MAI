#[cfg(debug_assertions)]
use std::{
    fs::{self, OpenOptions},
    io::Write,
    path::Path,
};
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
        .default(false)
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
    write_env_key_at(Path::new(".env"), key)
}

#[cfg(debug_assertions)]
fn write_env_key_at(env_path: &Path, key: &str) -> Result<(), StartupError> {
    let existing = match fs::read_to_string(env_path) {
        Ok(contents) => contents,
        Err(error) if error.kind() == std::io::ErrorKind::NotFound => String::new(),
        Err(error) => return Err(StartupError::Io(error)),
    };

    let mut output = String::new();
    let mut replaced = false;
    for line in existing.lines() {
        if is_encryption_key_assignment(line) {
            output.push_str("ENCRYPTION_KEY=");
            output.push_str(key);
            replaced = true;
        } else {
            output.push_str(line);
        }
        output.push('\n');
    }
    if !replaced {
        output.push_str("ENCRYPTION_KEY=");
        output.push_str(key);
        output.push('\n');
    }

    let temporary_path = env_path.with_file_name(format!(
        ".{}.{}.tmp",
        env_path.file_name().unwrap_or_default().to_string_lossy(),
        std::process::id()
    ));
    let mut options = OpenOptions::new();
    options.write(true).create_new(true);
    #[cfg(unix)]
    {
        use std::os::unix::fs::OpenOptionsExt;
        options.mode(0o600);
    }

    let write_result = (|| -> Result<(), std::io::Error> {
        let mut file = options.open(&temporary_path)?;
        file.write_all(output.as_bytes())?;
        file.sync_all()?;
        fs::rename(&temporary_path, env_path)
    })();
    if let Err(error) = write_result {
        let _ = fs::remove_file(&temporary_path);
        return Err(StartupError::Io(error));
    }

    Ok(())
}

#[cfg(debug_assertions)]
fn is_encryption_key_assignment(line: &str) -> bool {
    line.trim()
        .strip_prefix("export ")
        .unwrap_or(line.trim())
        .split_once('=')
        .is_some_and(|(name, _)| name.trim() == "ENCRYPTION_KEY")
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

#[cfg(all(test, debug_assertions))]
mod tests {
    use std::{
        fs,
        path::PathBuf,
        time::{SystemTime, UNIX_EPOCH},
    };

    use super::write_env_key_at;

    #[test]
    fn generated_env_key_preserves_other_configuration_and_is_private() {
        let timestamp = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .expect("system clock should be after Unix epoch")
            .as_nanos();
        let directory =
            std::env::temp_dir().join(format!("mai-env-test-{}-{timestamp}", std::process::id()));
        fs::create_dir(&directory).expect("test directory should be created");
        let env_path: PathBuf = directory.join(".env");
        fs::write(
            &env_path,
            "DATABASE_URL=sqlite://test.db\nENCRYPTION_KEY=\n",
        )
        .expect("initial environment file should be written");

        write_env_key_at(&env_path, "0123456789abcdef").expect("key should be saved");

        let contents = fs::read_to_string(&env_path).expect("environment file should be readable");
        assert!(contents.contains("DATABASE_URL=sqlite://test.db"));
        assert_eq!(
            contents
                .lines()
                .filter(|line| line.starts_with("ENCRYPTION_KEY="))
                .count(),
            1
        );
        assert!(contents.contains("ENCRYPTION_KEY=0123456789abcdef"));
        #[cfg(unix)]
        {
            use std::os::unix::fs::PermissionsExt;
            assert_eq!(
                fs::metadata(&env_path)
                    .expect("environment file metadata should be available")
                    .permissions()
                    .mode()
                    & 0o777,
                0o600
            );
        }

        fs::remove_dir_all(directory).expect("test directory should be removed");
    }
}
