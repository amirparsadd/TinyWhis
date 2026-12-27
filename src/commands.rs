use regex::{Captures, Regex};
use std::sync::LazyLock;

// Require a command at a sentence boundary so prose can discuss these words.
pub fn layout(text: &str) -> String {
    static COMMAND: LazyLock<Regex> = LazyLock::new(|| {
        Regex::new(
      r"(?im)(^|[.!?:]\s+)(bullet point|next bullet|numbered item|next item|new heading|check box|checked box|new paragraph|line break)\b[.:,]?[ \t]*").unwrap()
    });
    let mut number = 0;
    COMMAND
        .replace_all(text, |m: &Captures| {
            let lead = m[1].trim_end_matches([' ', '\t']);
            let key = m[2].to_ascii_lowercase();
            let marker = match key.as_str() {
                "bullet point" | "next bullet" => "- ".to_string(),
                "numbered item" | "next item" => {
                    number += 1;
                    format!("{number}. ")
                }
                "new heading" => "## ".into(),
                "check box" => "- [ ] ".into(),
                "checked box" => "- [x] ".into(),
                "new paragraph" => return format!("{lead}\n\n"),
                _ => return format!("{lead}\n"),
            };
            if lead.is_empty() {
                marker
            } else {
                format!("{lead}\n{marker}")
            }
        })
        .into_owned()
}

#[cfg(test)]
#[path = "../tests/unit/commands.rs"]
mod tests;
