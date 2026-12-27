use flate2::read::GzDecoder;
use sha1::{Digest, Sha1};
use std::{
    fs,
    io::Read,
    path::{Path, PathBuf},
    process::{Command, Stdio},
};

pub fn resolve(dir: &Path, cache: &Path, file: &str) -> Result<PathBuf, String> {
    let bundled = dir.join(file);
    if bundled.is_file() {
        return Ok(bundled);
    }
    let path = cache.join(file);
    if path.is_file() && check(&path, cache).is_ok() {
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
    let mut child = Command::new("curl")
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
        .stdout(Stdio::piped())
        .spawn()
        .map_err(|e| e.to_string())?;
    let mut bytes = Vec::new();
    let mut buf = [0u8; 65536];
    let mut stream = child.stdout.take().unwrap();
    let total = entry["size"].as_u64().unwrap_or_default();
    let mut reported = 0;
    loop {
        let n = stream.read(&mut buf).map_err(|e| e.to_string())?;
        if n == 0 {
            break;
        }
        bytes.extend_from_slice(&buf[..n]);
        if bytes.len() - reported >= 512 * 1024 {
            println!(
                "{}",
                serde_json::json!({"received":bytes.len(),"total":total})
            );
            reported = bytes.len();
        }
    }
    if !child.wait().map_err(|e| e.to_string())?.success() {
        return Err("Language download failed. Check your connection.".into());
    }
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
    fs::write(&tmp, &data)
        .and_then(|_| fs::rename(&tmp, &path))
        .map_err(|e| e.to_string())?;
    fs::write(
        path.with_extension("digest"),
        format!("{:x}", Sha1::digest(&data)),
    )
    .map_err(|e| e.to_string())?;
    Ok(path)
}

// Detect local corruption of unpacked data. The pinned Git blob is verified before extraction.
pub fn check(path: &Path, cache: &Path) -> Result<(), String> {
    if path.parent() != Some(cache) {
        return Ok(());
    }
    let expected = fs::read_to_string(path.with_extension("digest")).unwrap_or_default();
    let data = fs::read(path).map_err(|e| e.to_string())?;
    if expected != format!("{:x}", Sha1::digest(data)) {
        return Err("Language pack needs repair. Download it again in Languages.".into());
    }
    Ok(())
}
