use std::collections::HashMap;
pub struct Dictionary {
    pub hints: Vec<String>,
    aliases: HashMap<String, String>,
    longest: usize,
}
fn bound(c: char) -> bool {
    c.is_alphanumeric()
        || matches!(c,'_'|'@'|'/'|'\u{200c}'|'\u{200d}'|'\u{300}'..='\u{36f}'|'\u{64b}'..='\u{65f}')
}
impl Dictionary {
    pub fn parse(input: &str) -> Result<Self, String> {
        let mut hints = vec![];
        let mut aliases = HashMap::new();
        for (i, line) in input.lines().enumerate() {
            if line.trim().is_empty() {
                continue;
            }
            let fields: Vec<_> = line.split('|').map(str::trim).collect();
            let name = fields[0];
            for key in fields {
                if key.is_empty()
                    || key.chars().count() > 80
                    || !key.chars().any(char::is_alphanumeric)
                    || key.chars().any(char::is_control)
                {
                    return Err(format!(
                        "Check dictionary line {} (1–80 characters per phrase)",
                        i + 1
                    ));
                }
                if let Some(old) = aliases.insert(key.to_lowercase(), name.to_owned())
                    && old != name
                {
                    return Err(format!("Conflicting spelling on line {}", i + 1));
                }
            }
            if !hints.iter().any(|x| x == name) {
                hints.push(name.to_owned())
            }
        }
        // Match common spacing differences for multiword and CamelCase names.
        // Never override a user-supplied alias or resolve an ambiguous spelling.
        let mut inferred = HashMap::new();
        for name in &hints {
            let mut spaced = String::new();
            let mut lower = false;
            for c in name.chars() {
                if c.is_uppercase() && lower {
                    spaced.push(' ');
                }
                lower = c.is_lowercase();
                spaced.push(c);
            }
            let lower = name.to_lowercase();
            let mut keys = vec![
                spaced.to_lowercase(),
                lower.replace([' ', '-'], ""),
                lower.replace('-', " "),
            ];
            if (2..=6).contains(&name.len()) && name.bytes().all(|c| c.is_ascii_uppercase()) {
                keys.push(
                    lower
                        .chars()
                        .map(|c| c.to_string())
                        .collect::<Vec<_>>()
                        .join(" "),
                );
            }
            keys.sort();
            keys.dedup();
            for key in keys {
                if (key.len() >= 5 || key.contains(' ')) && !aliases.contains_key(&key) {
                    inferred
                        .entry(key)
                        .and_modify(|v: &mut Option<String>| *v = None)
                        .or_insert_with(|| Some(name.clone()));
                }
            }
        }
        aliases.extend(inferred.into_iter().filter_map(|(k, v)| v.map(|v| (k, v))));
        let longest = aliases.keys().map(String::len).max().unwrap_or(0);
        // File order tracks edits. Keep the decoder budget independent of library size.
        hints.reverse();
        hints.truncate(32);
        Ok(Self {
            hints,
            aliases,
            longest,
        })
    }
    pub fn apply(&self, input: &str) -> String {
        let mut out = String::new();
        let mut i = 0;
        while i < input.len() {
            let rest = &input[i..];
            if !input[..i].chars().next_back().is_some_and(bound) && self.longest > 0 {
                let mut hit = None;
                for (offset, ch) in rest.char_indices() {
                    let end = offset + ch.len_utf8();
                    if end > self.longest || ch == '\n' {
                        break;
                    }
                    let after = &rest[end..];
                    if after.starts_with(bound)
                        || after
                            .strip_prefix('.')
                            .is_some_and(|s| s.starts_with(bound))
                    {
                        continue;
                    }
                    if let Some(value) = self.aliases.get(&rest[..end].to_lowercase()) {
                        hit = Some((end, value));
                    }
                }
                if let Some((end, value)) = hit {
                    out.push_str(value);
                    i += end;
                    continue;
                }
            }
            let c = rest.chars().next().unwrap();
            out.push(c);
            i += c.len_utf8()
        }
        out
    }
}
pub fn clean(text: &str, lang: &str, dict: &Dictionary) -> String {
    let weights: HashMap<String, f64> = serde_json::from_str(include_str!("fillers.json")).unwrap();
    let weight = |k: &str| weights.get(k).copied().unwrap_or_default();
    let filtered = text
        .split('\n')
        .map(|line| {
            if line.contains(['«', '»', '“', '”', '"', '`']) {
                return line.to_string();
            }
            let mut tokens: Vec<String> = line.split(' ').map(str::to_string).collect();
            let mut remove = vec![];
            for (i, word) in tokens.iter().enumerate() {
                let w = word.trim_end_matches([',', '،', '.']).to_lowercase();
                if !(match lang {
                    "en" => {
                        matches!(w.as_str(), "um" | "uh" | "erm")
                            || (w == "ah"
                                && i > 0
                                && tokens[i - 1].ends_with(',')
                                && word.ends_with(','))
                    }
                    "fa" => matches!(w.as_str(), "امم" | "اممم" | "اِ"),
                    _ => false,
                }) || dict.aliases.contains_key(&w)
                {
                    continue;
                }
                let prev = if i == 0 {
                    "^".into()
                } else {
                    tokens[i - 1].trim_end_matches([',', '،']).to_lowercase()
                };
                if matches!(
                    prev.as_str(),
                    "word" | "term" | "say" | "spell" | "کلمهٔ" | "واژهٔ" | "بگو" | "بنویس"
                ) {
                    continue;
                }
                if lang == "en"
                    && word.ends_with('.')
                    && matches!(w.as_str(), "um" | "uh" | "erm")
                    && ((i == 0 && tokens.len() > 1) || (i > 0 && tokens[i - 1].ends_with(',')))
                {
                    remove.push(i);
                    continue;
                }
                let Some(next) = tokens.get(i + 1) else {
                    continue;
                };
                let mut score = weight("bias")
                    + weight(&format!("lang={lang}"))
                    + weight(&format!("left={prev}"))
                    + weight(&format!("right={}", next.to_lowercase()));
                if i == 0 {
                    score += weight("start")
                }
                if word.ends_with([',', '،']) {
                    score += weight("comma")
                }
                if line.ends_with('!') {
                    score += weight("exclaim")
                }
                if score >= (0.65f64 / 0.35).ln() {
                    remove.push(i)
                }
            }
            for i in remove.into_iter().rev() {
                if i > 0 && tokens[i].ends_with('.') && tokens[i - 1].ends_with(',') {
                    tokens[i - 1].pop();
                    tokens[i - 1].push('.');
                }
                if i > 0 && tokens[i].ends_with([',', '،']) && tokens[i - 1].ends_with([',', '،'])
                {
                    tokens[i - 1].pop();
                }
                tokens.remove(i);
                if i == 0
                    && lang == "en"
                    && !tokens.is_empty()
                    && tokens[0].starts_with(|c: char| c.is_ascii_lowercase())
                {
                    tokens[0][..1].make_ascii_uppercase()
                }
            }
            tokens.join(" ")
        })
        .collect::<Vec<_>>()
        .join("\n");
    if lang == "en" {
        crate::corrections::preview(&filtered)
    } else {
        filtered
    }
}

#[cfg(test)]
#[path = "../tests/unit/text.rs"]
mod tests;
