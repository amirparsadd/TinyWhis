use super::*;
#[test]
fn long_pause_preserves_onsets() {
    let mut p = Pause::default();
    assert_eq!((0..400).filter(|_| p.keep(&[0.; 320])).count(), 15);
    assert!(p.keep(&[0.0006; 320]));
    assert!(p.keep(&[0.; 320]));
}
