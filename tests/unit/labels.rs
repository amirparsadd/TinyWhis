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
    for (code, &(start, len)) in INDEX.iter() {
        let rows = unpack(&DATA[start..start + len]);
        assert_eq!(rows.split('\n').count(), ICONS.lines().count(), "{code}");
        assert!(!Labels::load(code).names.is_empty(), "{code}");
    }
}
