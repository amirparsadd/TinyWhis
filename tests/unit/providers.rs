use super::*;
#[test]
fn format_guard() {
    assert!(safe_format(
        "Hello Alex how are you",
        "Hello, Alex.\n\nhow are you?"
    ));
    assert!(safe_format("سلام خوبی", "سلام، خوبی؟"));
    assert!(safe_format(
        "Please send the. package tomorrow",
        "Please send the package tomorrow."
    ));
    for (a, b) in [
        ("Do not send", "Do send."),
        ("Pay -12.50", "Pay 12.50"),
        ("x_y", "x_y."),
        ("A B", "A B B"),
        ("Hello Alex", "Hello alex!"),
        ("a@b.com", "a@b.com."),
        ("Go. Now", "Go! Now"),
        ("v2.1", "v2.1."),
        ("Use `foo`", "Use: `foo`"),
    ] {
        assert!(!safe_format(a, b));
    }
}
#[test]
fn wav_header() {
    let b = wav(&[0., 1., -1.]);
    assert_eq!(b.len(), 50);
    assert_eq!(&b[36..44], b"data\x06\0\0\0");
}

#[test]
#[cfg(unix)]
fn stalled_decoder_is_reaped() {
    use std::process::{Command, Stdio};
    let child = Command::new("sleep")
        .arg("20")
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()
        .unwrap();
    let err = decode(child, vec![], std::time::Duration::from_millis(100)).unwrap_err();
    assert_eq!(err.kind(), io::ErrorKind::TimedOut);
}
