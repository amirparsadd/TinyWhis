#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/native-tests
cd build/native-tests
mkdir -p Review.app/Contents/{MacOS,Resources}
cp -R ../../macos/*.lproj Review.app/Contents/Resources/
cat >review-main.swift.tmp <<'SWIFT'
import SwiftUI
let cocoa = NSApplication.shared
cocoa.setActivationPolicy(.prohibited)
let testApp = App()
defer { try? FileManager.default.removeItem(at:sandbox) }
testApp.loadLibrary()
testApp.status = "Ready"
testApp.result = ""
testApp.refreshAccess()
testApp.listening = false
testApp.busy = false
for lang in ["en","fa"] {
 UserDefaults.standard.set(lang, forKey:"interfaceLocale")
 testApp.trial = lang == "en" ? "Can you send the draft to the team by Friday?" : "می‌تونی پیش‌نویس رو تا جمعه برای تیم بفرستی؟"
 let failure = localizedFailure("untranslated provider detail", fallback:"Download failed. Retry.")
 precondition(failure == (lang == "fa" ? "دریافت ناموفق بود. دوباره تلاش کنید." : "untranslated provider detail"))
 for width in [780,1100] {
 for page in Page.allCases {
  let host = NSHostingController(rootView: SettingsView(app:testApp,page:page))
  let w = NSWindow(contentViewController:host)
  let v = host.view
  w.setContentSize(NSSize(width:CGFloat(width),height:width == 780 ? 530 : 760))
  w.alphaValue = 0
  for mode in [NSAppearance.Name.aqua, .darkAqua] {
   w.appearance = NSAppearance(named:mode)
   RunLoop.main.run(until: Date().addingTimeInterval(0.25))
   precondition(!w.isVisible)
   v.layoutSubtreeIfNeeded()
   let rect = v.bounds
   precondition(abs(rect.width - CGFloat(width)) < 1)
   let bmp = v.bitmapImageRepForCachingDisplay(in:rect)!
   v.cacheDisplay(in:rect,to:bmp)
   let name = lang + "-" + page.rawValue + (width == 780 ? "" : "-large") + (mode == .aqua ? "-light" : "-dark")
   try! bmp.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:name+".png"))
  }
  precondition(!w.isVisible)
 }
 }
}
SWIFT
mkdir -p review-source
mv review-main.swift.tmp review-source/main.swift
sources=()
for f in ../../macos/*.swift; do if [[ "$f" != ../../macos/main.swift ]]; then sources+=("$f"); fi; done
export TINYWHIS_TEST_RESOURCES="$PWD/../TinyWhis.app/Contents/Resources"
swiftc -D NATIVE_TESTS "${sources[@]}" review-source/main.swift -o Review.app/Contents/MacOS/review
Review.app/Contents/MacOS/review
