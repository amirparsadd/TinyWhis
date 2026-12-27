#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
bash tests/mac.sh
cd build/native-tests
sed -i '' 's/@State private var page = Page.home/@State var page = Page.home/' Library.swift
cat >>main.swift <<'SWIFT'
NSApp.appearance=NSAppearance(named:.darkAqua)
for page in Page.allCases {
 let host=NSHostingController(rootView:SettingsView(app:testApp,page:page))
 let w=NSWindow(contentViewController:host)
 w.appearance=NSAppearance(named:.darkAqua)
 let v=host.view
 v.frame=NSRect(x:0,y:0,width:760,height:494)
 w.setContentSize(NSSize(width:760,height:494)); w.orderBack(nil); RunLoop.main.run(until: Date().addingTimeInterval(0.18))
 v.layoutSubtreeIfNeeded()
 let rect=v.bounds
 let bmp=v.bitmapImageRepForCachingDisplay(in:rect)!
 v.cacheDisplay(in:rect,to:bmp)
 try! bmp.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:page.rawValue+".png"))
}
SWIFT
swiftc *.swift -o review && ./review
