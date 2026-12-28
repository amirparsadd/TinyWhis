use flate2::read::ZlibDecoder;
use std::{cell::RefCell, collections::HashMap, io::Read, sync::LazyLock};
static INDEX: LazyLock<HashMap<String, (usize, usize)>> =
    LazyLock::new(|| serde_json::from_str(include_str!("emoji-locales.json")).unwrap());
static DATA: &[u8] = include_bytes!("emoji-locales.bin");

// The shared icon list precedes the independently compressed language blocks.
static ICONS: LazyLock<String> = LazyLock::new(|| unpack(DATA));

fn unpack(block: &[u8]) -> String {
    let mut rows = String::new();
    ZlibDecoder::new(block)
        .read_to_string(&mut rows)
        .expect("bundled emoji table");
    rows
}

fn locale(lang: &str) -> &str {
    match lang {
        "zh-Hant" => "zh-Hant",
        "ku-Sorani" => "ckb",
        "sr_latn" => "sr-Latn",
        _ => lang.split('-').next().unwrap_or(lang),
    }
}
#[derive(Default)]
struct Labels {
    language: String,
    names: HashMap<String, String>,
}
impl Labels {
    fn load(lang: &str) -> Self {
        let mut labels = Self {
            language: lang.into(),
            ..Default::default()
        };
        if let Some(&(start, len)) = INDEX.get(lang) {
            let rows = unpack(&DATA[start..start + len]);
            for (icon, row) in ICONS.lines().zip(rows.split('\n')) {
                for name in row.split('\t').filter(|name| !name.is_empty()) {
                    labels.names.insert(name.into(), icon.into());
                }
            }
        }
        labels
    }
}

pub fn lookup(lang: &str, name: &str) -> Option<String> {
    thread_local! { static ACTIVE:RefCell<Labels>=RefCell::default(); }
    let code = locale(lang);
    if code == "en" {
        return None;
    }
    ACTIVE.with_borrow_mut(|labels| {
        if labels.language != code {
            *labels = Labels::load(code)
        }
        let key = name
            .to_lowercase()
            .replace(['،', '：', '\u{200c}'], " ")
            .replace('ي', "ی")
            .replace('ك', "ک");
        labels
            .names
            .get(&key)
            .or_else(|| labels.names.get(&name.to_lowercase()))
            .cloned()
    })
}
#[cfg(test)]
#[path = "../tests/unit/labels.rs"]
mod tests;
