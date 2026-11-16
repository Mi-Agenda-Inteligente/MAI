//! Exporta el documento OpenAPI de la API a un archivo JSON.
//!
//! Uso:
//!
//! ```text
//! cargo run --manifest-path api/Cargo.toml --bin export-openapi -- doc/api.json
//! ```
//!
//! Si no se indica una ruta, escribe `openapi.json` en el directorio actual.

use std::{env, fs};

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let path = env::args()
        .nth(1)
        .unwrap_or_else(|| "openapi.json".to_owned());
    let openapi = api::openapi();
    let json = serde_json::to_string_pretty(&openapi)?;
    fs::write(&path, format!("{json}\n"))?;
    println!("OpenAPI exportada en {path}");
    Ok(())
}
