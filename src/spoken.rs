// Keep original byte offsets so punctuation, spacing and paragraph breaks outside
// a spoken command survive. A recognizer can omit the space after a sentence.
pub(crate) struct Token<'a> {
    pub start: usize,
    pub end: usize,
    pub text: &'a str,
    pub quoted: bool,
}

pub(crate) fn tokens(text: &str) -> Vec<Token<'_>> {
    let mut result = Vec::new();
    let mut start = 0;
    let mut quoted = false;
    for (i, c) in text.char_indices() {
        let end = i + c.len_utf8();
        let boundary = c.is_whitespace()
            || (matches!(c, '.' | '!' | '?')
                && text[end..].starts_with(char::is_alphanumeric)
                && !(c == '.'
                    && text[..i].ends_with(|c: char| c.is_ascii_digit())
                    && text[end..].starts_with(|c: char| c.is_ascii_digit())));
        if !boundary && end < text.len() {
            continue;
        }
        let stop = if c.is_whitespace() { i } else { end };
        if start < stop {
            let raw = &text[start..stop];
            let mut protected = quoted;
            for mark in raw.chars() {
                match mark {
                    '«' | '“' => quoted = true,
                    '»' | '”' => quoted = false,
                    '"' | '`' => quoted = !quoted,
                    _ => continue,
                }
                protected = true;
            }
            result.push(Token {
                start,
                end: stop,
                text: raw,
                quoted: protected,
            });
        }
        start = end;
    }
    result
}
