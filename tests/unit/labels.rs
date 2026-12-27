use super::*;
#[test]
fn every_speech_locale_has_labels() {
    let packs: HashMap<String, String> =
        serde_json::from_str(include_str!("../../src/packs.json")).unwrap();
    for lang in packs.keys() {
        if lang != "en" {
            assert!(INDEX.contains_key(locale(lang)), "{lang}");
        }
    }
    for code in INDEX.keys() {
        assert!(!Labels::load(code).names.is_empty(), "{code}");
    }
}
