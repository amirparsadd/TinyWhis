/// Only interpret standalone layout commands. Keep mentions inside sentences literal.
pub fn layout(text: &str, lang: &str) -> String {
    let mut result = String::new();
    for piece in text.split_inclusive(['.', '!', '?', '؟', '\n']) {
        let phrase = piece.trim().trim_end_matches(['.', '!']).to_lowercase();
        let cmd = match (lang, phrase.as_str()) {
            ("en", "new paragraph")
            | ("fa", "پاراگراف جدید")
            | ("es", "nuevo párrafo")
            | ("fr", "nouveau paragraphe")
            | ("de", "neuer absatz") => Some("\n\n"),
            ("en", "new line")
            | ("fa", "خط بعد")
            | ("fa", "خط جدید")
            | ("es", "nueva línea")
            | ("fr", "nouvelle ligne")
            | ("de", "neue zeile") => Some("\n"),
            _ => None,
        };
        if let Some(br) = cmd {
            result.push_str(br)
        } else if result.ends_with('\n') {
            result.push_str(piece.trim_start_matches(' '))
        } else {
            result.push_str(piece)
        }
    }
    numbered(&result)
}
fn numbered(text: &str) -> String {
    let mut expected = 1;
    let mut start = 0;
    let mut out = String::new();
    for (i, c) in text.char_indices() {
        if !matches!(c,'1'..='9'|'۱'..='۹') || i == 0 || !text[..i].ends_with(' ') {
            continue;
        }
        let n = if c.is_ascii() {
            c as u32 - '0' as u32
        } else {
            c as u32 - '۰' as u32
        };
        if n != expected || !text[i + c.len_utf8()..].starts_with(". ") {
            continue;
        }
        if n == 1 && !text[..i].trim_end().ends_with(':') {
            continue;
        }
        out.push_str(&text[start..i - 1]);
        out.push('\n');
        start = i;
        expected += 1;
    }
    if expected < 3 {
        return text.to_string();
    }
    out.push_str(&text[start..]);
    out
}

use regex::{Captures, Regex};
use std::sync::LazyLock;

// Apply only within the current English utterance, before emoji expansion.
pub fn english(text: &str) -> String {
    static BREAK: LazyLock<Regex> = LazyLock::new(|| {
        Regex::new(r"(?im)(^|[.!?][ \t]*|[,;:][ \t]+)new[ \t]*(line|paragraph)\b[.,!:]?[ \t]*")
            .unwrap()
    });
    static EMAIL: LazyLock<Regex> = LazyLock::new(|| {
        Regex::new(
        r"(?i)\b([a-z0-9][a-z0-9_+-]*(?:\.[a-z0-9_+-]+)*(?: +[a-z0-9][a-z0-9_+-]*(?:\.[a-z0-9_+-]+)*){0,7}) +(?:at +|@ *)([a-z0-9-]+(?:(?:\.| +dot +)[a-z0-9-]+)*?(?:\.| +dot +)[a-z]{2,24}(?:(?:\.| +dot +)(?:uk|au|ir|nz|jp|in|br|za))?)\b").unwrap()
    });
    static QUOTE: LazyLock<Regex> = LazyLock::new(|| {
        Regex::new(
        r#"(?i)\b((?:he|she|i|you|they|we) +(?:said|asked|replied|(?:was|were) +like))[, :] +([^.!?\n“”"]+[.!?]?)"#).unwrap()
    });
    // Explicit, standalone naming commands only. Keep ordinary mentions literal.
    if let Some((style, words)) = text.trim_end_matches('.').split_once(" case ")
        && matches!(
            style.to_ascii_lowercase().as_str(),
            "camel" | "snake" | "kebab"
        )
        && (2..=6).contains(&words.split_whitespace().count())
        && words.chars().all(|c| c.is_ascii_alphanumeric() || c == ' ')
    {
        let style = style.to_ascii_lowercase();
        let mut result = String::new();
        for token in words.split_whitespace() {
            let mut word = token.to_ascii_lowercase();
            if !result.is_empty() {
                match style.as_str() {
                    "camel" => word[..1].make_ascii_uppercase(),
                    "snake" => result.push('_'),
                    _ => result.push('-'),
                }
            }
            result.push_str(&word);
        }
        return result;
    }
    static PATH: LazyLock<Regex> = LazyLock::new(|| {
        Regex::new(
        r"(?i)^(open|edit|read) ([a-z0-9_-]+(?: slash [a-z0-9_-]+)+) dot (r s|t s|j s|p y|swift|json|html|css)([.]?)$").unwrap()
    });
    if let Some(m) = PATH.captures(text) {
        return format!(
            "{} {}.{}{}",
            &m[1],
            m[2].to_ascii_lowercase().replace(" slash ", "/"),
            m[3].to_ascii_lowercase().replace(' ', ""),
            &m[4]
        );
    }
    let marked = punctuation(&crate::commands::layout(text), false);
    let lines = BREAK.replace_all(&marked, |m: &Captures| {
        let prefix = m[1].trim_end().trim_end_matches([',', ';', ':']);
        let br = if m[2].eq_ignore_ascii_case("paragraph") {
            "\n\n"
        } else {
            "\n"
        };
        format!("{prefix}{br}")
    });
    let addresses = EMAIL.replace_all(&lines, |m: &Captures| {
        let local = &m[1];
        if matches!(
            local
                .split_whitespace()
                .next_back()
                .unwrap_or("")
                .to_ascii_lowercase()
                .as_str(),
            "me" | "you"
                | "us"
                | "look"
                | "available"
                | "visit"
                | "website"
                | "online"
                | "site"
                | "is"
                | "it"
                | "here"
                | "page"
                | "more"
                | "details"
        ) {
            return m[0].to_owned();
        }
        if local.to_ascii_lowercase().ends_with(" work")
            && !local.to_ascii_lowercase().contains(" plus ")
        {
            return m[0].to_owned();
        }
        let mut start = 0;
        for (i, word) in local.match_indices(' ') {
            let prev = local[..i].split_whitespace().next_back().unwrap_or("");
            if matches!(
                prev.to_ascii_lowercase().as_str(),
                "is" | "to"
                    | "me"
                    | "at"
                    | "email"
                    | "address"
                    | "contact"
                    | "reach"
                    | "send"
                    | "on"
                    | "write"
                    | "it's"
                    | "here"
                    | "use"
                    | "now"
            ) {
                start = i + word.len();
            }
        }
        let name = local[start..]
            .to_ascii_lowercase()
            .replace(" dot ", ".")
            .replace(" underscore ", "_")
            .replace(" dash ", "-")
            .replace(" plus ", "+")
            .replace(' ', "");
        let domain = m[2].to_ascii_lowercase().replace(" dot ", ".");
        if name.is_empty()
            || name.ends_with('.')
            || name.contains("..")
            || name.len() > 64
            || !domain.contains('.')
        {
            return m[0].to_owned();
        }
        format!("{}{name}@{domain}", &local[..start])
    });
    QUOTE
        .replace_all(&addresses, |m: &Captures| {
            let speech = m[2].trim_end();
            if speech.is_empty() || speech.starts_with(['‘', '\'']) {
                return m[0].to_owned();
            }
            let mut words = speech.chars();
            let first = words.next().unwrap().to_uppercase();
            format!(
                "{}, “{first}{}”{}",
                &m[1],
                words.as_str(),
                &m[2][speech.len()..]
            )
        })
        .into_owned()
}

fn punctuation(text: &str, shell: bool) -> String {
    static MARKS: LazyLock<Regex> = LazyLock::new(|| {
        Regex::new(
        r"(?i)\b(quotation marks?|double quotes?|open quote|close quote|exclamation (?:mark|point)|questions? mark|full stop|semicolon|colon|comma|open parenthesis|close parenthesis|open bracket|close bracket|open brace|close brace|ellipsis|em dash|en dash|percent sign|ampersand|plus sign|equals sign|open backtick|close backtick)\b[.,!?:;]?").unwrap()
    });
    let mut out = String::new();
    let mut pos = 0;
    let mut quoted = false;
    for m in MARKS.captures_iter(text) {
        let span = m.get(0).unwrap();
        let gap = &text[pos..span.start()];
        let prev = gap
            .split_whitespace()
            .next_back()
            .unwrap_or("")
            .to_ascii_lowercase();
        if !shell
            && !quoted
            && matches!(
                prev.as_str(),
                "a" | "an"
                    | "the"
                    | "that"
                    | "this"
                    | "my"
                    | "say"
                    | "word"
                    | "called"
                    | "in"
                    | "use"
                    | "add"
                    | "with"
                    | "what"
            )
        {
            continue;
        }
        let key = m[1].to_ascii_lowercase();
        let mark = match key.as_str() {
            "question mark" | "questions mark" => "?",
            "exclamation mark" | "exclamation point" => "!",
            "full stop" => ".",
            "colon" => ":",
            "semicolon" => ";",
            "comma" => ",",
            "open bracket" => "[",
            "close bracket" => "]",
            "open brace" => "{",
            "close brace" => "}",
            "open backtick" | "close backtick" => "`",
            "ellipsis" => "…",
            "em dash" => " —",
            "en dash" => " –",
            "percent sign" => "%",
            "ampersand" => " &",
            "plus sign" => " +",
            "equals sign" => " =",
            "open parenthesis" => "(",
            "close parenthesis" => ")",
            _ => {
                quoted = match key.as_str() {
                    "open quote" => true,
                    "close quote" => false,
                    _ => !quoted,
                };
                if shell {
                    "\""
                } else if quoted {
                    "“"
                } else {
                    "”"
                }
            }
        };
        let open = matches!(mark, "(" | "“" | "[" | "{")
            || key == "open backtick"
            || (mark == "\"" && quoted);
        out.push_str(gap.trim_end_matches([' ', ',', '.', ':', ';', '!', '?']));
        if open && !out.is_empty() && !out.ends_with([' ', '\n']) {
            out.push(' ');
        }
        out.push_str(mark);
        pos = span.end();
        if open {
            pos = text.len() - text[pos..].trim_start_matches(' ').len();
        } else if text[pos..].starts_with(char::is_alphanumeric) {
            out.push(' ');
        }
    }
    out.push_str(&text[pos..]);
    out
}

pub fn terminal(text: &str) -> String {
    let line = text.split_whitespace().collect::<Vec<_>>().join(" ");
    let clean = if [" .", "..", "/."]
        .iter()
        .any(|suffix| line.ends_with(suffix))
    {
        line.as_str()
    } else {
        line.strip_suffix(['.', ',', '!', '?']).unwrap_or(&line)
    };
    let compact = clean.replace([' ', '.'], "").to_ascii_lowercase();
    if !clean.ends_with('.')
        && matches!(
            compact.as_str(),
            "pwd"
                | "ls"
                | "cd"
                | "whoami"
                | "ps"
                | "df"
                | "du"
                | "top"
                | "git"
                | "npm"
                | "cat"
                | "echo"
        )
    {
        return compact;
    }
    let line = punctuation(clean, true)
        .replace(['“', '”'], "\"")
        .replace(['‘', '’'], "'");
    let (cmd, args) = line.split_once(' ').unwrap_or((&line, ""));
    let lower = cmd.to_ascii_lowercase();
    if matches!(
        lower.as_str(),
        "echo"
            | "cd"
            | "ls"
            | "cat"
            | "pwd"
            | "git"
            | "npm"
            | "python"
            | "python3"
            | "cargo"
            | "node"
            | "mkdir"
            | "touch"
            | "grep"
            | "find"
            | "printf"
            | "which"
            | "open"
            | "brew"
            | "curl"
            | "head"
            | "tail"
            | "man"
            | "wc"
            | "sort"
            | "go"
            | "docker"
            | "pip"
            | "make"
            | "whoami"
            | "env"
            | "date"
            | "history"
            | "clear"
    ) {
        static FLAG: LazyLock<Regex> =
            LazyLock::new(|| Regex::new(r"(?i)(^| )dash dash ([a-z][a-z0-9-]*)\b").unwrap());
        if !matches!(lower.as_str(), "echo" | "printf") && !args.contains(['\\', '\'', '"', '`']) {
            let args = FLAG.replace_all(args, |m: &Captures| {
                format!("{}--{}", &m[1], m[2].to_ascii_lowercase())
            });
            return format!("{lower} {args}").trim_end().to_owned();
        }
        return format!("{lower} {args}").trim_end().to_owned();
    }
    line
}

#[cfg(test)]
#[path = "../tests/unit/format.rs"]
mod tests;
