import Foundation

struct InsertionContext: Equatable {
  let left: String
  let right: String

  func adjusted(_ input: String) -> String {
    guard !input.isEmpty, !input.contains(where: \.isNewline),
      !input.contains(where: { "\t${}\\`@/_".contains($0) }),
      !input.contains("://"), !input.contains(".."),
      input.first?.isWhitespace == false, input.last?.isWhitespace == false else { return input }
    if input.matches(of: #/\w[.]\w/#).first != nil { return input }
    if left.unicodeScalars.last == "\u{200c}" || right.unicodeScalars.first == "\u{200c}" { return input }
    let before = left.last
    let after = right.first
    let previous = left.last(where: { !$0.isWhitespace })
    let following = right.first(where: { !$0.isWhitespace })
    let closes = ".,;:!?،؛؟"
    func word(_ c: Character?) -> Bool { c?.isLetter == true || c?.isNumber == true }
    let middle = word(previous) && before?.isNewline != true && after?.isNewline != true
    var text = input
    if let last = text.last, let next = following, closes.contains(last), last == next,
      after?.isNewline != true, text.count > 1 {
      text.removeLast()
    } else if middle, text.hasSuffix("."), text.count > 1,
      let next = following, next.isLowercase || ",،;؛".contains(next),
      !text.dropLast().contains(".") {
      text.removeLast()
    }
    // Only sentence starters with reliable lowercase forms. Names stay literal.
    if middle, let first = text.split(separator:" ").first,
      ["Send","Please","The","This","That","We","You","It","Can","Is","And","But","To","For","With","From","On","At"].contains(first) {
      text.replaceSubrange(text.startIndex...text.startIndex, with:text.prefix(1).lowercased())
    }
    if let c = before, word(text.first),
      word(c) || closes.contains(c) || ")]}”»".contains(c) {
      text.insert(" ",at:text.startIndex)
    }
    if let c = text.last, word(after), word(c) || closes.contains(c) || ")]}”»".contains(c) {
      text.append(" ")
    }
    return text
  }
}
