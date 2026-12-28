// Exercise the production draft state machine without sending events to another app.
import AppKit

let element = AXUIElementCreateApplication(getpid())
var buffer = "Before "
var caret = NSRange(location: buffer.utf16.count, length: 0)
var current = true
func attribute(_ element: AXUIElement, _ key: String) -> Any? { buffer }
func AXUIElementIsAttributeSettable(_ element: AXUIElement, _ key: CFString,
  _ flag: inout DarwinBoolean) -> AXError { flag = true; return .success }
func AXUIElementSetAttributeValue(_ element: AXUIElement, _ key: CFString, _ value: CFTypeRef) -> AXError {
  if key as String == kAXSelectedTextRangeAttribute {
    var r = CFRange()
    assert(AXValueGetValue(value as! AXValue, .cfRange, &r))
    caret = NSRange(location: r.location, length: r.length)
  } else { replace(value as! String) }
  return .success
}
func replace(_ text: String) {
  buffer = (buffer as NSString).replacingCharacters(in: caret, with: text)
  caret = NSRange(location: caret.location + text.utf16.count, length: 0)
}
struct Target {
  let element: AXUIElement
  let range: NSRange?
  let secure: Bool
  func neighbors(replacing length:Int? = nil) -> InsertionContext? {
    let n = range!.location
    return InsertionContext(left:(buffer as NSString).substring(to:n),
      right:(buffer as NSString).substring(from:n + (length ?? 0)))
  }
  var isCurrent: Bool { current }
  var usesWebInput: Bool { false }
  var count: Int? { buffer.utf16.count }
  func string(_ r: NSRange) -> String? { (buffer as NSString).substring(with: r) }
  static func selection(_ element: AXUIElement) -> NSRange? { caret }
}
final class App {
  func formattedInsertion(_ input:String,context:InsertionContext?) -> String {
    context?.adjusted(input) ?? input
  }
  var listening = true
  var draft: LiveDraft?
  var showingDraft = false
  var confirmed = true
  var delayed = false
  var finish: (() -> Void)?
  func observeInsertion(_ text: String, in field: Target, previous: Int?) {}
  func deliver(_ text: String, to field: Target, preview: Bool = false, completion: @escaping (Bool) -> Void) {
    assert(current && field.range == caret)
    replace(text)
    if delayed { finish = { completion(true) } } else { completion(confirmed) }
  }
}
let app = App()
func begin() -> LiveDraft {
  let draft = LiveDraft(Target(element: element, range: caret, secure: false))!
  app.draft = draft
  return draft
}
for (old, new) in [("👩‍💻", "👩‍🎤"), ("👍", "👍🏽"), ("cats", "cat́ s"), ("longer", "long")] {
  let draft = begin()
  draft.preview(old, app: app)
  draft.preview(new, app: app)
  assert(buffer == "Before " + new)
  draft.discard(app: app)
  assert(buffer == "Before ")
}
let prefix = String(repeating: "A paragraph 🐈.\n\n", count: 180)
let long = begin()
long.preview(prefix + "2 plus 2 is 5. Oh wait", app: app)
assert(buffer == "Before " + prefix + "2 plus 2 is 5. Oh wait")
app.delayed = true
long.preview(prefix + "2 plus 2 is 5. Oh wait, I meant", app: app)
long.preview(prefix + "2 plus 2 is 4.", app: app)
app.delayed = false
app.finish?()
assert(buffer == "Before " + prefix + "2 plus 2 is 4.")
long.discard(app: app)
assert(buffer == "Before ")
print("Long multiline draft and queued correction passed")
let first = begin()
first.preview("2 plus", app: app)
first.preview("2 plus 2 is 5", app: app)
assert(buffer == "Before 2 plus 2 is 5")
app.delayed = true
first.preview("2 plus 2 is 5. No", app: app)
first.commit("2 plus 2 is 4.", app: app) { assert($0) }
app.delayed = false
app.finish?()
assert(buffer == "Before 2 plus 2 is 4.")
let second = begin()
second.preview(" سلام 🐈", app: app)
second.discard(app: app)
assert(buffer == "Before 2 plus 2 is 4.")
let third = begin()
third.preview(" abc", app: app)
buffer = "Before 2 plus 2 is 4. xyz"
third.commit(" changed", app: app) { assert(!$0) }
assert(buffer.hasSuffix("xyz"))
let fourth = begin()
fourth.preview(" safe", app: app)
current = false
fourth.commit(" wrong", app: app) { assert(!$0) }
fourth.discard(app:app) { assert(!$0) }
assert(buffer.hasSuffix("safe"))
print("Live draft append, pending final, Unicode cancellation, manual edits and focus loss passed")

current = true
buffer = "Done."
caret = NSRange(location:4,length:0)
let middle = begin()
middle.preview("today",app:app)
middle.commit("today.",app:app) { assert($0) }
assert(buffer == "Done today.")
print("Context-aware live draft passed")

for confirmed in [true, false] {
  buffer = "Before "
  caret = NSRange(location: buffer.utf16.count, length: 0)
  let settled = begin()
  app.confirmed = confirmed
  settled.preview("already inserted", app: app)
  caret = NSRange(location: 0, length: 0)
  settled.commit("already inserted", app: app) { assert($0) }
  assert(buffer == "Before already inserted" && caret.location == 0)
  settled.commit("different", app: app) { assert(!$0) }
}
print("Moved caret and late paste confirmation passed")
