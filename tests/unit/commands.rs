use super::*;
#[test]
fn lists() {
    assert_eq!(
        layout("Tasks: Bullet point Read. Next bullet Write."),
        "Tasks:\n- Read.\n- Write."
    );
    assert_eq!(
        layout("Numbered item One. Next item Two."),
        "1. One.\n2. Two."
    );
    assert_eq!(layout("I said a bullet point."), "I said a bullet point.");
}
