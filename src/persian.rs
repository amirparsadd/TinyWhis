// Shared by the desktop worker and the Android decoder.
use regex::{Captures, Match, Regex};
use std::sync::LazyLock;

fn value(word: &str) -> Option<u64> {
    Some(match word {
        "صفر" => 0,
        "یک" => 1,
        "دو" => 2,
        "سه" => 3,
        "چهار" => 4,
        "پنج" => 5,
        "شش" => 6,
        "هفت" => 7,
        "هشت" => 8,
        "نه" => 9,
        "ده" => 10,
        "یازده" => 11,
        "دوازده" => 12,
        "سیزده" => 13,
        "چهارده" => 14,
        "پانزده" => 15,
        "شانزده" => 16,
        "هفده" => 17,
        "هجده" => 18,
        "نوزده" => 19,
        "بیست" => 20,
        "سی" => 30,
        "چهل" => 40,
        "پنجاه" => 50,
        "شصت" => 60,
        "هفتاد" => 70,
        "هشتاد" => 80,
        "نود" => 90,
        "صد" | "یکصد" => 100,
        "دویست" => 200,
        "سیصد" => 300,
        "چهارصد" => 400,
        "پانصد" => 500,
        "ششصد" => 600,
        "هفتصد" => 700,
        "هشتصد" => 800,
        "نهصد" => 900,
        "هزار" => 1_000,
        "میلیون" => 1_000_000,
        "میلیارد" => 1_000_000_000,
        _ if word.len() <= 3 && !word.starts_with('0') => word.parse().ok()?,
        _ => return None,
    })
}

// TinyASR sometimes mixes numerals and words in one number, e.g. «۲۰ و سه».
// Only combine descending place values. Preserve lists such as «۲ و ۳».
fn cardinal(text: &str, words: &[Match<'_>]) -> Option<(u64, usize)> {
    let mut group = value(words[0].as_str())?;
    let mut total = 0;
    let mut scale = u64::MAX;
    let mut count = 1;
    if group >= 1000 {
        scale = group;
        total = group;
        group = 0;
    }
    while let Some(next) = words.get(count) {
        let prev = words[count - 1];
        let gap = &text[prev.end()..next.start()];
        let Some(n) = value(next.as_str()) else { break };
        if gap == " " && n >= 1000 && n < scale && group > 0 {
            total += group * n;
            scale = n;
            group = 0;
        } else if gap == " و "
            && n > 0
            && n < 1000
            && !(prev.as_str().is_ascii() && next.as_str().is_ascii())
            && (group == 0 && total > 0
                || group > 0 && group % 100 == 0 && n < 100
                || group >= 20 && group % 10 == 0 && n < 10)
        {
            group += n;
        } else {
            break;
        }
        count += 1;
    }
    Some((total + group, count))
}

// Keep the indefinite article «یک» and the negative «نه» unless the
// surrounding words suggest a count, a time, or a sequence of digits.
fn numeric_context(text: &str, words: &[Match<'_>], i: usize) -> bool {
    let word = words[i];
    let prev = i.checked_sub(1).map(|p| words[p].as_str()).unwrap_or("");
    let next = words.get(i + 1).map(|w| w.as_str()).unwrap_or("");
    if word.as_str() == "نه" && value(prev).is_none() && text[word.end()..].starts_with(['،', ','])
    {
        return false;
    }
    value(prev).is_some()
        || value(next).is_some()
        || matches!(
            prev,
            "عدد" | "ساعت" | "شماره" | "صفحه" | "کد" | "فصل" | "بخش"
        )
        || matches!(
            next,
            "تا" | "نفر" | "درصد" | "تومان" | "کیلو" | "متر" | "دقیقه" | "ثانیه"
        )
        || (word.as_str() == "یک" && words.len() == 1)
}

fn numbers(text: &str) -> String {
    static WORD: LazyLock<Regex> =
        LazyLock::new(|| Regex::new(r"[0-9]+(?:[.,٫٬][0-9]+)+|\w+").unwrap());
    let words: Vec<_> = WORD.find_iter(text).filter(|m| m.as_str() != "و").collect();
    let mut out = String::new();
    let mut pos = 0;
    let mut i = 0;
    while i < words.len() {
        let word = words[i];
        // Preserve the scale of decimals and already grouped amounts (۲٫۵ میلیون).
        if matches!(word.as_str(), "میلیون" | "میلیارد")
            || word.as_str() == "هزار"
                && i > 0
                && words[i - 1]
                    .as_str()
                    .ends_with(|c: char| c.is_ascii_digit())
        {
            i += 1;
            continue;
        }
        let Some((number, count)) = cardinal(text, &words[i..]) else {
            i += 1;
            continue;
        };
        if count == 1
            && (word.as_str().is_ascii()
                || matches!(word.as_str(), "یک" | "نه") && !numeric_context(text, &words, i))
        {
            i += 1;
            continue;
        }
        out.push_str(&text[pos..word.start()]);
        out.push_str(&number.to_string());
        i += count;
        pos = words[i - 1].end();
    }
    out.push_str(&text[pos..]);
    out
}

fn digits(text: &str) -> String {
    // Match phones before individual digits. A long price or order number
    // alone isn't evidence of a phone number.
    static SPAN: LazyLock<Regex> = LazyLock::new(|| {
        Regex::new(concat!(
            r"(?P<phone>(?:\+|\b00)[ ()-]*[1-9](?:[ ()–-]*[0-9]){6,14}\b|",
            r"\b0[ ،]+[1-9](?:[ ،]+[0-9]){9}\b|",
            r"\b(?:0[ ()-]*[1-9]|989|9)(?:[ ()–-]*[0-9]){9}\b|",
            r"(?P<label>\b(?:تلفن|موبایل|تماس|همراه|شماره‌ام)(?: من)?[ :]+)(?:0[ ،]+[1-9](?:[ ،]+[0-9]){9}|[0-9](?:[ ()–-]*[0-9]){2,10})\b)",
            r"|[0-9]+"
        ))
        .unwrap()
    });
    SPAN.replace_all(text, |m: &Captures| {
        if let Some(phone) = m.name("phone") {
            let label = m.name("label").map_or("", |v| v.as_str());
            let raw = &phone.as_str()[label.len()..];
            if raw.contains('،') || raw.split(' ').filter(|s| s.len() == 1).count() >= 5 {
                return format!("{label}{}", raw.replace(['،', ' '], ""));
            }
            return phone.as_str().to_owned();
        }
        m[0].bytes()
            .map(|b| char::from_u32('۰' as u32 + u32::from(b - b'0')).unwrap())
            .collect()
    })
    .into_owned()
}

fn prose(text: &str) -> String {
    static VERB: LazyLock<Regex> = LazyLock::new(|| {
        // Require an inflection on attached present stems so میدان stays intact.
        Regex::new(concat!(
            r"\b(ن?می)(?: +([آ-غف-يپچژکگی]+)|(",
            r"(?:خواب|رو|توان|دان|خواه|خوا|بین|گوی|کن|شو|خور|نویس|خوان|آی|آ|گ|ش|خون|دون)(?:م|ی|د|یم|ید|ند|ن|ه)|",
            r"(?:رفت|گفت|کرد|شد|آمد|خوابید|دید|خواست|نوشت|خواند)(?:م|ی|یم|ید|ند|ن)?))\b"
        )).unwrap()
    });
    static SUFFIX: LazyLock<Regex> = LazyLock::new(|| {
        Regex::new(r"([آ-غف-يپچژکگی]) +(ها|های|هایی|هایم|هایت|هایش|هایمان|هایتان|هایشان|تر|ترین)\b")
            .unwrap()
    });
    let joined = VERB.replace_all(text, "${1}\u{200c}$2$3");
    let joined = SUFFIX.replace_all(&joined, "${1}\u{200c}$2");
    let ascii: String = joined
        .chars()
        .map(|c| match c {
            '۰'..='۹' | '٠'..='٩' => char::from_digit(c as u32 & 15, 10).unwrap(),
            _ => c,
        })
        .collect();
    digits(&numbers(&ascii))
}

pub fn format(text: &str) -> String {
    static PROTECTED: LazyLock<Regex> = LazyLock::new(|| {
        Regex::new(r"(?i)https?://\S+|www\.\S+|\S+@\S+|`[^`\n]*`|\b[a-z_][a-z0-9_.-]*[0-9][a-z0-9_.-]*\b|\b[0-9]+(?:\.[0-9]+){2,}\b").unwrap()
    });
    let mut out = String::new();
    let mut pos = 0;
    for m in PROTECTED.find_iter(text) {
        out.push_str(&prose(&text[pos..m.start()]));
        out.push_str(m.as_str());
        pos = m.end();
    }
    out.push_str(&prose(&text[pos..]));
    out
}

#[cfg(test)]
#[path = "../tests/unit/persian.rs"]
mod tests;
