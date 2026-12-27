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
