use super::*;

#[test]
fn boundaries() {
    let d = Dictionary::parse(
        "Medalia | medallia | me dalia\nMedalia Labs | me dalia labs\nTinyWhis | tiny whiz",
    )
    .unwrap();
    assert_eq!(
        d.apply("ME DALIA LABS, medallia!\n\nmedalia and tiny whiz."),
        "Medalia Labs, Medalia!\n\nMedalia and TinyWhis."
    );
    assert_eq!(
        d.apply("medallian medallia.com x@medallia medallia@x"),
        "medallian medallia.com x@medallia medallia@x"
    );
    let d = Dictionary::parse("TinyWhis | Tiny vis | Tinnivis\nWispr Flow | Visper Flow").unwrap();
    assert_eq!(
        d.apply("Tiny vis. Tinnivis. Tiny Whis. Wisprflow. Visper Flow."),
        "TinyWhis. TinyWhis. TinyWhis. Wispr Flow. Wispr Flow."
    );
    assert!(Dictionary::parse("Medalia|foo\nBar|FOO").is_err());
    assert!(Dictionary::parse("Medalia|").is_err());
}
#[test]
fn dictionary_capacity() {
    let mut input = String::from("YC\nTinyWhis\nFoo-Bar\n");
    for i in 0..100 {
        input.push_str(&format!("Term{i}\n"));
    }
    let d = Dictionary::parse(&input).unwrap();
    assert_eq!(d.hints.len(), 32);
    assert_eq!(d.hints[0], "Term99");
    assert_eq!(
        d.apply("Y C, tiny whis and foo bar. term0!"),
        "YC, TinyWhis and Foo-Bar. Term0!"
    );
    let d = Dictionary::parse("Foo-Bar\nFoo Bar\nFooBar").unwrap();
    assert_eq!(d.apply("foobar"), "FooBar");
}
#[test]
fn bilingual() {
    let d = Dictionary::parse("Medalia|مدالیا").unwrap();
    assert_eq!(d.apply("با مدالیا، مدالیایی"), "با Medalia، مدالیایی");
    assert_eq!(
        clean("Um, send it.\n\nType the word um here.", "en", &d),
        "Send it.\n\nType the word um here."
    );
    assert_eq!(
        clean("اممم، سلام.\n\nجلسهٔ ساعت ۳:۱۵ رو لغو نکن.", "fa", &d),
        "سلام.\n\nجلسهٔ ساعت ۳:۱۵ رو لغو نکن."
    );
}
