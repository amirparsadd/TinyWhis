import SwiftUI

var interfaceLanguage: Locale {
  let code=UserDefaults.standard.string(forKey:"interfaceLocale") ?? ""
  return code.isEmpty ? .current : Locale(identifier:code)
}
func L(_ key:String)->String {
  let language=interfaceLanguage.language.languageCode?.identifier ?? "en"
  let bundle=Bundle.main.path(forResource:language,ofType:"lproj").flatMap(Bundle.init(path:)) ?? .main
  return bundle.localizedString(forKey:key,value:key,table:nil)
}
var frontBundle:String {NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""}
func appList(_ key:String)->Set<String>{
  Set((UserDefaults.standard.string(forKey:key) ?? "").split(separator:",").map{$0.trimmingCharacters(in:.whitespaces)})
}

// A server or OS may return arbitrary prose in a different language.
func localizedFailure(_ detail: String, fallback: String) -> String {
  if interfaceLanguage.language.languageCode?.identifier != "fa" { return detail }
  let translated = L(detail)
  return translated == detail ? L(fallback) : translated
}

func libraryFailure(_ error: Error) -> String {
  localizedFailure(error.localizedDescription, fallback:"Check the file format and folder permissions.")
}

func libraryAlert(_ error: Error) {
  let alert = NSAlert()
  alert.messageText = libraryFailure(error)
  alert.addButton(withTitle:L("Close"))
  alert.runModal()
}
