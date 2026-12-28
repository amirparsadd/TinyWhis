import Foundation
import Speech

let languages = Downloads()
print("On-device locales:", languages.codes, "default:", languages.preferred)
precondition(languages.codes.isEmpty || languages.codes.contains(languages.preferred))
for punctuate in [true, false] {
  let request = SystemSpeech.makeRequest(punctuate: punctuate)
  precondition(request.requiresOnDeviceRecognition && request.shouldReportPartialResults)
  precondition(request.addsPunctuation == punctuate)
}
try checkSystemWords("TinyWhis | tiny wiz\nC++")
for invalid in ["|alias", "a||b", "a\nA"] {
  precondition((try? checkSystemWords(invalid)) == nil)
}
let words = [Entry(name: "TinyWhis", content: "tiny wiz\ntiny"),
             Entry(name: "Second", content: "TinyWhis2")]
let snippets = [Entry(name: "Address", content: "123 Main St")]
precondition(systemText("Tiny wiz, tinybox.", entries: words, snippets: snippets) == "TinyWhis, tinybox.")
precondition(systemText("Address!", entries: words, snippets: snippets) == "123 Main St")
precondition(systemText("My address.", entries: words, snippets: snippets) == "My address.")
