use std::{
    fs::{self, OpenOptions},
    io::{self, Write},
    path::Path,
};

/// Guarda o actualiza `ENCRYPTION_KEY` de forma atómica.
///
/// Conserva las demás variables ya presentes en el archivo y restringe los
/// permisos a su propietario en Unix.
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
