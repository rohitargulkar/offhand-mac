// Clicks, scrolls and types in one window that may be behind others, without moving the pointer or bringing it to the front.
// lib/mac-mcp.js runs it, once for each action, and only if you have switched that on (/background on).
//   background click PID WINDOW X Y left|right|middle COUNT FLAGS      X and Y are points on the screen
//   background scroll PID WINDOW X Y DX DY                             in lines
//   background text PID                                               the text comes on the standard input
//   background front                                                  the process ID of the app that you are using
// It prints one line of JSON. "sent" only means that macOS has taken it: some apps ignore such clicks, so look at the picture.
//
// macOS has no official way to click in a covered window. This uses three functions of its SkyLight library that Apple doesn't
// document, so an update of macOS can end it; then it says so, and nothing is clicked. Which details an event needs, and the pauses
// between them, come from DeepSeek Harness, which has them from Cua Driver (both MIT License, see THIRD-PARTY.md).
import AppKit
import ApplicationServices

typealias PostToPid = @convention(c) (pid_t, CGEvent) -> Void
typealias SetPlace = @convention(c) (CGEvent, CGFloat, CGFloat) -> Void
typealias SetField = @convention(c) (CGEvent, UInt32, Int64) -> Void

func stopped() -> Bool {   // the emergency stop, as in lib/mac-mcp.js
  guard let file = ProcessInfo.processInfo.environment["OFFHAND_STOP_FILE"], !file.isEmpty else { return false }
  return FileManager.default.fileExists(atPath: file)
}

struct Hidden {   // the undocumented part
  let post: PostToPid, place: SetPlace, field: SetField
  init?() {
    let library = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY | RTLD_LOCAL)
    func find(_ name: String) -> UnsafeMutableRawPointer? { library.flatMap { dlsym($0, name) } ?? dlsym(UnsafeMutableRawPointer(bitPattern: -2), name) }
    guard let a = find("SLEventPostToPid"), let b = find("CGEventSetWindowLocation"), let c = find("SLEventSetIntegerValueField") else { return nil }
    post = unsafeBitCast(a, to: PostToPid.self); place = unsafeBitCast(b, to: SetPlace.self); field = unsafeBitCast(c, to: SetField.self)
  }
}

struct Target {
  let pid: pid_t, window: UInt32, bounds: CGRect
  /// Only if this window is still there and still belongs to this app.
  init?(_ pid: pid_t, _ window: UInt32) {
    guard let all = CGWindowListCopyWindowInfo([.optionIncludingWindow], window) as? [[String: Any]],
          let w = all.first(where: { ($0[kCGWindowNumber as String] as? NSNumber)?.uint32Value == window }),
          (w[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == pid,
          let b = w[kCGWindowBounds as String] as? NSDictionary, let rect = CGRect(dictionaryRepresentation: b) else { return nil }
    self.pid = pid; self.window = window; bounds = rect
  }
}

func address(_ e: CGEvent, _ t: Target, _ p: CGPoint, _ h: Hidden) {   // to this window, wherever it is
  h.place(e, p.x - t.bounds.minX, p.y - t.bounds.minY)
  h.field(e, 40, Int64(t.pid))
  for f: UInt32 in [51, 91, 92] { h.field(e, f, Int64(t.window)) }
}
func send(_ e: CGEvent, _ t: Target, _ h: Hidden) {
  e.timestamp = DispatchTime.now().uptimeNanoseconds
  e.setIntegerValueField(.eventTargetUnixProcessID, value: Int64(t.pid))
  h.post(t.pid, e)
}
func mouse(_ type: CGEventType, _ p: CGPoint, _ button: CGMouseButton, _ click: Int64, _ number: Int64, _ flags: CGEventFlags, _ t: Target, _ h: Hidden) -> CGEvent? {
  guard let e = CGEvent(mouseEventSource: CGEventSource(stateID: .privateState), mouseType: type, mouseCursorPosition: p, mouseButton: button) else { return nil }
  e.flags = flags; address(e, t, p, h)
  h.field(e, 1, click); h.field(e, 3, Int64(button.rawValue)); h.field(e, 7, 3)
  e.setIntegerValueField(.mouseEventNumber, value: number)
  return e
}

func act(_ a: [String]) -> [String: Any] {
  if a.first == "front" { return ["pid": Int(NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0)] }
  guard a.count >= 2, let pid = Int32(a[1]) else { return ["error": "usage"] }
  guard AXIsProcessTrusted() || pid == getpid() else { return ["error": "permission"] }
  if a[0] == "text" { return type(pid) }
  guard a.count >= 5, let window = UInt32(a[2]), let x = Double(a[3]), let y = Double(a[4]) else { return ["error": "usage"] }
  guard let h = Hidden() else { return ["error": "macos"] }          // an update of macOS has taken it away
  guard let t = Target(pid, window) else { return ["error": "gone"] }
  let p = CGPoint(x: x, y: y)
  guard t.bounds.contains(p) else { return ["error": "outside"] }
  guard let move = mouse(.mouseMoved, p, .left, 0, 2, [], t, h) else { return ["error": "event"] }
  if stopped() { return ["error": "stopped"] }
  switch a[0] {
  case "click":
    guard a.count == 8, let count = Int(a[6]), (1...3).contains(count), let flags = UInt64(a[7]) else { return ["error": "usage"] }
    let (button, down, up): (CGMouseButton, CGEventType, CGEventType) = a[5] == "right" ? (.right, .rightMouseDown, .rightMouseUp) : a[5] == "middle" ? (.center, .otherMouseDown, .otherMouseUp) : (.left, .leftMouseDown, .leftMouseUp)
    // All of them are made before the first one is sent, so that a button can't stay down because the second half failed.
    var pairs: [(CGEvent, CGEvent)] = []
    for i in 1...count {
      guard let d = mouse(down, p, button, Int64(i), 3, CGEventFlags(rawValue: flags), t, h), let u = mouse(up, p, button, Int64(i), 3, CGEventFlags(rawValue: flags), t, h) else { return ["error": "event"] }
      pairs.append((d, u))
    }
    send(move, t, h); usleep(15_000)
    for (i, pair) in pairs.enumerated() {
      if i > 0 { usleep(80_000); if stopped() { return ["error": "stopped", "sent": i] } }
      send(pair.0, t, h); usleep(button == .left ? 1_000 : 28_000); send(pair.1, t, h)
    }
    return ["sent": count]
  case "scroll":
    guard a.count == 7, var dx = Int32(a[5]), var dy = Int32(a[6]), abs(dx) <= 60, abs(dy) <= 60 else { return ["error": "usage"] }
    send(move, t, h); usleep(12_000)
    while dx != 0 || dy != 0 {
      if stopped() { return ["error": "stopped"] }
      let sx = max(-10, min(10, dx)), sy = max(-10, min(10, dy)); dx -= sx; dy -= sy
      guard let e = CGEvent(scrollWheelEvent2Source: CGEventSource(stateID: .privateState), units: .line, wheelCount: 2, wheel1: sy, wheel2: sx, wheel3: 0) else { return ["error": "event"] }
      e.location = p; e.flags = []; address(e, t, p, h); send(e, t, h); usleep(30_000)
    }
    return ["sent": 1]
  default: return ["error": "usage"]
  }
}

func hasArrived(_ text: String, _ before: String?, _ now: String?) -> Bool { now != nil && now != before && now!.contains(text) }
/// Is it certain that the first way of entering the text did nothing, so that it may be typed key by key instead? If macOS says that it has been taken,
/// only a field that can be read, looks as before and didn't contain these words already proves that. (Chrome says yes to everything.)
func nothingHappened(_ taken: Bool, _ text: String, _ before: String?, _ now: String?) -> Bool {
  if !taken { return now == before }
  guard let before, let now else { return false }
  return now == before && !before.contains(text)
}
/// Puts the text where the cursor of this app is, and looks whether it has arrived. Never into a password field.
func type(_ pid: pid_t) -> [String: Any] {
  let text = String(decoding: FileHandle.standardInput.readDataToEndOfFile(), as: UTF8.self)
  let app = AXUIElementCreateApplication(pid)
  func get(_ e: AXUIElement, _ name: String) -> CFTypeRef? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, name as CFString, &v) == .success ? v : nil }
  guard !text.isEmpty, let f = get(app, kAXFocusedUIElementAttribute), CFGetTypeID(f) == AXUIElementGetTypeID() else { return ["error": "no field"] }
  let field = f as! AXUIElement, role = get(field, kAXRoleAttribute) as? String ?? ""
  guard ["AXTextField", "AXTextArea", "AXSearchField", "AXComboBox"].contains(role) else { return ["error": "no field"] }
  guard get(field, kAXSubroleAttribute) as? String != "AXSecureTextField" else { return ["error": "password"] }
  func value() -> String? { get(field, kAXValueAttribute) as? String }     // nil: this app doesn't say. That isn't the same as an empty field
  let before = value(), start = String(text.prefix(60))
  func arrived() -> Bool { for _ in 0..<12 { let now = value(); if hasArrived(start, before, now) { return true }; usleep(30_000) }; return false }
  if stopped() { return ["error": "stopped"] }
  let taken = AXUIElementSetAttributeValue(field, kAXSelectedTextAttribute as CFString, text as CFString) == .success
  if taken, arrived() { return ["done": "text"] }
  guard nothingHappened(taken, start, before, value()) else { return ["done": "unsure"] }   // never type it a second time
  guard !text.contains(where: \.isNewline) else { return ["error": "no way"] }   // as keys, a line break would be Return
  var pieces: [[UniChar]] = [[]]
  for c in text { let u = Array(String(c).utf16); if pieces[pieces.count - 1].count + u.count > 16 { pieces.append([]) }; pieces[pieces.count - 1] += u }   // never through an emoji
  for (i, one) in pieces.enumerated() {
    if stopped() { return ["error": "stopped", "part": i] }
    var piece = one
    for down in [true, false] {
      guard let e = CGEvent(keyboardEventSource: CGEventSource(stateID: .privateState), virtualKey: 0, keyDown: down) else { return ["done": "unsure"] }
      e.flags = []; e.keyboardSetUnicodeString(stringLength: piece.count, unicodeString: &piece); e.postToPid(pid)
    }
    usleep(8_000)
  }
  return ["done": arrived() ? "text" : "unsure"]
}

#if !FIXTURE
@main struct Main { static func main() {
  DispatchQueue.global().asyncAfter(deadline: .now() + 6) { print("{\"done\":\"unsure\"}"); fflush(stdout); exit(1) }   // never hold everything up
  let answer = act(Array(CommandLine.arguments.dropFirst()))
  print((try? JSONSerialization.data(withJSONObject: answer, options: [.sortedKeys])).flatMap { String(data: $0, encoding: .utf8) } ?? "{\"error\":\"json\"}")
} }
#endif
