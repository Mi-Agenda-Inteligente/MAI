//! Utilidades de arranque y configuración persistente.

use std::{
    fs::{self, OpenOptions},
    io::{self, Write},
    path::Path,
};

/// Guarda o actualiza `ENCRYPTION_KEY` de forma atómica.
///
/// Conserva las demás variables ya presentes en el archivo y restringe los
/// permisos a su propietario en Unix.
///
/// # Ejemplos
///
/// ```
/// use std::fs;
/// use api::startup::write_encryption_key_file;
///
/// let path = std::env::temp_dir().join(format!("mai-doc-{}.env", std::process::id()));
/// write_encryption_key_file(&path, "clave-de-ejemplo")?;
/// let contents = fs::read_to_string(&path)?;
/// assert!(contents.contains("ENCRYPTION_KEY=clave-de-ejemplo"));
/// let _ = fs::remove_file(&path);
/// # Ok::<(), Box<dyn std::error::Error>>(())
/// ```
pub fn write_encryption_key_file(path: &Path, key: &str) -> io::Result<()> {
    let existing = match fs::read_to_string(path) {
        Ok(contents) => contents,
        Err(error) if error.kind() == io::ErrorKind::NotFound => String::new(),
        Err(error) => return Err(error),
    };

    let mut output = String::new();
    let mut replaced = false;
    for line in existing.lines() {
        if is_encryption_key_assignment(line) {
            if !replaced {
                output.push_str("ENCRYPTION_KEY=");
                output.push_str(key);
                output.push('\n');
                replaced = true;
            }
        } else {
            output.push_str(line);
            output.push('\n');
        }
    }
    if !replaced {
        output.push_str("ENCRYPTION_KEY=");
        output.push_str(key);
        output.push('\n');
    }

    let temporary_path = path.with_file_name(format!(
        ".{}.{}.tmp",
        path.file_name().unwrap_or_default().to_string_lossy(),
        std::process::id()
    ));
    let mut options = OpenOptions::new();
    options.write(true).create_new(true);
    #[cfg(unix)]
    {
        use std::os::unix::fs::OpenOptionsExt;
        options.mode(0o600);
    }

    let write_result = (|| -> io::Result<()> {
        let mut file = options.open(&temporary_path)?;
        file.write_all(output.as_bytes())?;
        file.sync_all()?;
        fs::rename(&temporary_path, path)
    })();
    if let Err(error) = write_result {
        let _ = fs::remove_file(&temporary_path);
        return Err(error);
    }

    Ok(())
}

fn is_encryption_key_assignment(line: &str) -> bool {
    line.trim()
        .strip_prefix("export ")
        .unwrap_or(line.trim())
        .split_once('=')
        .is_some_and(|(name, _)| name.trim() == "ENCRYPTION_KEY")
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::path::PathBuf;

    struct TempDir(PathBuf);

    impl TempDir {
        fn new() -> Self {
            let dir = std::env::temp_dir().join(format!(
                "mai-startup-test-{}-{}",
                std::process::id(),
                uuid::Uuid::new_v4()
            ));
            fs::create_dir_all(&dir).expect("create temp dir");
            Self(dir)
        }

        fn file(&self, name: &str) -> PathBuf {
            self.0.join(name)
        }
    }

    impl Drop for TempDir {
        fn drop(&mut self) {
            let _ = fs::remove_dir_all(&self.0);
        }
    }

    #[test]
    fn creates_missing_file_with_encryption_key() {
        let dir = TempDir::new();
        let path = dir.file(".env");

        write_encryption_key_file(&path, "abcdef").expect("write key");

        assert_eq!(
            fs::read_to_string(&path).unwrap(),
            "ENCRYPTION_KEY=abcdef\n"
        );
    }

    #[test]
    fn replaces_existing_key_preserving_other_variables_and_removing_duplicates() {
        let dir = TempDir::new();
        let path = dir.file(".env");
        fs::write(
            &path,
            "FOO=1\nexport ENCRYPTION_KEY=old\nBAR=2\n  ENCRYPTION_KEY = duplicated\nBAZ=\"con = igual\"\n",
        )
        .unwrap();

        write_encryption_key_file(&path, "nueva").expect("write key");

        assert_eq!(
            fs::read_to_string(&path).unwrap(),
            "FOO=1\nENCRYPTION_KEY=nueva\nBAR=2\nBAZ=\"con = igual\"\n"
        );
    }

    #[test]
    fn appends_key_when_file_has_no_assignment() {
        let dir = TempDir::new();
        let path = dir.file(".env");
        fs::write(&path, "FOO=1\nMY_ENCRYPTION_KEY=no-es\n").unwrap();

        write_encryption_key_file(&path, "nueva").expect("write key");

        assert_eq!(
            fs::read_to_string(&path).unwrap(),
            "FOO=1\nMY_ENCRYPTION_KEY=no-es\nENCRYPTION_KEY=nueva\n"
        );
    }

    #[cfg(unix)]
    #[test]
    fn restricts_file_permissions_to_owner_on_unix() {
        use std::os::unix::fs::PermissionsExt;

        let dir = TempDir::new();
        let path = dir.file(".env");

        write_encryption_key_file(&path, "secreta").expect("write key");

        let mode = fs::metadata(&path).unwrap().permissions().mode() & 0o777;
        assert_eq!(mode, 0o600);
    }

    #[test]
    fn reports_unwritable_paths() {
        let dir = TempDir::new();
        let missing_dir = dir.file("no-existe");
        let path = missing_dir.join(".env");

        assert!(write_encryption_key_file(&path, "secreta").is_err());
    }
}
