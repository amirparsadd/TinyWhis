import SwiftUI

func compare(_ before:String,_ after:String) {
  let alert=NSAlert()
  alert.messageText=L("Compare")
  let scroll=NSScrollView(frame:NSRect(x:0,y:0,width:440,height:230))
  scroll.hasVerticalScroller=true
  let text=NSTextView(frame:scroll.bounds)
  text.isEditable=false
  text.isVerticallyResizable=true
  text.textContainer?.widthTracksTextView=true
  let output=NSMutableAttributedString()
  for (value,other) in [(before,after),(after,before)] {
    let line=NSMutableAttributedString(string:value+"\n\n",attributes:[.foregroundColor:NSColor.labelColor,.font:NSFont.systemFont(ofSize:14)])
    if value.count+other.count < 4096 {
      let chars=Array(value)
      for change in value.difference(from:other) {
        if case let .insert(i,_,_) = change {
          line.addAttribute(.backgroundColor,value:NSColor.systemYellow.withAlphaComponent(0.35),range:NSRange(location:String(chars.prefix(i)).utf16.count,length:String(chars[i]).utf16.count))
        }
      }
    }
    output.append(line)
  }
  text.textStorage?.setAttributedString(output)
  scroll.documentView=text
  alert.accessoryView=scroll
  alert.runModal()
}

struct LibraryTools:View {
  @ObservedObject var app:App
  let snippet:Bool
  var url:URL {snippet ? snippetsURL : dictionary}
  var backup:URL {url.appendingPathExtension("bak")}
  var body:some View {
    HStack {
      if let error=app.libraryErrors[snippet] {
        Text("Cannot read this library. The original file is untouched.").help(error).lineLimit(2).foregroundStyle(.red)
        Button("Reveal") {NSWorkspace.shared.activateFileViewerSelecting([url])}
        Button("Retry") {app.loadLibrary()}
      } else {
        if !snippet {
          Button("TinyWhis spellings") {
            let item=app.entries.first(where:{$0.name=="TinyWhis"}) ?? Entry(name:"TinyWhis")
            let aliases=["Tiny vis","Tinnivis","Tiny wiz","Tiny whiz","Tiny wis","Tiny whis","Tinyvis","Tiny biz"]
            var values=item.content.components(separatedBy:"\n").filter{!$0.isEmpty}
            let remove=values.contains(where:aliases.contains)
            if remove {values.removeAll(where:aliases.contains)} else {values+=aliases}
            let alert=NSAlert()
            alert.messageText=L(remove ? "Remove suggested spellings?" : "Add suggested spellings?")
            alert.informativeText=aliases.joined(separator:", ")
            alert.addButton(withTitle:L("Cancel"))
            alert.addButton(withTitle:L("Save"))
            guard alert.runModal() == .alertSecondButtonReturn else {return}
            var updated=item
            updated.content=values.joined(separator:"\n")
            do {try app.update(updated,snippet:false,remove:false)} catch {NSAlert(error:error).runModal()}
          }
        }
        Button("Import") {
          let panel=NSOpenPanel()
          if panel.runModal() == .OK,let source=panel.url {replace(source)}
        }
        Button("Export") {
          let panel=NSSavePanel()
          panel.nameFieldStringValue=url.lastPathComponent
          if panel.runModal() == .OK,let dest=panel.url {
            do {try Data(contentsOf:url).write(to:dest,options:.atomic)}
            catch {NSAlert(error:error).runModal()}
          }
        }
      }
      if FileManager.default.fileExists(atPath:backup.path) {
        Button("Restore backup") {replace(backup)}
      }
    }.disabled(app.busy)
  }
  func replace(_ source:URL) {
    do {
      let data=try Data(contentsOf:source)
      let names:[String]
      if snippet {
        let map=try JSONDecoder().decode([String:String].self,from:data)
        names=Array(map.keys)
        guard !map.values.contains(where:{$0.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty}) else {throw CocoaError(.fileReadCorruptFile)}
      } else {
        try validateWords(source)
        guard let words=String(data:data,encoding:.utf8) else {throw CocoaError(.fileReadInapplicableStringEncoding)}
        names=words.split(whereSeparator:{$0.isNewline}).map {String($0.prefix(while:{$0 != "|"})).trimmingCharacters(in:.whitespaces)}
      }
      func key(_ name:String)->String {
        var value=name.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()
        if snippet {while let c=value.last,".!?؟。".contains(c) {value.removeLast()}}
        return value
      }
      let keys=Set(names.map(key))
      guard keys.count==names.count,!keys.contains("") else {throw CocoaError(.fileReadCorruptFile)}
      let existing=Set((snippet ? app.snippets : app.entries).map {key($0.name)})
      let collisions=existing.intersection(keys).sorted()
      let alert=NSAlert()
      alert.messageText=L("Replace this library?")
      alert.informativeText=L("Incoming entries") + " · " + String(names.count) + "\n" + L("Matching names") + " · " + String(collisions.count) + "\n" + collisions.prefix(10).joined(separator:", ") + "\n" + L("Only entries in the selected file will remain.")
      alert.addButton(withTitle:L("Cancel"))
      alert.addButton(withTitle:L("Replace"))
      guard alert.runModal() == .alertSecondButtonReturn else {return}
      if FileManager.default.fileExists(atPath:url.path) {
        let dest=app.libraryErrors[snippet] == nil ? backup : url.appendingPathExtension(UUID().uuidString+".damaged")
        try Data(contentsOf:url).write(to:dest,options:.atomic)
      }
      if snippet {try data.write(to:url,options:.atomic)}
      else {try saveWords(String(decoding:data,as:UTF8.self))}
      app.loadLibrary()
    } catch {NSAlert(error:error).runModal()}
  }
}
