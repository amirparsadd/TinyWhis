use flate2::read::GzDecoder;
use sha1::{Digest, Sha1};
use std::{
    fs,
    io::Read,
    path::{Path, PathBuf},
    process::Command,
};

pub fn resolve(dir: &Path, cache: &Path, file: &str) -> Result<PathBuf, String> {
    let bundled = dir.join(file);
    if bundled.is_file() {
        return Ok(bundled);
    }
    let path = cache.join(file);
    if path.is_file() {
        return Ok(path);
    }
    fs::create_dir_all(cache).map_err(|e| e.to_string())?;
    let tree: serde_json::Value =
        serde_json::from_str(include_str!("../vendor/tree.json")).unwrap();
    let name = format!("models/{file}.gz");
    let entry = tree["tree"]
        .as_array()
        .unwrap()
        .iter()
        .find(|i| i["path"] == name)
        .ok_or("Unknown language pack")?;
    let revision = tree["sha"].as_str().unwrap();
    let url = format!("https://raw.githubusercontent.com/dkaraush/tinyasr/{revision}/{name}");
    let result = Command::new("curl")
        .args([
            "-q",
            "--fail",
            "--silent",
            "--location",
            "--max-time",
            "180",
            "--proto",
            "=https",
            &url,
        ])
        .output()
        .map_err(|e| e.to_string())?;
    if !result.status.success() {
        return Err("Language download failed. Check your connection.".into());
    }
    let bytes = result.stdout;
    let mut id = Sha1::new();
    id.update(format!("blob {}\0", bytes.len()));
    id.update(&bytes);
    if format!("{:x}", id.finalize()) != entry["sha"] {
        return Err("Language download failed verification".into());
    }
    let mut data = Vec::new();
    GzDecoder::new(bytes.as_slice())
        .read_to_end(&mut data)
        .map_err(|e| e.to_string())?;
    let tmp = path.with_extension(format!("{}.tmp", std::process::id()));
    fs::write(&tmp, data)
        .and_then(|_| fs::rename(&tmp, &path))
        .map_err(|e| e.to_string())?;
    Ok(path)
}
