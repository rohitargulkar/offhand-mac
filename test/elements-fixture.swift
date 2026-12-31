// Part of elements-test.sh: a window of its own for lib/elements.swift to read. It is fully see-through, lets the mouse
// through and lies outside the screen, and this program can't come to the front or take the keyboard. A program may read its own windows without any permission.
import AppKit
final class Hits: NSObject { var names: [String] = []; @objc func hit(_ b: NSButton) { names.append(b.title) } }
// A row of browser tabs as macOS describes one: each tab has a close button of its own, except the narrow one. "Asks" doesn't go when it is asked to.
final class Part: NSAccessibilityElement { var press: () -> Void = {}; override func accessibilityPerformPress() -> Bool { press(); return true } }
final class Strip: NSView {
  var titles = ["Otters", "Jazz", "Jazz", "Asks", "Narrow", "Mail"], parts: [Part] = []
  func build() {
    parts = titles.enumerated().map { i, t in
      let tab = Part(); tab.setAccessibilityRole(.radioButton); tab.setAccessibilitySubrole(.tabButtonSubrole); tab.setAccessibilityLabel(t); tab.setAccessibilityParent(self); tab.setAccessibilityValue(i == 1 ? 1 : 0)
      let close = Part(); close.setAccessibilityRole(.button); close.setAccessibilityLabel("Close"); close.setAccessibilityParent(tab)
      close.press = { [weak self] in guard let self, t != "Asks" else { return }; self.titles.remove(at: i); self.build() }
      let mute = Part(); mute.setAccessibilityRole(.button); mute.setAccessibilityLabel("Mute tab"); mute.setAccessibilityParent(tab)
      tab.setAccessibilityChildren(t == "Narrow" ? [] : [mute, close]); return tab
    }
    setAccessibilityElement(true); setAccessibilityRole(.tabGroup); setAccessibilityChildren(parts)
  }
}
// For reading words: a window like an app with a list on the left and two chats beside it, as a web page describes them, and a second, plain one.
func reading(_ app: NSApplication) -> Never {
  func window(_ title: String, _ width: CGFloat, _ height: CGFloat) -> NSWindow {
    let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: height), styleMask: [.titled], backing: .buffered, defer: false)
    w.title = title; w.alphaValue = 0; w.ignoresMouseEvents = true; w.setFrameOrigin(NSPoint(x: -3000, y: -3000)); w.orderBack(nil); return w
  }
  let other = window("Other", 700, 400), w = window("Chats", 1400, 900), f = w.frame
  let label = NSTextField(labelWithString: "Only a label"); label.frame = NSRect(x: 20, y: 20, width: 300, height: 24); other.contentView!.addSubview(label)
  func part(_ role: String, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ inside: [Part] = [], title: String = "", value: Any? = nil, label: String = "", sub: String = "") -> Part {
    let p = Part(); p.setAccessibilityRole(.init(rawValue: role)); p.setAccessibilityFrame(NSRect(x: f.minX + x, y: f.maxY - y - height, width: width, height: height)); p.setAccessibilityChildren(inside); inside.forEach { $0.setAccessibilityParent(p) }
    if !title.isEmpty { p.setAccessibilityTitle(title) }; if let value { p.setAccessibilityValue(value) }; if !label.isEmpty { p.setAccessibilityLabel(label) }; if !sub.isEmpty { p.setAccessibilitySubrole(.init(rawValue: sub)) }
    p.setAccessibilityEnabled(true); return p
  }
  func say(_ t: String, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat = 300) -> Part { part("AXStaticText", x, y, width, 20, value: t) }
  func block(_ x: CGFloat, _ y: CGFloat, _ inside: [Part], _ role: String = "AXGroup", sub: String = "") -> Part { part(role, x, y, 500, 20, inside, sub: sub) }
  let list = part("AXGroup", 0, 0, 240, 900, [block(10, 50, [part("AXLink", 10, 50, 200, 20, [say("Old chat", 10, 50, 100)])]), block(10, 80, [part("AXLink", 10, 80, 200, 20, title: "Older chat")])])
  let bold = block(400, 80, [say("42", 400, 80, 20)], sub: "AXStrongStyleGroup"), link = part("AXLink", 470, 80, 60, 20, [say("always", 470, 80)])
  func bullet(_ t: String, _ y: CGFloat) -> Part { block(260, y, [part("AXListMarker", 260, y, 10, 20, value: "\u{2022} "), block(275, y, [say(t, 275, y)])]) }
  func cell(_ x: CGFloat, _ y: CGFloat, _ inside: Part) -> Part { part("AXCell", x, y, 200, 20, [inside]) }
  let row1 = part("AXRow", 260, 200, 500, 20, [cell(260, 200, block(260, 200, [say("Milk", 260, 200)])), cell(460, 200, say("$3", 460, 200))])
  let row2 = part("AXRow", 260, 220, 500, 20, [cell(260, 220, say("Bread", 260, 220)), cell(460, 220, say("$4", 460, 220))])
  var chat = [part("AXHeading", 260, 40, 500, 30, [say("Left chat", 260, 40)])]
  chat.append(block(260, 80, [say("The answer is ", 260, 80), bold, say(", as ", 420, 80), link, say(".", 530, 80, 5)]))
  chat.append(block(780, 110, [say("ok", 790, 110, 20)]))                                          // short, on the right edge of the left chat
  chat += [bullet("milk", 140), bullet("bread", 160)]
  chat.append(part("AXTable", 260, 200, 500, 60, [row1, row2, part("AXColumn", 260, 200, 200, 60, [say("Milk", 260, 200)])]))
  chat += [part("AXButton", 260, 300, 100, 24, [say("Allow once", 260, 300)]), part("AXButton", 380, 300, 24, 24, label: "Copy"), block(260, 330, [part("AXCheckBox", 260, 330, 20, 20, title: "Call Kim", value: 1), say(" Call Kim", 285, 330)])]
  chat.append(part("AXTextField", 260, 360, 200, 24, value: "hunter2", label: "Password", sub: "AXSecureTextField"))
  chat.append(part("AXTextArea", 260, 840, 520, 40, value: "a draft", label: "Reply to Claude"))
  chat.append(block(260, 2300, [say("Far below, out of sight.", 260, 2300)]))
  let allow = chat.first { $0.accessibilityRole() == .button && $0.accessibilityLabel() != "Copy" }!; var pressed = 0; allow.press = { pressed += 1 }
  let left = part("AXGroup", 240, 0, 580, 2400, chat)
  var lines = [part("AXHeading", 840, 40, 500, 30, [say("Right chat", 840, 40)])]
  for i in 1...400 { let y = CGFloat(60 + i * 20); lines.append(block(840, y, [say("Line \(i) of the right one.", 840, y)])) }
  lines.append(part("AXButton", 1330, 800, 24, 24, label: "Stop response")); lines.append(part("AXTextArea", 840, 830, 520, 50, value: "", label: "Message ChatGPT"))
  let right = part("AXGroup", 820, 0, 580, 900, lines)
  let page = part("AXWebArea", 0, 0, 1400, 900, [list, part("AXGroup", 240, 0, 1160, 900, [left, right])])
  let shelf = w.contentView!; shelf.setAccessibilityElement(true); shelf.setAccessibilityRole(.group); shelf.setAccessibilityChildren([page]); page.setAccessibilityParent(shelf)
  let me = String(getpid())
  Thread.detachNewThread {
    let chats = [f.minX, NSScreen.screens[0].frame.maxY - f.maxY, f.width, f.height].map { String(Double($0)) }, plain = [other.frame.minX, NSScreen.screens[0].frame.maxY - other.frame.maxY, other.frame.width, other.frame.height].map { String(Double($0)) }
    func ask(_ name: String, _ args: [String]) { started = Date(); print(name + "\t" + json(answer(args))) }   // each question is a program of its own in real life
    ask("all", ["text", me, "all", "start", "3000"] + chats); ask("left", ["text", me, "left", "start", "9000"] + chats); ask("right", ["text", me, "right", "start", "100"] + chats); ask("end", ["text", me, "right", "end", "100"] + chats)
    ask("leftend", ["text", me, "left", "end", "9000"] + chats)
    ask("plain", ["text", me, "all", "start", "900"] + plain); ask("fieldleft", ["field", me, "left"] + chats); ask("fieldright", ["field", me, "right"] + chats); ask("nofield", ["field", me, "left"] + plain); ask("othertext", ["text", "1", "all", "start", "900"])
    ask("look", ["button", me, "left", "allow once", "look", "0", "0"] + chats); ask("away", ["button", me, "left", "Allow once", "press", "900", "100"] + chats); let before = pressed
    ask("push", ["button", me, "left", "Allow once", "press", "310", "342"] + chats + ["only"]); print("pushes\t\(before) \(pressed)")
    ask("nobutton", ["button", me, "right", "Allow once", "look", "0", "0"] + chats); ask("nowindow", ["text", me, "all", "start", "900", "5000", "5000", "300", "300", "only"]); ask("anywindow", ["text", me, "all", "start", "900", "5000", "5000", "300", "300"])
    print("took\t\(Int(Date().timeIntervalSince(started) * 1000))"); fflush(stdout); exit(0)
  }
  DispatchQueue.main.asyncAfter(deadline: .now() + 15) { print("timeout"); exit(3) }
  app.run(); exit(4)
}
@main struct Fixture {
  static func main() {
    let app = NSApplication.shared; app.setActivationPolicy(.prohibited)
    if CommandLine.arguments.count > 1 { reading(app) }
    let w = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 500, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
    w.title = "Checkout"
    let done = Hits()
    // A menu bar as macOS describes one, with the Apple menu first
    func part(_ role: NSAccessibility.Role, _ title: String, _ inside: [Part] = [], _ on: Bool = true) -> Part {
      let p = Part(); p.setAccessibilityRole(role); p.setAccessibilityTitle(title); p.setAccessibilityEnabled(on); p.setAccessibilityChildren(inside); inside.forEach { $0.setAccessibilityParent(p) }
      p.press = { done.names.append(title) }; return p
    }
    func menu(_ role: NSAccessibility.Role, _ title: String, _ items: [Part]) -> Part { part(role, title, [part(.menu, "", items)]) }
    func command(_ t: String, _ on: Bool = true) -> Part { part(.menuItem, t, [], on) }
    let bar = part(.menuBar, "", [menu(.menuBarItem, "Apple", [command("Restart…")]), menu(.menuBarItem, "File", [command("New Note"), menu(.menuItem, "Export", [command("PDF…")]), command("Save", false), command("Twin"), command("Twin")])])
    let hits = Hits(), v = w.contentView!
    func add(_ x: NSView, _ y: CGFloat) { x.frame = NSRect(x: 20, y: y, width: 200, height: 24); v.addSubview(x) }
    for (i, t) in ["Search", "Pay now", "Search"].enumerated() { add(NSButton(title: t, target: hits, action: #selector(Hits.hit(_:))), CGFloat(300 - i * 60)) }
    let off = NSButton(title: "Disabled", target: hits, action: #selector(Hits.hit(_:))); off.isEnabled = false; add(off, 120)
    let field = NSTextField(string: "a@example.com"); field.setAccessibilityLabel("Email"); add(field, 80)
    let secret = NSSecureTextField(string: "hunter2"); secret.setAccessibilityLabel("Password"); add(secret, 40)
    add(NSTextField(labelWithString: "Total due: $42.00"), 10)
    let strip = Strip(); add(strip, 340); strip.build()
    let shelf = NSView(); add(shelf, 370); shelf.setAccessibilityElement(true); shelf.setAccessibilityRole(.group); shelf.setAccessibilityChildren([bar]); bar.setAccessibilityParent(shelf)
    w.alphaValue = 0; w.ignoresMouseEvents = true; w.setFrameOrigin(NSPoint(x: -3000, y: -3000)); w.orderBack(nil)
    let node = Node(ref: AXUIElementCreateApplication(getpid()))
    Thread.detachNewThread {
      func say(_ k: String, _ v: Any) { print(k + "\t" + "\(v)") }
      let me = String(getpid())
      say("windows", node.nodes(kAXWindowsAttribute).count)
      say("list", json(answer(["list", me])))
      let all = everything(node).found, search = all.filter { $0.name == "Search" }
      func press(_ f: Found?, _ name: String? = nil, _ dx: Double = 0) -> String {
        guard let f = f else { return "none" }
        return json(answer(["press", me, f.role, name ?? f.name, "\(Double(f.frame.midX) + dx)", "\(Double(f.frame.midY))"]))
      }
      setenv("OFFHAND_STOP_FILE", CommandLine.arguments[0], 1); say("stopped", press(search.last)); unsetenv("OFFHAND_STOP_FILE")
      say("press", press(search.last)); say("renamed", press(search.last, "Send")); say("moved", press(search.last, nil, 90))
      say("disabled", press(all.first { $0.name == "Disabled" }))
      if let p = all.first(where: { $0.name == "Pay now" }) { say("at", json(answer(["at", me, "\(Double(p.frame.midX))", "\(Double(p.frame.midY))"]))) }
      for _ in 0..<20 where node.node(kAXFocusedUIElementAttribute) == nil { usleep(50_000) }   // the window may not be ready yet when the Mac is busy
      say("focus", json(answer(["focus", me])))
      say("tabs", json(answer(["tabs", me]))); setenv("OFFHAND_STOP_FILE", CommandLine.arguments[0], 1); say("tabstop", json(answer(["closetabs", me, "Mail"]))); unsetenv("OFFHAND_STOP_FILE")
      say("close", json(answer(["closetabs", me, "Otters", "Jazz", "Narrow", "Gone"]))); say("asks", json(answer(["closetabs", me, "Asks", "Mail"])))
      say("other", json(answer(["list", "1"])))
      func find(_ n: Node, _ deep: Int) -> Node? { if n.role == "AXMenuBar" { return n }; if deep > 0 { for c in n.children { if let f = find(c, deep - 1) { return f } } }; return nil }
      let shown = node.nodes(kAXWindowsAttribute).first.flatMap { find($0, 4) }
      say("apple", json(menuCommand(shown, "Apple > Restart", true)))
      say("menus", json(menuCommand(shown, "", false))); say("inmenu", json(menuCommand(shown, "file", false))); say("find", json(menuCommand(shown, "File > export > pdf", false)))
      say("grey", json(menuCommand(shown, "File > Save", true))); say("twin", json(menuCommand(shown, "File > Twin", true))); say("nothere", json(menuCommand(shown, "File > Burn", true)))
      setenv("OFFHAND_STOP_FILE", CommandLine.arguments[0], 1); say("menustop", json(menuCommand(shown, "File > New Note", true))); unsetenv("OFFHAND_STOP_FILE")
      say("choose", json(menuCommand(shown, "File > New Note", true)))
      DispatchQueue.main.async { say("chosen", done.names); say("hits", hits.names); say("visible", w.alphaValue > 0 || w.isKeyWindow || app.isActive); fflush(stdout); exit(0) }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 15) { print("timeout"); exit(3) }
    app.run()
  }
}
