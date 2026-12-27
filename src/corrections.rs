use crate::spoken::tokens;
// Resolve explicit backtracking within this utterance only.
fn word(s: &str) -> &str {
    s.trim_end_matches([',', '.', '!', ';', ':', '،'])
}

fn number(s: &str) -> Option<String> {
    if !s.is_empty() && s.bytes().all(|b| b.is_ascii_digit()) {
        return Some(s.to_owned());
    }
    "zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen twenty"
        .split_whitespace().position(|w| w.eq_ignore_ascii_case(s)).map(|n| n.to_string())
}

pub fn preview(text: &str) -> String {
    let lower = text.to_ascii_lowercase();
    if !["mean", "know", "scratch", "make that", "sorry", "actually"]
        .iter()
        .any(|cue| lower.contains(cue))
    {
        return text.to_owned();
    }
    let parts = tokens(text);
    let at = |i: usize, expected: &str| {
        parts
            .get(i)
            .is_some_and(|p| word(p.text).eq_ignore_ascii_case(expected))
    };
    let mut output = String::new();
    let mut cursor = 0;
    let mut i = 1;
    let mut last_edit = None;
    while i + 1 < parts.len() {
        let begin = i;
        i += 1;
        let mut j = begin;
        if at(j, "oh") {
            j += 1;
        }
        let wait = at(j, "wait");
        if wait {
            j += 1;
        }
        let no = at(j, "no");
        if no {
            j += 1;
        }
        let explicit = (wait || no) && at(j, "i");
        let know = explicit && at(j + 1, "know");
        let prior = &parts[begin - 1];
        let paused = prior.text.ends_with([',', '.', '!', ';']);
        let end = if explicit && (at(j + 1, "mean") || at(j + 1, "meant") || (wait && know))
            || (at(j, "scratch") || at(j, "make")) && at(j + 1, "that") && paused
        {
            j + 2
        } else if (at(j, "sorry") || at(j, "actually")) && paused {
            j + 1
        } else {
            continue;
        };
        if end >= parts.len() || parts[begin - 1..=end].iter().any(|t| t.quoted) {
            continue;
        }
        let old = word(prior.text);
        let next = parts[end].text;
        let new = word(next);
        let suffix = &next[new.len()..];
        let day = |s: &str| {
            matches!(
                s.to_ascii_lowercase().as_str(),
                "monday"
                    | "tuesday"
                    | "wednesday"
                    | "thursday"
                    | "friday"
                    | "saturday"
                    | "sunday"
                    | "today"
                    | "tomorrow"
                    | "yesterday"
            )
        };
        let same_kind = (day(old) && day(new)) || (number(old).is_some() && number(new).is_some());
        if !explicit && (!same_kind || matches!(old.to_lowercase().as_str(), "not" | "never")) {
            continue;
        }
        if know {
            // "I know" is ambiguous. Only accept it after an equation and
            // before a standalone number, never in "I know four people".
            if begin < 3
                || !(at(begin - 2, "is") || at(begin - 2, "equals") || at(begin - 2, "="))
                || number(word(parts[begin - 3].text)).is_none()
                || !suffix.starts_with(['.', '!'])
            {
                continue;
            }
        }
        let replacement = match (number(old), number(new)) {
            (Some(_), Some(n)) if old.bytes().all(|b| b.is_ascii_digit()) => n,
            (Some(_), Some(_)) => new.to_owned(),
            (None, None)
                if !know
                    && (!suffix.is_empty() || same_kind || end + 1 == parts.len())
                    && !old.is_empty()
                    && !new.is_empty()
                    && old.chars().chain(new.chars()).all(char::is_alphabetic)
                    && !matches!(
                        old.to_lowercase().as_str(),
                        "oh" | "wait"
                            | "no"
                            | "said"
                            | "say"
                            | "says"
                            | "word"
                            | "answer"
                            | "is"
                            | "was"
                            | "it"
                            | "that"
                    )
                    && !matches!(
                        new.to_lowercase().as_str(),
                        "it" | "that" | "the" | "i" | "you" | "we" | "this" | "what"
                    ) =>
            {
                new.to_owned()
            }
            _ => continue,
        };
        if prior.start < cursor {
            if let Some(offset) = last_edit {
                output.truncate(offset);
            }
        } else {
            output.push_str(&text[cursor..prior.start]);
        }
        last_edit = Some(output.len());
        output.push_str(&replacement);
        output.push_str(suffix);
        cursor = parts[end].end;
        if suffix.ends_with('.') && text[cursor..].starts_with(char::is_alphanumeric) {
            output.push(' ');
        }
        i = end + 1;
    }
    output.push_str(&text[cursor..]);
    output
}

#[cfg(test)]
#[path = "../tests/unit/corrections.rs"]
mod tests;
