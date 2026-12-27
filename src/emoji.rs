use crate::spoken::tokens;
use std::{collections::HashMap, sync::LazyLock};

// Generated offline by scripts/emoji_catalog.py. Include variants and aliases.
static CATALOG: LazyLock<HashMap<&str, &str>> = LazyLock::new(|| {
    include_str!("emoji.tsv")
        .lines()
        .map(|line| line.split_once('\t').unwrap())
        .collect()
});

fn introduces_emoji(prefix: &str) -> bool {
    let end = prefix.trim_end_matches([' ', '\t', '.', ',', ':', ';']);
    let mut words = end.split_whitespace().rev();
    if !words.next().is_some_and(|w| w.eq_ignore_ascii_case("here")) {
        return false;
    }
    let mut noun = words.next();
    if noun.is_some_and(|w| w.eq_ignore_ascii_case("right")) {
        noun = words.next();
    }
    noun.is_some_and(|w| {
        matches!(
            w.to_ascii_lowercase().as_str(),
            "emoji" | "emotion" | "mog" | "emogi"
        )
    })
}

const MARKERS: &[&str] = &[
    "emoji",
    "émoji",
    "emogi",
    "mog",
    "ایموجی",
    "اموجی",
    "إيموجي",
    "ايموجي",
    "ئیمۆجی",
    "эмодзи",
    "емодзі",
    "絵文字",
    "表情",
    "이모지",
    "इमोजी",
    "ইমোজি",
    "อีโมจิ",
    "எமோஜி",
    "ემოჯი",
    "էմոջի",
    "אימוג׳י",
];
fn lookup(lang: &str, name: &str) -> Option<String> {
    crate::labels::lookup(lang, name).or_else(|| CATALOG.get(name).map(|s| s.to_string()))
}
pub fn expand_in(text: &str, lang: &str) -> String {
    let lower = text.to_ascii_lowercase();
    if !MARKERS.iter().any(|key| lower.contains(key))
        && !lower.contains("face")
        && !lower.contains("phase")
        && !lower.contains("emotion")
    {
        return text.into();
    }
    let parts = tokens(text);
    let mut out = String::new();
    let mut cursor = 0;
    for (i, marker) in parts.iter().enumerate() {
        let term = marker.text.trim_end_matches(['.', ',', '!', '?', ':', ';']);
        // TinyASR frequently renders the spoken suffix as "MOG".
        if marker.quoted {
            continue;
        }
        if marker.start < cursor {
            continue;
        }
        let suffix = MARKERS.contains(&term.to_lowercase().as_str());
        if suffix && marker.text == term && !text[cursor..marker.start].trim_end().ends_with("the")
        {
            let mut found = None;
            for token in parts.iter().skip(i + 1).take(16) {
                if token.quoted
                    || text[marker.end..token.start].contains(['.', '!', '?', '؟', '\n'])
                {
                    break;
                }
                let raw = text[marker.end..token.end].trim_start();
                let label = raw.trim_end_matches(['.', ',', '،', '!', '?', '؟', '؛']);
                if let Some(icon) = lookup(lang, &label.to_lowercase()) {
                    found = Some((token.end, icon, &raw[label.len()..]));
                }
            }
            if let Some((end, icon, punct)) = found {
                out.push_str(&text[cursor..marker.start]);
                out.push_str(&icon);
                if punct != "." {
                    out.push_str(punct)
                }
                cursor = end;
                continue;
            }
        }
        // Without a suffix, require a complete utterance or a punctuation-delimited phrase.
        let bare = !suffix
            && i > 0
            && (term.eq_ignore_ascii_case("face") || term.eq_ignore_ascii_case("phase"))
            && (i + 1 == parts.len()
                || marker.text.ends_with(['.', ',', '!', '?'])
                || text[marker.end..parts[i + 1].start].contains('\n'));
        if !suffix && !bare {
            // Some providers already return a literal emoji.
            let gap = &text[cursor..marker.start];
            if !term.is_ascii()
                && introduces_emoji(gap)
                && CATALOG.values().any(|icon| *icon == term)
            {
                out.push_str(gap.trim_end_matches([' ', '\t', '.', ',', ':', ';']));
                out.push_str(": ");
                cursor = marker.start;
            }
            continue;
        }
        for j in i.saturating_sub(13)..i {
            let start = parts[j].start;
            if start < cursor || parts[j].quoted {
                continue;
            }
            if bare
                && j > 0
                && !parts[j - 1].text.ends_with(['.', ',', '!', '?'])
                && !text[parts[j - 1].end..start].contains('\n')
            {
                continue;
            }
            let end = if bare {
                marker.start + term.len()
            } else {
                marker.start
            };
            let name = lower[start..end].trim_end();
            // Do not match across a sentence boundary.
            if name.contains(['.', '!', '?', '\n']) {
                continue;
            }
            let normalized;
            let name = if name.contains(['-', ':', ',', '’', '\'']) {
                normalized = name
                    .replace(['-', ':', ','], " ")
                    .replace(['’', '\''], "")
                    .split_whitespace()
                    .collect::<Vec<_>>()
                    .join(" ");
                &normalized
            } else {
                name
            };
            let Some(icon) = lookup(lang, name) else {
                continue;
            };
            if j > 0
                && matches!(
                    parts[j - 1].text.to_ascii_lowercase().as_str(),
                    "the"
                        | "a"
                        | "an"
                        | "this"
                        | "that"
                        | "my"
                        | "your"
                        | "say"
                        | "spell"
                        | "word"
                        | "phrase"
                )
            {
                break;
            }
            let gap = &text[cursor..start];
            if introduces_emoji(gap) {
                out.push_str(gap.trim_end_matches([' ', '\t', '.', ',', ':', ';']));
                out.push_str(": ");
            } else if cursor == 0 || !gap.chars().all(|c| matches!(c, ' ' | '\t' | ',' | '.')) {
                out.push_str(gap);
            }
            out.push_str(&icon);
            let punctuation = &marker.text[term.len()..];
            if punctuation != "." && punctuation != "," {
                out.push_str(punctuation);
            }
            cursor = marker.end;
            if text[cursor..].starts_with(char::is_alphanumeric) {
                out.push(' ');
            }
            break;
        }
    }
    out.push_str(&text[cursor..]);
    out
}

#[cfg(test)]
#[path = "../tests/unit/emoji.rs"]
mod tests;
