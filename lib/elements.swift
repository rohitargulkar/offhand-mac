// Reads the names of the buttons, links and fields in an app, and presses one by its name, through macOS's
// Accessibility interface. lib/mac-mcp.js runs it, once for each question; it needs the same permission as clicking.
//   elements at PID X Y                     what is at this point of the screen, and in what kind of window (PID 0: whatever is on top)
//   elements each PID                       the same for each line "X Y" of its input, within a quarter of a second, so that nothing has to be started when it counts
//   elements focus PID                      what has the keyboard, and which button Return would press
//   elements cursor PID                     only the first part of that, quickly: what has the keyboard, and where it is
//   elements list PID                       everything in the front window that can be pressed or typed into
//   elements press PID ROLE NAME X Y        press that one, if it is still there under this name, within 40 points of X, Y
//   elements front PID                      bring the app to the front again (after a question)
//   elements apps                           the apps that are open and have a place in the Dock
//   elements quit PID...                    ask these to quit, as Cmd+Q would. "left": those that are still there, because they ask something
//   elements tabs PID                       the tabs of the browser window in front: titles, and which one is selected
//   elements closetabs PID TITLE...         close these, each with its own close button, and say which ones are really gone
//   elements menu PID PATH [press]          a command in the app's menus, such as "File > Export as PDF…": what it is called exactly; with "press", choose it
//   elements page PID                       the address of the web page in front, and whether the browser says that it has loaded
//   elements text PID SIDE FROM MOST [X Y W H]   the words of its window (the one with this frame), also what is scrolled out of sight: SIDE left, right or all,
//                                           FROM start or end, until there are MOST characters
//                                           "stop": there is a button to stop something, so an AI is still at work. "only" after the frame: no other window will do
//   elements field PID SIDE [X Y W H]       where one can write on that side: the lowest text field there
//   elements button PID SIDE NAME look|press X Y [X Y W H only]   the one button of that name on that side, and the words around it; press: if it is still within
//                                           40 points of X, Y. The app needn't be in front, and the mouse stays where it is
//   elements media KEY                      press a media key: "pause" and "next" only if an app is playing something, "play" only if none is
//   elements clipboard                      lend the clipboard to a text, until an app has taken it: see "The clipboard" below
//   elements serve                          stays and does the same for each line of its input, a JSON list such as ["cursor", "812"], one after the other. A click
//                                           needs two answers and a short plan nine: starting this program anew took 50 to 120 ms each time, asking it takes 2 to 20
// It prints one line of JSON; "error" is there if something went wrong. A password is never read.
// The idea of pressing by name, and of checking the element again right before, comes from Open Skydive (see THIRD-PARTY.md).
import AppKit
import ApplicationServices
import CoreAudio

let textRoles: Set<String> = ["AXTextField", "AXTextArea", "AXSearchField", "AXComboBox"]
let pressRoles: Set<String> = ["AXButton", "AXCheckBox", "AXRadioButton", "AXMenuItem", "AXMenuButton", "AXPopUpButton", "AXLink",
                               "AXDisclosureTriangle", "AXMenuBarItem", "AXTab", "AXSwitch"]
var started = Date()
func late(_ seconds: Double) -> Bool { Date().timeIntervalSince(started) > seconds }   // a slow app must not hold everything up

var sent = false   // has the press gone out?
func stopped() -> Bool {   // the emergency stop, as in lib/mac-mcp.js
  guard let file = ProcessInfo.processInfo.environment["OFFHAND_STOP_FILE"], !file.isEmpty else { return false }
  return FileManager.default.fileExists(atPath: file)
}

// Every question to another app takes a moment, so most details of a button are asked for together, the first time that one of them
// is needed. (DeepSeek Harness does it like this.) What a field contains is never among them: it could be a password.
let together = [kAXRoleAttribute, kAXSubroleAttribute, kAXPositionAttribute, kAXSizeAttribute, kAXTitleAttribute, kAXDescriptionAttribute,
                "AXPlaceholderValue", kAXTitleUIElementAttribute, kAXChildrenAttribute]
final class Known { var values: [String: CFTypeRef]? }
struct Node {
  let ref: AXUIElement
  private let known = Known()
  init(ref: AXUIElement) { self.ref = ref }
  func get(_ name: String) -> CFTypeRef? {
    if together.contains(name) {
      if known.values == nil { known.values = ask() }
      if let all = known.values { return all[name] }
    }
    var v: CFTypeRef?
    return AXUIElementCopyAttributeValue(ref, name as CFString, &v) == .success ? v : nil
  }
  private func ask() -> [String: CFTypeRef]? {   // nil if this app can't answer several at once: then they are asked one by one
    var answers: CFArray?
    guard AXUIElementCopyMultipleAttributeValues(ref, together as CFArray, [], &answers) == .success, let list = answers as? [CFTypeRef], list.count == together.count else { return nil }
    var out: [String: CFTypeRef] = [:]
    for (name, value) in zip(together, list) {
      if CFGetTypeID(value) == CFNullGetTypeID() { continue }
      if CFGetTypeID(value) == AXValueGetTypeID(), AXValueGetType(value as! AXValue) == .axError { continue }   // it doesn't have this one
      out[name] = value
    }
    return out
  }
  func text(_ name: String) -> String {
    guard let v = get(name) else { return "" }
    let s = (v as? String) ?? (v as? URL)?.absoluteString ?? (v as? NSNumber)?.stringValue ?? ""
    return s.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).joined(separator: " ")
  }
  func node(_ name: String) -> Node? {
    guard let v = get(name), CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
    return Node(ref: v as! AXUIElement)
  }
  func nodes(_ name: String) -> [Node] { ((get(name) as? [AXUIElement]) ?? []).map(Node.init) }
  var role: String { text(kAXRoleAttribute) }
  var children: [Node] { nodes(kAXChildrenAttribute) }
  var parent: Node? { node(kAXParentAttribute) }
  var secure: Bool { text(kAXSubroleAttribute) == "AXSecureTextField" }
  var enabled: Bool { (get(kAXEnabledAttribute) as? Bool) ?? true }
  var frame: CGRect? {
    guard let p = get(kAXPositionAttribute), let s = get(kAXSizeAttribute),
          CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
    var o = CGPoint.zero, z = CGSize.zero
    AXValueGetValue(p as! AXValue, .cgPoint, &o); AXValueGetValue(s as! AXValue, .cgSize, &z)
    return CGRect(origin: o, size: z)
  }
  var actions: [String] {
    var names: CFArray?
    return AXUIElementCopyActionNames(ref, &names) == .success ? (names as? [String] ?? []) : []
  }
  var pressable: Bool { pressRoles.contains(role) }
  // What a person would call it. Web buttons often have only the text inside them.
  var name: String {
    for a in [kAXTitleAttribute, kAXDescriptionAttribute, "AXPlaceholderValue"] { let s = text(a); if !s.isEmpty { return String(s.prefix(200)) } }
    if let t = node(kAXTitleUIElementAttribute) { let s = t.text(kAXValueAttribute); if !s.isEmpty { return String(s.prefix(200)) } }
    if role == "AXStaticText" { return String(text(kAXValueAttribute).prefix(200)) }
    return textRoles.contains(role) ? text(kAXHelpAttribute) : String(texts(of: self, most: 6).joined(separator: " ").prefix(200))
  }
}

func texts(of top: Node, most: Int) -> [String] {   // the written words inside it
  var out: [String] = [], stack = [top], seen = 0
  let begun = Date()                                 // its own time: an app that was slow to answer at first must not lose its headings
  while let n = stack.popLast(), out.count < most, seen < 400, Date().timeIntervalSince(begun) < 1.2 {
    seen += 1
    if n.role == "AXStaticText" { let s = n.text(kAXValueAttribute); if !s.isEmpty { out.append(String(s.prefix(200))) } }
    else if n.role == "AXImage" { let s = n.text(kAXDescriptionAttribute); if !s.isEmpty { out.append(String(s.prefix(80))) } }
    stack.append(contentsOf: n.children.reversed())
  }
  return out
}

func windows(_ app: Node) -> [Node] {   // the one in use first, then dialogs and open menus
  var out: [Node] = []
  func add(_ n: Node?) { if let n = n, !out.contains(where: { CFEqual($0.ref, n.ref) }) { out.append(n) } }
  add(app.node(kAXFocusedWindowAttribute) ?? app.node(kAXMainWindowAttribute) ?? app.nodes(kAXWindowsAttribute).first)
  for w in app.nodes(kAXWindowsAttribute) where w.text(kAXSubroleAttribute).hasSuffix("Dialog") { add(w) }
  for m in app.children where m.role == "AXMenu" { add(m) }
  if let bar = app.node(kAXMenuBarAttribute) {
    for item in bar.children where (item.get(kAXSelectedAttribute) as? Bool) == true { for m in item.children { add(m) } }
  }
  return out
}

// Where this happens: the window's title, the web page's title and address, and the words of a dialog, or the first ones of the window.
func about(_ window: Node?, near: Node?) -> [String: Any] {
  guard let window = window else { return [:] }
  var out: [String: Any] = ["window": String(window.text(kAXTitleAttribute).prefix(200))]
  var page: Node?, sheet: Node?, n = near
  for _ in 0..<40 {
    guard let m = n, !late(2) else { break }
    let r = m.role
    if r == "AXWebArea" { page = page ?? m }
    if r == "AXSheet" || m.text(kAXSubroleAttribute).hasSuffix("Dialog") { sheet = sheet ?? m }
    if r == "AXWindow" { break }
    n = m.parent
  }
  if let p = page {   // the address also by itself: a page can write whatever it likes into its title
    out["page"] = String((p.text(kAXTitleAttribute) + " " + p.text(kAXURLAttribute)).prefix(400)); out["url"] = String(p.text(kAXURLAttribute).prefix(2000))
  }
  out["dialog"] = sheet != nil
  out["words"] = String(texts(of: sheet ?? page ?? window, most: 40).joined(separator: " | ").prefix(1500))
  return out
}

struct Found { let node: Node; let role: String; let name: String; let frame: CGRect }
func everything(_ app: Node) -> (found: [Found], window: Node?, cut: Bool) {
  let all = windows(app)
  var out: [Found] = [], seen = 0
  for w in all {
    let area = w.role == "AXMenu" ? nil : w.frame
    var stack = [w]
    while let n = stack.popLast() {
      seen += 1
      if seen > 4000 || out.count >= 300 || late(2.5) { return (out, all.first, true) }
      let role = n.role, frame = n.frame
      if let f = frame, let a = area, f.width > 0, f.height > 0, !f.intersects(a) { continue }   // scrolled out of sight
      if textRoles.contains(role) || pressRoles.contains(role), let f = frame, f.width > 0, f.height > 0,
         area?.contains(CGPoint(x: f.midX, y: f.midY)) ?? true {
        let name = n.name
        if !name.isEmpty || textRoles.contains(role) { out.append(Found(node: n, role: role, name: name, frame: f)) }
        if role != "AXPopUpButton" && role != "AXMenuItem" { continue }   // what is inside a button belongs to it
      }
      stack.append(contentsOf: n.children.reversed())
    }
  }
  return (out, all.first, false)
}
func describe(_ f: Found) -> [String: Any] {
  var d: [String: Any] = ["role": f.role, "name": f.name, "x": f.frame.midX, "y": f.frame.midY, "w": f.frame.width, "h": f.frame.height, "enabled": f.node.enabled]
  if f.node.secure { d["secure"] = true }
  else if textRoles.contains(f.role) || f.role == "AXCheckBox" || f.role == "AXRadioButton" || f.role == "AXPopUpButton" {
    let v = f.node.text(kAXValueAttribute); if !v.isEmpty { d["value"] = String(v.prefix(60)) }
  }
  return d
}

// MARK: - The words of a window, in the order in which they are read, also those that are scrolled out of sight
// What is in a field is asked for only once it is clear that it isn't a password.
let browsers = chromes + ["com.apple.Safari", "org.mozilla.firefox"]
let noWords: Set<String> = ["AXMenuBar", "AXMenu", "AXScrollBar", "AXSplitter", "AXColumn", "AXImage", "AXProgressIndicator", "AXBusyIndicator", "AXSlider", "AXValueIndicator", "AXGrowArea"]
func window(_ app: Node, _ at: ArraySlice<String>) -> Node? {   // the one with this frame, or the one in use
  let n = at.prefix(4).compactMap(Double.init), only = at.last == "only"
  guard n.count == 4 else { return only ? nil : windows(app).first }
  func away(_ w: Node) -> Double { guard let f = w.frame else { return .infinity }; return abs(f.minX - n[0]) + abs(f.minY - n[1]) + abs(f.width - n[2]) + abs(f.height - n[3]) }
  let best = app.nodes(kAXWindowsAttribute).min { away($0) < away($1) }
  return best.map { away($0) < 40 } == true ? best : only ? nil : windows(app).first
}
// What stands side by side in a window, such as two chats: strips from top to bottom with hardly a word between them. It goes by where the words are to be seen,
// because many pages don't tell their boxes. A field counts more than its height: where one writes is as wide as the chat above it.
func columns(_ w: Node, web only: Bool) -> [ClosedRange<CGFloat>] {
  guard let area = w.frame, area.width > 200, area.height > 100 else { return [] }
  let step: CGFloat = 4
  var full = [CGFloat](repeating: 0, count: Int(area.width / step) + 1), stack = [(w, !only)], seen = 0, fields: [CGRect] = []
  while let (n, web) = stack.popLast(), seen < 6000, !late(3) {
    seen += 1
    let role = n.role, here = web || role == "AXWebArea"
    if let f = n.frame, f.width > 0, f.height > 0, !f.intersects(area) { continue }              // scrolled out of sight
    let field = textRoles.contains(role), last = field || role == "AXStaticText" || pressRoles.contains(role) && role != "AXLink"
    if last, here, let f = n.frame?.intersection(area), !f.isNull, f.width < area.width * 0.9 {
      let high = field ? max(f.height, area.height * 0.1) : f.height
      if field && f.width > area.width * 0.15 && f.midY > area.midY { fields.append(f) }
      for i in stride(from: Int((f.minX - area.minX) / step), through: Int((f.maxX - area.minX) / step), by: 1) where full.indices.contains(i) { full[i] += high }
    }
    if !last && !noWords.contains(role) { stack.append(contentsOf: n.children.map { ($0, here) }) }
  }
  let two = fields.sorted { $0.width > $1.width }.prefix(2).sorted { $0.minX < $1.minX }           // two places to write, side by side: then the border is between them
  if two.count == 2, two[0].maxX <= two[1].minX + 4, abs(two[0].width - two[1].width) < area.width * 0.3 { return [two[0].minX...two[0].maxX, max(two[1].minX, two[0].maxX)...two[1].maxX] }
  var out: [ClosedRange<CGFloat>] = [], from: Int?
  for i in 0...full.count {
    let words = i < full.count && full[i] >= area.height * 0.06
    if words { if from == nil { from = i } } else if let a = from {
      let r = (area.minX + CGFloat(a) * step)...(area.minX + CGFloat(i) * step); from = nil
      if let l = out.last, r.lowerBound - l.upperBound < 16 { out[out.count - 1] = l.lowerBound...r.upperBound } else { out.append(r) }
    }
  }
  return out
}
func half(_ w: Node, _ side: String, web only: Bool) -> ClosedRange<CGFloat>? {   // from where to where that side goes: one of the two widest columns, or half of the window if there are no two
  guard side == "left" || side == "right", let area = w.frame else { return nil }
  func wide(_ r: ClosedRange<CGFloat>) -> CGFloat { r.upperBound - r.lowerBound }
  let all = columns(w, web: only), two = all.filter { wide($0) > area.width * 0.12 }.sorted { wide($0) > wide($1) }.prefix(2).sorted { $0.lowerBound < $1.lowerBound }
  guard two.count == 2 else { return side == "left" ? area.minX...area.midX : area.midX...area.maxX }
  let me = side == "left" ? two[0] : two[1], before = all.last { $0.upperBound <= me.lowerBound }, after = all.first { $0.lowerBound >= me.upperBound }
  let most: CGFloat = 60                                                                            // what is further away than this belongs to something else, such as a list on the left
  return (before.map { ($0.upperBound + me.lowerBound) / 2 } ?? max(area.minX, me.lowerBound - most))...(after.map { ($0.lowerBound + me.upperBound) / 2 } ?? min(area.maxX, me.upperBound + most))
}
let stops = "^(stop|interrupt)\\b(?! (sharing|recording|watching|following))"
func words(_ w: Node, _ at: ClosedRange<CGFloat>?, end: Bool, most: Int, web only: Bool) -> (text: String, more: Bool, stop: Bool) {
  enum Step { case node(Node, row: Bool, web: Bool, page: Bool), edge(String) }
  var out: [String] = [], size = 0, seen = 0, gap = "", hold = false, more = false, stop = false
  let begun = Date(), tall = (w.frame?.height ?? 800) * 0.4
  func edge(_ e: String) { if !hold && (e == "\n" || gap.isEmpty) { gap = e } }              // a new line counts more than a new cell
  func add(_ s: String) {
    let empty = s.allSatisfy { $0.isWhitespace }
    if empty && (s.isEmpty || out.isEmpty || !gap.isEmpty) { return }
    if let last = out.last {
      let (a, b) = end ? (s, last) : (last, s)                                                   // from the end, everything comes the other way round
      let close = a.last?.isWhitespace == true || b.first?.isWhitespace == true || ".,;:!?)]}'’”%".contains(b.first!) || "([{“‘$".contains(a.last!)
      out.append(gap.isEmpty ? close ? "" : " " : gap)
    }
    out.append(s); size += s.count; gap = ""; hold = false
  }
  func value(_ n: Node) -> String { ((n.get(kAXValueAttribute) as? String) ?? "").replacingOccurrences(of: "\r\n", with: "\n").filter { $0 != "\u{FFFC}" && $0 != "\u{200B}" } }
  var stack: [Step] = [.node(w, row: false, web: !only, page: false)]
  while let step = stack.popLast() {
    guard case let .node(n, row, web, before) = step else { if case let .edge(e) = step { edge(e) }; continue }
    seen += 1
    if size >= most || seen > 12_000 || Date().timeIntervalSince(begun) > 3 { more = true; break }
    let role = n.role, line = row ? "\t" : "\n"
    if noWords.contains(role) { continue }
    if let at, let f = n.frame, f.width > 0, f.height > 0, f.maxX <= at.lowerBound || f.minX >= at.upperBound { continue }   // all of it is on the other side
    let page = before || role == "AXWebArea", here = web || page                                    // in a page, words that follow each other belong to one line
    func outside() -> Bool { guard let at, let f = n.frame, f.width > 0 else { return false }; return !at.contains(f.midX) }
    func alone(_ s: String) { if !s.isEmpty { edge(line); add(s); edge(line) } }
    if role == "AXStaticText" {
      if !here || outside() || n.parent.map({ CFEqual($0.ref, w.ref) }) == true && n.text(kAXValueAttribute) == n.parent?.text(kAXTitleAttribute) { continue }   // the last: the window's own title
      let s = value(n); if page { add(s) } else { alone(s.trimmingCharacters(in: .whitespacesAndNewlines)) }
      continue
    }
    if textRoles.contains(role) {
      if !here || outside() { continue }
      let s = n.secure ? "" : value(n).trimmingCharacters(in: .whitespacesAndNewlines), name = n.name
      if s.count > 200 || (n.frame?.height ?? 0) > tall && !s.isEmpty { alone(s) }              // a document, and not a field in a form
      else { alone("[field" + (name.isEmpty ? "" : " \"" + name.prefix(80) + "\"") + (s.isEmpty || s == name ? "" : ": " + s) + "]") }
      continue
    }
    if role == "AXListMarker" { let s = value(n).trimmingCharacters(in: .whitespaces); if !s.isEmpty && here { if end { gap = " " }; add(s); if !end { gap = " "; hold = true } }; continue }
    if role == "AXHeading" { if here && !outside() { let s = texts(of: n, most: 20).joined(separator: " "); alone(s.isEmpty ? "" : "# " + s) }; continue }
    if pressRoles.contains(role) && role != "AXLink" {                                             // only what can be read on it: not the names of buttons with just a symbol
      if !here || outside() { continue }
      if n.name.lowercased().range(of: stops, options: .regularExpression) != nil && n.enabled { stop = true }
      let title = n.text(kAXTitleAttribute), s = title.isEmpty || title == n.text(kAXDescriptionAttribute) ? texts(of: n, most: 8).joined(separator: " ") : title
      if role == "AXCheckBox" {
        let box = (n.get(kAXValueAttribute) as? NSNumber)?.boolValue == true ? "[x]" : "[ ]"
        if page { add(box) } else { alone(box + (s.isEmpty ? "" : " " + s)) }                        // in a page, the words beside it follow by themselves
      } else if !s.isEmpty { alone("[" + s.prefix(160) + "]") }
      continue
    }
    let rows = ["AXTable", "AXOutline"].contains(role) ? n.children.filter { $0.role == "AXRow" } : [], inner = rows.isEmpty ? n.children : rows   // not the same words again by columns
    if role == "AXLink" { if inner.isEmpty { if here && !outside() { add(n.name) } } else { stack.append(contentsOf: (end ? inner : inner.reversed()).map { .node($0, row: row, web: here, page: page) }) }; continue }
    let flows = n.text(kAXSubroleAttribute).hasSuffix("StyleGroup"), around = flows ? [] : [Step.edge(role == "AXRow" ? "\n" : line)]
    stack += around + (end ? inner : inner.reversed()).map { .node($0, row: row || role == "AXRow", web: here, page: page) } + around
  }
  var text = (end ? out.reversed() : out).joined()
  for (a, b) in [("[ \\t]+\n", "\n"), ("\n\t+", "\n"), ("\t{2,}", "\t"), ("\n{3,}", "\n\n")] { text = text.replacingOccurrences(of: a, with: b, options: .regularExpression) }
  return (text.trimmingCharacters(in: .whitespacesAndNewlines), more, stop)
}
func around(_ n: Node) -> String {   // the words beside it: what the button is about
  var m = n.parent
  for _ in 0..<8 {
    guard let k = m, k.role != "AXWindow", k.role != "AXWebArea", !late(3) else { break }
    let t = texts(of: k, most: 40).joined(separator: " "); if t.count > 60 { return String(t.prefix(1500)) }
    m = k.parent
  }
  return ""
}
func oneButton(_ w: Node, _ at: ClosedRange<CGFloat>?, _ name: String, web only: Bool) -> (Found?, String) {
  guard let area = w.frame else { return (nil, "none") }
  var all: [Found] = [], stack = [(w, !only)], seen = 0
  while let (n, web) = stack.popLast(), seen < 8000, !late(3) {
    seen += 1
    let role = n.role, here = web || role == "AXWebArea"
    if let f = n.frame, f.width > 0, f.height > 0, !f.intersects(area) { continue }              // out of sight
    if pressRoles.contains(role), here, let f = n.frame, f.width > 0, area.contains(CGPoint(x: f.midX, y: f.midY)), at?.contains(f.midX) ?? true, plainTitle(n.name) == plainTitle(name), n.enabled {
      all.append(Found(node: n, role: role, name: n.name, frame: f)); continue
    }
    stack.append(contentsOf: n.children.map { ($0, here) })
  }
  return all.count == 1 ? (all[0], "") : (nil, all.isEmpty ? "none" : "several")
}
func fieldThere(_ w: Node, _ at: ClosedRange<CGFloat>?, web only: Bool) -> [String: Any] {
  guard let area = w.frame else { return ["error": "none"] }
  var best: Found?, stack = [(w, !only)], seen = 0
  while let (n, web) = stack.popLast(), seen < 6000, !late(3) {
    seen += 1
    let role = n.role, here = web || role == "AXWebArea"
    if let f = n.frame, f.width > 0, f.height > 0, !f.intersects(area) { continue }
    if textRoles.contains(role) {
      if here, !n.secure, role != "AXSearchField", let f = n.frame, f.width >= 80, f.height >= 12, area.contains(CGPoint(x: f.midX, y: f.midY)), at?.contains(f.midX) ?? true, n.enabled,
         best == nil || f.maxY > best!.frame.maxY { best = Found(node: n, role: role, name: n.name, frame: f) }
      continue
    }
    stack.append(contentsOf: n.children.map { ($0, here) })
  }
  return best.map(describe) ?? ["error": "none"]
}

// MARK: - Browser tabs, by their titles. (Closing a tab with its own button, and checking that only this one is gone: the idea is Hover's, see THIRD-PARTY.md.)
struct Tab { let node: Node; let title: String }
func tabs(_ app: Node) -> [Tab] {
  var out: [Tab] = [], stack = [windows(app).first].compactMap { $0 }, seen = 0
  while let n = stack.popLast(), seen < 1500, out.count < 200 {
    seen += 1
    let role = n.role
    if role == "AXWebArea" || role == "AXMenu" { continue }   // a page can draw tabs of its own
    if role == "AXRadioButton" { if n.text(kAXSubroleAttribute) == "AXTabButton" || n.parent?.role == "AXTabGroup" { out.append(Tab(node: n, title: n.name)) }; continue }
    stack.append(contentsOf: n.children.reversed())
  }
  return out
}
func closeButton(_ t: Tab) -> Node? {
  let all = t.node.children.filter { $0.role == "AXButton" }, named = all.filter { $0.name.lowercased().hasPrefix("close") }
  return named.count == 1 ? named[0] : all.count == 1 ? all[0] : nil
}
func closeTabs(_ app: Node, _ titles: [String]) -> [String: Any] {
  var closed: [String] = [], left: [String] = [], by = [String]()   // by: these show no close button, so they have to be selected first
  for title in titles {
    if stopped() { return ["error": "stopped", "closed": closed] }
    let before = tabs(app)
    guard before.count > 1, let t = before.first(where: { $0.title == title }) else { left.append(title); continue }   // never the last one: that would close the window
    guard let b = closeButton(t) else { by.append(title); continue }
    sent = true
    _ = AXUIElementPerformAction(b.ref, kAXPressAction as CFString)   // once, whatever it answers: only the tabs that are there afterwards count
    var wanted = before.map(\.title); wanted.remove(at: wanted.firstIndex(of: title)!)
    let until = Date().addingTimeInterval(1.5); var gone = false
    while !gone && Date() < until { gone = tabs(app).count < before.count; if !gone { usleep(40_000) } }
    if gone { closed.append(title) } else { left.append(title); break }   // it asks something, perhaps: then nothing more is closed
  }
  return ["closed": closed, "left": left, "noButton": by, "tabs": tabs(app).map(\.title)]
}

// MARK: - Chrome builds the list of what is on a page only when somebody asks for it, and is ready a moment later
let chromes = ["com.google.Chrome", "com.brave.Browser", "com.microsoft.edgemac", "company.thebrowser.Browser", "org.chromium.Chromium", "com.vivaldi.Vivaldi", "com.operasoftware.Opera"]
func webPage(_ app: Node) -> Node? {
  var stack = [windows(app).first].compactMap { $0 }, seen = 0
  while let n = stack.popLast(), seen < 400 { seen += 1; if n.role == "AXWebArea" { return n }; stack.append(contentsOf: n.children.reversed()) }
  return nil
}
func askChrome(_ app: Node, _ pid: pid_t) {
  guard let id = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier, chromes.contains(where: { id.hasPrefix($0) }) else { return }
  if (app.get("AXEnhancedUserInterface") as? Bool) != true { AXUIElementSetAttributeValue(app.ref, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue) }
}
func waitForPage(_ app: Node, _ most: Double, any: Bool = false) {   // only while there is a page and nothing in it yet
  let until = Date().addingTimeInterval(most)
  while Date() < until, let p = webPage(app), p.children.isEmpty, any || p.text(kAXURLAttribute).hasPrefix("http") { usleep(40_000) }
}

// MARK: - Menu commands, without opening the menus. (The idea is Dardo's and Benson's, see THIRD-PARTY.md.)
func plainTitle(_ s: String) -> String {
  s.lowercased().replacingOccurrences(of: "…", with: "").replacingOccurrences(of: "...", with: "").replacingOccurrences(of: "’", with: "'")
    .filter { !"“”\"".contains($0) }.trimmingCharacters(in: .whitespaces)
}
func menuCommand(_ bar: Node?, _ path: String, _ press: Bool) -> [String: Any] {
  guard let bar else { return ["error": "no menus"] }
  let steps = path.components(separatedBy: ">").map(plainTitle).filter { !$0.isEmpty }
  var items = Array(bar.children.dropFirst()), way: [String] = []      // never the Apple menu: it can restart the Mac
  func names() -> [String] { items.filter { $0.enabled }.map { $0.text(kAXTitleAttribute) }.filter { !$0.isEmpty }.prefix(60).map { String($0.prefix(80)) } }
  for (i, step) in steps.enumerated() {
    let same = items.filter { plainTitle($0.text(kAXTitleAttribute)) == step }
    guard same.count == 1, !late(2.5) else { return ["error": same.isEmpty ? "none" : "several", "in": way.joined(separator: " > "), "there": names()] }
    let item = same[0], inside = item.children.first { $0.role == "AXMenu" }
    way.append(item.text(kAXTitleAttribute))
    if i + 1 < steps.count { items = inside?.children ?? []; continue }
    if let inside { items = inside.children; return ["error": "menu", "in": way.joined(separator: " > "), "there": names()] }
    guard item.enabled else { return ["error": "disabled", "path": way.joined(separator: " > ")] }
    let found: [String: Any] = ["path": way.joined(separator: " > "), "name": way.last!]
    if !press { return found }
    if stopped() { return ["error": "stopped"] }
    sent = true
    let result = AXUIElementPerformAction(item.ref, kAXPressAction as CFString)
    if result == .actionUnsupported || result == .notImplemented { return ["error": "none"] }
    return found.merging(["done": result == .success ? "press" : "unsure"]) { a, _ in a }
  }
  return ["error": "menu", "in": "", "there": names()]
}

// MARK: - Music and videos
func someAppPlays() -> Bool {   // as in lib/ears.swift. Asking needs no permission
  func address(_ what: AudioObjectPropertySelector) -> AudioObjectPropertyAddress { AudioObjectPropertyAddress(mSelector: what, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain) }
  var all = address(kAudioHardwarePropertyProcessObjectList), size: UInt32 = 0
  let system = AudioObjectID(kAudioObjectSystemObject)
  guard AudioObjectGetPropertyDataSize(system, &all, 0, nil, &size) == noErr else { return false }
  var apps = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
  guard AudioObjectGetPropertyData(system, &all, 0, nil, &size, &apps) == noErr else { return false }
  return apps.prefix(Int(size) / MemoryLayout<AudioObjectID>.size).contains { app in
    var on: UInt32 = 0, pid: pid_t = 0, n = UInt32(4), m = UInt32(MemoryLayout<pid_t>.size)
    var running = address(kAudioProcessPropertyIsRunningOutput), owner = address(kAudioProcessPropertyPID)
    guard AudioObjectGetPropertyData(app, &running, 0, nil, &n, &on) == noErr, on != 0, AudioObjectGetPropertyData(app, &owner, 0, nil, &m, &pid) == noErr else { return false }
    var name = [CChar](repeating: 0, count: 256); proc_name(pid, &name, 256)
    return !String(cString: name).hasPrefix("ears-")                  // Offhand's own ears may hold the loudspeaker open
  }
}
func mediaKey(_ key: String) -> [String: Any] {
  guard let code = ["pause": 16, "play": 16, "next": 17, "previous": 18][key] else { return ["error": "usage"] }
  let plays = someAppPlays()
  if ProcessInfo.processInfo.environment["OFFHAND_MEDIA_ASK"] != nil { return ["plays": plays] }     // for tests: only looks
  if plays == (key == "play") { return ["error": plays ? "plays" : "silent"] }                       // the same key pauses and plays, so it must not be pressed blindly
  if stopped() { return ["error": "stopped"] }
  guard AXIsProcessTrusted() else { return ["error": "permission"] }
  sent = true
  for down in [true, false] {
    NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: NSEvent.ModifierFlags(rawValue: down ? 0xa00 : 0xb00), timestamp: 0, windowNumber: 0, context: nil,
                       subtype: 8, data1: code << 16 | (down ? 0xa : 0xb) << 8, data2: -1)?.cgEvent?.post(tap: .cghidEventTap)
    usleep(12_000)
  }
  if key == "play" {                                                 // did it begin? If not, the AI has to find something to play
    for _ in 0..<30 { if someAppPlays() { return ["done": "press"] }; usleep(50_000) }
    return ["error": "silent"]
  }
  return ["done": "press"]
}

// MARK: - Which apps are open, and quitting them. This needs no permission.
func openApps() -> [[String: Any]] {   // not the helpers in the menu bar, and no parts of macOS
  let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
  return NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && !$0.isTerminated }
    .map { ["name": $0.localizedName ?? "", "pid": Int($0.processIdentifier), "front": $0.processIdentifier == front] }
}
func quit(_ pids: [pid_t]) -> [String: Any] {   // politely: an app with unsaved work asks first, and then it is still there
  func there(_ pid: pid_t) -> Bool { kill(pid, 0) == 0 }
  for pid in pids {
    if stopped() { return ["error": "stopped"] }
    if let a = NSRunningApplication(processIdentifier: pid) { sent = true; _ = a.terminate() }
  }
  let until = Date().addingTimeInterval(4)
  while pids.contains(where: there) && Date() < until && !stopped() { RunLoop.current.run(until: Date().addingTimeInterval(0.05)) }
  return ["left": pids.filter(there).map { Int($0) }]
}

func answer(_ args: [String]) -> [String: Any] {
  if args.first == "apps" { return ["apps": openApps()] }
  if args.first == "quit" { return quit(args.dropFirst().compactMap { Int32($0) }) }
  if args.first == "media" { return mediaKey(args.count > 1 ? args[1] : "") }
  guard args.count >= 2, let pid = Int32(args[1]) else { return ["error": "usage"] }
  var app = Node(ref: pid == 0 ? AXUIElementCreateSystemWide() : AXUIElementCreateApplication(pid))
  AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.7)   // for everything this program asks
  if args[0] != "front" {
    guard AXIsProcessTrusted() || pid == getpid() else { return ["error": "permission"] }
    AXUIElementSetAttributeValue(app.ref, "AXManualAccessibility" as CFString, kCFBooleanTrue)   // apps made with Electron only then have names
    askChrome(app, pid)
  }
  switch args[0] {
  case "at":
    guard args.count == 4, let x = Float(args[2]), let y = Float(args[3]) else { return ["error": "usage"] }
    var hit: AXUIElement?
    guard AXUIElementCopyElementAtPosition(app.ref, x, y, &hit) == .success, let ref = hit else { return ["error": "nothing there"] }
    var chain: [[String: Any]] = [], n: Node? = Node(ref: ref), window: Node?
    let first = n
    var owner: pid_t = 0
    if pid == 0, AXUIElementGetPid(ref, &owner) == .success { app = Node(ref: AXUIElementCreateApplication(owner)) }
    for i in 0..<40 {   // a click on the words of a button is a click on the button
      guard let m = n, !late(1.5) else { break }
      let role = m.role
      if role == "AXWindow" { window = m; break }
      if i < 6 && (i == 0 || m.pressable || textRoles.contains(role)) { chain.append(["role": role, "name": m.name, "secure": m.secure]) }
      n = m.parent
    }
    return about(window ?? windows(app).first, near: first).merging(["chain": chain, "pid": Int(owner == 0 ? pid : owner)]) { a, _ in a }
  case "focus":
    let f = app.node(kAXFocusedUIElementAttribute), w = windows(app).first
    var out = about(w, near: f)
    if let f = f { out["role"] = f.role; out["name"] = f.name; out["secure"] = f.secure }
    let sheet = w?.children.first { $0.role == "AXSheet" }
    if let b = sheet?.node(kAXDefaultButtonAttribute) ?? w?.node(kAXDefaultButtonAttribute) { out["button"] = b.name }
    return out
  case "cursor":
    guard let f = app.node(kAXFocusedUIElementAttribute) else { return ["error": "nothing"] }
    var out: [String: Any] = ["role": f.role, "name": textRoles.contains(f.role) || pressRoles.contains(f.role) ? f.name : ""]
    out["window"] = (app.node(kAXFocusedWindowAttribute) ?? app.node(kAXMainWindowAttribute))?.text(kAXTitleAttribute) ?? ""
    if let r = f.frame { out["x"] = Int(r.midX); out["y"] = Int(r.midY) }
    return out
  case "tabs": return ["tabs": tabs(app).map(\.title), "selected": tabs(app).first { ($0.node.get(kAXValueAttribute) as? NSNumber)?.boolValue == true }?.title ?? ""]
  case "closetabs": return closeTabs(app, Array(args.dropFirst(2)))
  case "menu": return menuCommand(app.node(kAXMenuBarAttribute), args.count > 2 ? args[2] : "", args.count > 3 && args[3] == "press")
  case "page":
    guard let p = webPage(app) else { return ["error": "no page"] }
    var out: [String: Any] = ["url": String(p.text(kAXURLAttribute).prefix(2000))]
    if let l = p.get("AXLoaded") as? Bool { out["loaded"] = l && ((p.get("AXLoadingProgress") as? NSNumber)?.doubleValue ?? 1) >= 1 }
    return out
  case "text", "field":
    let id = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? "", browser = browsers.contains { id.hasPrefix($0) }, text = args[0] == "text"
    guard args.count > (text ? 4 : 2) else { return ["error": "usage"] }
    waitForPage(app, 1.5, any: true)
    guard let w = window(app, args.dropFirst(text ? 5 : 3)) else { return ["error": "no window"] }
    var at = half(w, args[2], web: browser)
    var out: [String: Any] = ["window": String(w.text(kAXTitleAttribute).prefix(200))]
    if !text { return out.merging(fieldThere(w, at, web: browser)) { a, _ in a } }
    var found = words(w, at, end: args[3] == "end", most: Int(args[4]) ?? 10_000, web: browser)
    while found.text.count < 40 && !late(1.6) && (found.text.isEmpty || webPage(app) != nil) {                                                    // some build the list of what they show only when somebody asks, and are ready a moment later
      usleep(150_000); at = half(w, args[2], web: browser); let again = words(w, at, end: args[3] == "end", most: Int(args[4]) ?? 10_000, web: browser); if again.text.count >= found.text.count { found = again }
    }
    out["text"] = found.text; out["more"] = found.more; if found.stop { out["stop"] = true }
    if browser, let p = webPage(app) { out["url"] = String(p.text(kAXURLAttribute).prefix(500)) }
    return out
  case "button":
    guard args.count >= 7, let x = Double(args[5]), let y = Double(args[6]) else { return ["error": "usage"] }
    let id = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? "", browser = browsers.contains { id.hasPrefix($0) }
    guard let w = window(app, args.dropFirst(7)) else { return ["error": "no window"] }
    let (found, why) = oneButton(w, half(w, args[2], web: browser), args[3], web: browser)
    guard let f = found else { return ["error": why] }
    if args[4] != "press" { return describe(f).merging(about(w, near: f.node)) { a, _ in a }.merging(["around": around(f.node)]) { a, _ in a } }
    guard hypot(f.frame.midX - x, f.frame.midY - y) <= 40 else { return ["error": "changed"] }
    guard f.node.actions.contains(kAXPressAction) else { return ["error": "no press"] }
    if stopped() { return ["error": "stopped"] }
    sent = true
    let result = AXUIElementPerformAction(f.node.ref, kAXPressAction as CFString)
    return result == .actionUnsupported || result == .notImplemented ? ["error": "no press"] : ["done": result == .success ? "press" : "unsure"]
  case "list":
    waitForPage(app, 1)
    let all = everything(app)
    return ["window": all.window?.text(kAXTitleAttribute) ?? "", "items": all.found.map(describe), "cut": all.cut]
  case "press":
    guard args.count == 6, let x = Double(args[4]), let y = Double(args[5]) else { return ["error": "usage"] }
    func away(_ f: Found) -> Double { hypot(f.frame.midX - x, f.frame.midY - y) }
    let same = everything(app).found.filter { $0.role == args[2] && $0.name == args[3] && away($0) <= 40 }.min { away($0) < away($1) }
    guard let f = same else { return ["error": "changed"] }
    guard f.node.enabled else { return ["error": "disabled"] }
    if textRoles.contains(f.role) {
      return AXUIElementSetAttributeValue(f.node.ref, kAXFocusedAttribute as CFString, kCFBooleanTrue) == .success ? ["done": "focus"]
        : ["click": true, "x": f.frame.midX, "y": f.frame.midY]
    }
    guard f.node.actions.contains(kAXPressAction) else { return ["click": true, "x": f.frame.midX, "y": f.frame.midY] }
    if stopped() { return ["error": "stopped"] }   // finding it may have taken a moment
    sent = true
    // Once the press has been sent, only these answers prove that nothing happened. Any other error, such as no answer
    // in time because a dialog opened, may come after the press has worked. It must never lead to a second one.
    let result = AXUIElementPerformAction(f.node.ref, kAXPressAction as CFString)
    switch result {
    case .success: return ["done": "press"]
    case .actionUnsupported, .notImplemented: return ["click": true, "x": f.frame.midX, "y": f.frame.midY]
    default: return ["done": "unsure", "code": Int(result.rawValue)]
    }
  case "front":
    guard let a = NSRunningApplication(processIdentifier: pid) else { return ["error": "gone"] }
    return ["done": a.activate() ? "front" : "asked"]
  default: return ["error": "usage"]
  }
}
// MARK: - The clipboard

// Pasting is the only way to enter any text into any app, but it borrows your clipboard. This offers the text without handing it out,
// so it notices when an app takes it, and gives you your clipboard back right after that: no fixed wait that is too long for most
// apps and too short for a slow one. Programs that keep a history of the clipboard are asked to leave it alone, and it isn't shared
// with your other devices. If you copy something yourself meanwhile, that stays.
// (The idea, and offering the data only on demand, come from DeepSeek Harness, see THIRD-PARTY.md.)
//   in    the number of bytes, a line break, the text; then "go" right before Cmd+V is pressed. The end of the input means: never mind
//   out   "ready"; after "go" either "go" (it is still on the clipboard, so paste now) or "replaced" (you have copied something else just then);
//         then "taken", "untouched" (no app wanted it), "unsure" (somebody read it before it was pasted: a fixed wait) or "replaced"
final class Offer: NSObject, NSPasteboardItemDataProvider {
  let text: String
  private let lock = NSLock()
  private var at: Date?
  init(_ text: String) { self.text = text }
  var takenAt: Date? { lock.withLock { at } }
  func pasteboard(_ pasteboard: NSPasteboard?, item: NSPasteboardItem, provideDataForType type: NSPasteboard.PasteboardType) {
    item.setString(text, forType: type)
    lock.withLock { if at == nil { at = Date() } }
  }
}
func lendClipboard() -> Never {
  for s in [SIGTERM, SIGINT, SIGHUP, SIGPIPE] { signal(s, SIG_IGN) }   // whatever happens to Offhand meanwhile: you get your clipboard back
  func say(_ s: String) { print(s); fflush(stdout) }
  let input = FileHandle.standardInput
  var head = Data()
  while let b = try? input.read(upToCount: 1), b.count == 1, b[0] != 10 { head.append(b) }
  guard let size = Int(String(decoding: head, as: UTF8.self)), size > 0, let data = try? input.read(upToCount: size), data.count == size, let text = String(data: data, encoding: .utf8)
  else { say("error"); exit(1) }
  let name = ProcessInfo.processInfo.environment["OFFHAND_PASTEBOARD"] ?? ""      // tests use one of their own
  let board = name.isEmpty ? NSPasteboard.general : NSPasteboard(name: NSPasteboard.Name(name))
  let yours: [[(NSPasteboard.PasteboardType, Data)]] = (board.pasteboardItems ?? []).map { item in item.types.compactMap { t in item.data(forType: t).map { (t, $0) } } }
  let offer = Offer(text), item = NSPasteboardItem()
  item.setDataProvider(offer, forTypes: [.string])
  for mark in ["org.nspasteboard.TransientType", "org.nspasteboard.ConcealedType"] { item.setData(Data(), forType: NSPasteboard.PasteboardType(mark)) }
  board.prepareForNewContents(with: .currentHostOnly)
  let ok = board.writeObjects([item]), mine = board.changeCount
  func giveBack() {
    guard board.changeCount == mine else { return }     // you have copied something yourself
    board.clearContents()
    board.writeObjects(yours.map { old in let i = NSPasteboardItem(); for (t, d) in old { i.setData(d, forType: t) }; return i })
  }
  guard ok else { giveBack(); say("error"); exit(1) }
  final class Word: @unchecked Sendable { let lock = NSLock(); var pressed: Date?, over = false }
  let word = Word()
  Thread.detachNewThread {
    if readLine() == "go" { word.lock.withLock { word.pressed = Date() }; _ = readLine() }
    word.lock.withLock { word.over = true }
  }
  say("ready")
  let began = Date()
  var told = false                                     // has "go" been answered?
  while true {
    RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.005))
    let (go, end) = word.lock.withLock { (word.pressed, word.over) }, now = Date()
    if end || go == nil && now.timeIntervalSince(began) > 3 { giveBack(); say("cancelled"); exit(0) }
    guard let go else { continue }
    let taken = offer.takenAt
    if board.changeCount != mine && (taken == nil || !told) { say("replaced"); exit(0) }   // what would be pasted now is yours, and not the text
    if !told { told = true; say("go") }
    // Whoever took it before "go" can't have been the app. Then nobody can tell when the app does, so a fixed time has to do.
    if let taken, taken <= go { if now.timeIntervalSince(go) > 0.45 { giveBack(); say("unsure"); exit(0) }; continue }
    if let taken, now.timeIntervalSince(taken) > 0.05, now.timeIntervalSince(go) > 0.15 { giveBack(); say("taken"); exit(0) }
    if taken == nil && now.timeIntervalSince(go) > 1.5 { giveBack(); say("untouched"); exit(0) }
  }
}

func json(_ d: [String: Any]) -> String {
  (try? JSONSerialization.data(withJSONObject: d, options: [.sortedKeys])).flatMap { String(data: $0, encoding: .utf8) } ?? "{\"error\":\"json\"}"
}

#if !FIXTURE
// For the instant click (clickWhen in lib/mac-mcp.js): what is there now, at the very moment when it wants to click.
func answerEach(_ pid: String) -> Never {
  signal(SIGPIPE, SIG_IGN)
  _ = answer(["at", pid, "0", "0"])                    // the first question of all takes longer
  print("ready"); fflush(stdout)
  while let line = readLine() {
    let place = line.split(separator: " ").map(String.init), done = DispatchSemaphore(value: 0)
    final class Said: @unchecked Sendable { var text = "" }
    let said = Said(); started = Date()
    Thread.detachNewThread { said.text = json(answer(["at", pid] + place)); done.signal() }
    let ok = done.wait(timeout: .now() + 0.25) == .success
    print(ok ? said.text : "{\"error\":\"too slow\"}"); fflush(stdout)
    if !ok { exit(1) }
  }
  exit(0)
}
// How long one question may take. After that, nobody knows what the app does with it, so the answer says so, and this program ends.
func patience(_ command: String) -> Double { ["quit", "text", "field", "button"].contains(command) ? 7 : command == "closetabs" ? 20 : 4 }
func serve() -> Never {
  signal(SIGPIPE, SIG_IGN)
  Thread.detachNewThread {
    while let line = readLine() {
      guard let args = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String], !args.isEmpty, args[0] != "clipboard" else { print("{\"error\":\"usage\"}"); fflush(stdout); continue }
      final class Said: @unchecked Sendable { var text = "" }
      let said = Said(), done = DispatchSemaphore(value: 0)
      DispatchQueue.main.async { autoreleasepool { started = Date(); sent = false; said.text = json(answer(args)) }; done.signal() }     // on the main thread, as when it is started for one question
      let ok = done.wait(timeout: .now() + patience(args[0])) == .success
      print(ok ? said.text : sent ? "{\"done\":\"unsure\"}" : "{\"error\":\"too slow\"}"); fflush(stdout)
      if !ok { exit(1) }
    }
    exit(0)                                            // the end of its input: whoever asked is gone
  }
  RunLoop.main.add(Port(), forMode: .default)          // macOS keeps the list of apps up to date only while this loop runs
  RunLoop.main.run(); exit(0)
}
@main struct Main { static func main() {
  if CommandLine.arguments.dropFirst().first == "serve" { serve() }
  if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "each" { answerEach(CommandLine.arguments[2]) }
  if CommandLine.arguments.dropFirst().first == "clipboard" {
    DispatchQueue.global().asyncAfter(deadline: .now() + 8) { exit(1) }
    lendClipboard()
  }
  DispatchQueue.global().asyncAfter(deadline: .now() + patience(CommandLine.arguments.dropFirst().first ?? "")) { print(sent ? "{\"done\":\"unsure\"}" : "{\"error\":\"too slow\"}"); fflush(stdout); exit(1) }   // never hold everything up
  print(json(answer(Array(CommandLine.arguments.dropFirst())))) } }
#endif
