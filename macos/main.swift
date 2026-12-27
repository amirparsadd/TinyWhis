import AppKit

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.regular)
let menu = NSMenu()
let appMenu = NSMenu()
appMenu.addItem(
  withTitle: L("Quit TinyWhis"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
menu.addItem(withTitle: L("TinyWhis"), action: nil, keyEquivalent: "").submenu = appMenu
let windows = NSMenu(title: L("Window"))
windows.addItem(
  withTitle: L("Close Window"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
menu.addItem(withTitle: L("Window"), action: nil, keyEquivalent: "").submenu = windows
let edits = NSMenu(title: L("Edit"))
for (name, action, key) in [
  ("Undo", "undo:", "z"), ("Cut", "cut:", "x"), ("Copy", "copy:", "c"), ("Paste", "paste:", "v"),
  ("Select All", "selectAll:", "a"),
] {
  edits.addItem(withTitle: L(name), action: NSSelectorFromString(action), keyEquivalent: key)
}
menu.addItem(withTitle: L("Edit"), action: nil, keyEquivalent: "").submenu = edits
app.mainMenu = menu
app.run()
