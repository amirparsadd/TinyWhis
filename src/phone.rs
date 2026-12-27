use regex::{Captures, Regex};
use std::{collections::HashMap, sync::LazyLock};
type Rules = HashMap<String, Vec<(String, String)>>;
static RULES: LazyLock<Rules> =
    LazyLock::new(|| serde_json::from_str(include_str!("phones.json")).unwrap());

pub fn international(input: &str) -> String {
    static NUMBER: LazyLock<Regex> = LazyLock::new(|| {
        Regex::new(r"(?i)(?:\bplus +|\+) *[0-9۰-۹٠-٩](?:[ ,()–-]*[0-9۰-۹٠-٩]){6,}").unwrap()
    });
    NUMBER
        .replace_all(input, |m: &Captures| {
            let raw = &m[0];
            let start = m.get(0).unwrap().start();
            if input[..start].ends_with(char::is_alphanumeric) {
                return raw.to_owned();
            }
            let digits: String = raw
                .chars()
                .filter_map(|c| match c {
                    '0'..='9' => Some(c),
                    '۰'..='۹' | '٠'..='٩' => char::from_digit(c as u32 & 15, 10),
                    _ => None,
                })
                .collect();
            if digits.len() > 15 {
                return raw.to_owned();
            }
            for n in 1..=3 {
                let (code, local) = digits.split_at(n);
                let Some(rules) = RULES.get(code) else {
                    continue;
                };
                for (prefix, pattern) in rules {
                    if !Regex::new(&format!("^(?:{prefix})"))
                        .unwrap()
                        .is_match(local)
                    {
                        continue;
                    }
                    if let Some(groups) =
                        Regex::new(&format!("^{pattern}$")).unwrap().captures(local)
                    {
                        let parts = groups
                            .iter()
                            .skip(1)
                            .flatten()
                            .map(|g| g.as_str())
                            .collect::<Vec<_>>();
                        if parts.concat() == local {
                            return format!("+{code} {}", parts.join(" "));
                        }
                    }
                }
            }
            raw.to_owned()
        })
        .into_owned()
}

#[cfg(test)]
#[path = "../tests/unit/phone.rs"]
mod tests;
