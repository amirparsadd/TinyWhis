use super::*;
#[test]
fn numbering_plans() {
    for rules in RULES.values() {
        for (prefix, pattern) in rules {
            Regex::new(prefix).unwrap();
            Regex::new(pattern).unwrap();
        }
    }
    assert_eq!(international("Plus 1 202 555 0142"), "+1 202 555 0142");
    assert_eq!(international("+۴۴۲۰۷۹۴۶۰۰۱۸"), "+44 20 7946 0018");
    assert_eq!(international("+33123456789"), "+33 1 23 45 67 89");
    assert_eq!(international("2+1234567890"), "2+1234567890");
}
