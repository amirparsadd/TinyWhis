use super::*;
#[test]
fn formatting() {
    assert_eq!(
        layout("First. New paragraph. Second.", "en"),
        "First.\n\nSecond."
    );
    assert_eq!(
        layout("لطفاً صبر کن. خط بعد. ممنون.", "fa"),
        "لطفاً صبر کن.\nممنون."
    );
    assert_eq!(
        layout("A new line starts here.", "en"),
        "A new line starts here."
    );
    assert_eq!(
        layout("Tasks: 1. Read 2. Write", "en"),
        "Tasks:\n1. Read\n2. Write"
    );
    assert_eq!(layout("Version: 1.2.3", "en"), "Version: 1.2.3");
}
#[test]
fn english_dictation() {
    for (input, expected) in [
        (
            "I'm going to test another thing right now, new line. Sam Lee at example dot org.That did not work.",
            "I'm going to test another thing right now\nsamlee@example.org.That did not work.",
        ),
        (
            "My email is Sam Lee at example dot org.",
            "My email is samlee@example.org.",
        ),
        (
            "Send it to Jane dot Doe at example dot org.",
            "Send it to jane.doe@example.org.",
        ),
        ("Open bracket draft close bracket.", "[draft]"),
        ("50 percent sign", "50%"),
        ("Open backtick build close backtick", "`build`"),
        ("Read more at example.com.", "Read more at example.com."),
        (
            "Address is Jane Doe at example dot co dot uk.",
            "Address is janedoe@example.co.uk.",
        ),
        (
            "I was talking to that person and he was like, oh no, you can't do that.It did not.",
            "I was talking to that person and he was like, “Oh no, you can't do that.”It did not.",
        ),
        (
            "He was like a brother. A new line is useful.",
            "He was like a brother. A new line is useful.",
        ),
        ("First. New paragraph. Second.", "First.\n\nSecond."),
        ("She said, “Hello!”", "She said, “Hello!”"),
    ] {
        assert_eq!(english(input), expected);
    }
}
#[test]
fn command_context() {
    assert_eq!(terminal("PWD."), "pwd");
    assert_eq!(terminal("P. W. D."), "pwd");
    assert_eq!(
        terminal("Echo quotation mark, hello word, quotation mark."),
        r#"echo "hello word""#
    );
    assert_eq!(
        terminal("Echo quotation mark, hello world exclamation mark, quotation mark."),
        r#"echo "hello world!""#
    );
    assert_eq!(terminal("CD .."), "cd ..");
    assert_eq!(
        terminal("Echo quotation mark hello word quotation mark."),
        r#"echo "hello word""#
    );
    assert_eq!(terminal("Git status."), "git status");
    assert_eq!(terminal("Cat MyFile.txt."), "cat MyFile.txt");
    assert_eq!(terminal("Echo hello.\nNext."), "echo hello. Next");
    assert_eq!(
        english("Hello exclamation mark. How are you question mark?"),
        "Hello! How are you?"
    );
    assert_eq!(
        english("What is a question mark?"),
        "What is a question mark?"
    );
    assert_eq!(
        english("He said quotation mark, yes, quotation mark."),
        "He said “yes”"
    );
}
