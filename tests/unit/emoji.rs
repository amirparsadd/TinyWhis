use super::*;
fn expand(text: &str) -> String {
    expand_in(text, "en")
}
#[test]
fn local_labels() {
    for (lang, input, expected) in [
        ("fa", "سلام، ایموجی قلب.", "سلام، ❤️"),
        ("fa", "قلب ایموجی", "❤️"),
        ("fr", "émoji cœur", "❤️"),
        ("es", "corazón emoji", "❤️"),
        ("de", "Emoji Herz", "❤️"),
        ("ja", "絵文字 ハート", "❤️"),
        ("ar-EG", "إيموجي قلب", "❤️"),
        ("fa", "«ایموجی قلب»", "«ایموجی قلب»"),
        ("tt", "эмодзи йөрәк", "❤️"),
    ] {
        assert_eq!(expand_in(input, lang), expected);
    }
}
#[test]
fn spoken_emoji() {
    for (input, expected) in [
        (
            "I love it. Heart emoji. Heart emoji. Boom!",
            "I love it. ❤️❤️ Boom!",
        ),
        (
            "Heart MOG, Red Heart MOG, Fire MOG, Thumbs up MOG.",
            "❤️❤️🔥👍",
        ),
        (
            "Iran flag emoji.Boom! Easter Island emoji.Another thing. Sad face.Didn't work.",
            "🇮🇷 Boom! 🗿 Another thing. 😢 Didn't work.",
        ),
        ("Iranian flag MOG, Moai emoji. Sad phase.", "🇮🇷🗿😢"),
        (
            "I’m gonna just use an emoji right here. Sad face.",
            "I’m gonna just use an emoji right here: 😢",
        ),
        (
            "An emotion right here, happy emoji.",
            "An emotion right here: 😊",
        ),
        ("I work right here. Pizza emoji.", "I work right here. 🍕"),
        (
            "Happy face. Happy emoji. Japan flag emoji. Dog emoji.",
            "😊😊🇯🇵🐕",
        ),
        ("Thumbs up medium-dark skin tone emoji.", "👍🏾"),
        ("Sad face emoji.", "😢"),
        ("Sad face", "😢"),
        ("Happy face.", "😊"),
        ("Use an emoji right here. 😢", "Use an emoji right here: 😢"),
        (
            "I drew a sad face. Sad face paint.",
            "I drew a sad face. Sad face paint.",
        ),
        (
            "“Sad face.” The Iran flag emoji.",
            "“Sad face.” The Iran flag emoji.",
        ),
        ("Thanks heart emoji!", "Thanks ❤️!"),
        ("Heart emoji.\n\nBroken heart emoji.", "❤️\n\n💔"),
        ("I love the heart emoji.", "I love the heart emoji."),
        ("Say “heart emoji”.", "Say “heart emoji”."),
        ("Heart. Fire. Rocket. MOG.", "Heart. Fire. Rocket. MOG."),
        ("Unknown emoji. Heart eyes emoji.", "Unknown emoji. 😍"),
    ] {
        assert_eq!(expand(input), expected);
    }
}
#[test]
fn catalog_coverage() {
    use std::collections::HashSet;
    let mut missing: HashSet<_> = CATALOG.values().copied().collect();
    for (&name, &icon) in CATALOG.iter() {
        if expand(&format!("{name} emoji")) == icon {
            missing.remove(icon);
        }
    }
    assert!(missing.is_empty(), "{missing:?}");
}
