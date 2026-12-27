use super::*;
#[test]
fn explicit_revisions() {
    let d = crate::text::Dictionary::parse("").unwrap();
    for (input, expected) in [
        (
            "Meet Tuesday, scratch that, Thursday at noon.",
            "Meet Thursday at noon.",
        ),
        ("Ship on Monday. Actually, Friday.", "Ship on Friday."),
        ("At 5, make that six.", "At 6."),
        ("Meet on Friday, sorry, Saturday.", "Meet on Saturday."),
        ("I actually enjoyed Tuesday.", "I actually enjoyed Tuesday."),
        ("Please scratch that itch.", "Please scratch that itch."),
        (
            "She said “Tuesday, scratch that, Friday.”",
            "She said “Tuesday, scratch that, Friday.”",
        ),
        ("2 plus 2 is 5. Oh wait, I know four.", "2 plus 2 is 4."),
        (
            "2 plus 2 is 5. Oh, wait, no, I meant four.",
            "2 plus 2 is 4.",
        ),
        ("2 plus 2 is 5. Oh wait, I meant four.", "2 plus 2 is 4."),
        (
            "We have 5. Oh wait, I know four people.",
            "We have 5. Oh wait, I know four people.",
        ),
        ("At 5. Oh wait, I know four.", "At 5. Oh wait, I know four."),
        (
            "Start.\n\nAt 5.\n\nOh, wait. No, I meant four.\nNext.",
            "Start.\n\nAt 4.\nNext.",
        ),
        (
            "At 5. Oh wait, I meant four.2 plus 2 is 5. Wait, I meant 4.",
            "At 4. 2 plus 2 is 4.",
        ),
        (
            "I said “hello”. At 5. Wait, I meant 4.",
            "I said “hello”. At 4.",
        ),
        (
            "2 plus two is four. Oh no, I meant five.",
            "2 plus two is five.",
        ),
        (
            "2 plus 2 is 4. Oh, no. I meant 5. Next.",
            "2 plus 2 is 5. Next.",
        ),
        ("At 4 no I meant five", "At 5"),
        ("Oh no, I meant five.", "Oh no, I meant five."),
        ("Meet Monday. Oh no, I meant Friday.", "Meet Friday."),
        ("2 plus 2 is 5. No, I mean four.", "2 plus 2 is 4."),
        ("2 plus 2 is 5 no I mean 4", "2 plus 2 is 4"),
        (
            "At 5, no I mean 6, no I mean seven tomorrow.",
            "At 7 tomorrow.",
        ),
        ("Meet Monday. No, I mean Friday.", "Meet Friday."),
        ("No, I mean four.", "No, I mean four."),
        ("I said no, I mean it.", "I said no, I mean it."),
        ("She said “5. No, I mean 4.”", "She said “5. No, I mean 4.”"),
    ] {
        assert_eq!(preview(input), expected);
        assert_eq!(crate::text::clean(input, "en", &d), expected);
    }
}
