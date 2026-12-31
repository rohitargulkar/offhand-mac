// Offhand's ears: listen the whole time, turn speech into text on this Mac, and notice when a prompt is complete.
//   ears [--pause SECONDS] [--level BARS] [--file AUDIO]...   listen until "quit"; with files, "hear" those instead of the microphone
//   ears --check                               say whether the speech model is here and the microphone is allowed
//
// lib/ears compiles and starts this. Hands-free mode talks to it, one command or event per line:
//   commands  ignore PID (that program is Offhand's own voice), speaking on|off (it speaks now, so a stop word is for it), pause SECONDS, level BARS (what is quieter counts as background noise), working on|off (only while a task runs is a stop word special), mute on|off, quit.
//             The end of the input also means quit, so the microphone never stays on after Offhand is gone.
//   events    ready, mic, loud, words, early (the prompt, if nothing more comes), prompt, stop, dropped, sound, problem, closed; a tab comes before the text.
//
// The way of a sound: one channel at 16 kHz (Blocks) -> does it stand out from the room? (Background) -> only
// then Apple's speech recogniser hears it (Recogniser) -> a prompt, a stop word or nothing (Ears). In a quiet
// room the recogniser therefore rests, for hours if need be, and noise rarely gets the chance to look like a word.
//
// All decisions are made in sound time, not by the clock on the wall: a busy Mac may answer later, but it never
// cuts anybody off or mixes up two prompts.
//
// Nothing that was said is written anywhere but to the standard output.
// For tests: OFFHAND_EARS_SOUND names a file that stands for another app's sound while it exists, and
// OFFHAND_EARS_SPEED plays the files that many times faster.
import AVFoundation
import CoreAudio
import Speech

let ENV = ProcessInfo.processInfo.environment
let RATE = 16000.0
let SOUND = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: RATE, channels: 1, interleaved: false)!
let BLOCK = 800                 // samples in a block (0.05 s): the steps in which everything is decided
let LOOK_BACK = 0.6             // seconds before a sound that the recogniser gets too, so that the first word isn't cut
let WORD_GAP = 0.2              // a word that may be "stop" counts as complete after this long without a voice
let WHOLE_GAP = 0.35            // a short command that is whole, such as "scroll down", is over after this long without a voice
let PHRASE_GAP = 0.7            // the recogniser is asked for its final words after this long without a voice
let UNFINISHED = 1.5            // seconds that a sentence which sounds unfinished gets on top of the pause
let AFTER_SOUND = 0.5           // another app's sound may still echo for this long
let LONGEST = 300.0             // seconds of talk without a pause (a radio, perhaps) after which it's dropped

// MARK: - Words

// The recogniser writes the name as "off hand", "offand", "of hand" or "offend", and "Hey Offhand" often as "Pay off hand".
let NAME = "(?:off?[ -]?hands?|offand|off[ -]?end)"
let STOP = "(?:stop|cancel|never ?mind)"
let BEFORE_STOP = "(?:(?:okay|ok|no|nope|hey|oh|ah|wait|please|just|now|well|alright|all right|right|uh|um|hmm|so|and|but|yeah|yes|god|sorry|actually|i said|can you|could you|(?:pay )?\(NAME))[\\s,.!-]+)*"
let AFTER_STOP = "(?:[\\s,]+(?:\(STOP)|it|that|this|now|right now|right there|please|everything|working|the task|at once|immediately|\(NAME)))*"
/// "Stop" on its own, or cut off from what follows: that part isn't meant for the next prompt.
let stopAlone = pattern("^\(BEFORE_STOP)\(STOP)\(AFTER_STOP)\\s*(?:$|[,.;:!?-]+\\s*|(?=\\s(?:open|close|go|do|don't|search|find|show|play|make|write|type|click|use|try|let's|i|i'd|we|you)\\b))")
/// "Stop the music": it stops too, but the sentence needs its first word.
let stopFirst = pattern("^\(BEFORE_STOP)\(STOP)\\b")
let name = pattern("^(?:(?:hey|hi|hello|okay|ok|yo|so|and|oh|er|h?[ue]?m+|uh)[\\s,.!]+)*(?:pay )?\(NAME)\\b[\\s,.;:!?-]*")
// (A trailing "and" is often written "Ann".)
let unfinished = pattern("(?:,|\\b(?:and|or|but|so|because|if|when|while|then|to|the|a|an|of|with|from|for|at|into|my|your|our|their|his|is|are|ann|um|uh|uhm|er|erm|hmm|just|also|very|every|(?:can|could|would|will|should|shall|do|does|did) (?:we|you|i|he|she|they)|i (?:want|need|think|mean)|(?:tell|show|give|let|get) me|let.?s|(?:what|where|who|how|there|here).?s|i.?m|(?:tell|show) me about|think about)[\\s.…]*)$")
/// These are whole as they are, so nothing more has to be waited for. Not "open ...", "play" or "search": those often go on after a moment ("... and").
let whole = pattern("^(?:please )?(?:(?:scroll|page) (?:up|down)(?: (?:more|again|a (?:lot|bit|little|little bit|page)))?|(?:turn (?:it|the (?:volume|music|sound)) (?:up|down)|(?:make it )?(?:louder|quieter)|volume (?:up|down)|a (?:bit|little) (?:louder|quieter))(?: a (?:bit|little|little bit|lot))?|(?:un)?mute(?: it)?|pause(?: (?:it|(?:the |my )?(?:music|song|video)))?|(?:next|previous|last) (?:song|track|tab)|skip (?:this|the) (?:song|track)|what time is it|what.s the time|how much battery do i have(?: left)?|what.s my (?:battery|storage)|what did you (?:just )?say|say that again|zoom (?:in|out)|go back|(?:open )?(?:a )?new tab|again|once more|resume)(?: please)?[\\s.!?]*$")
let filler = pattern("^(?:(?:h?[ue]?m+|uh+|er+|ah+|eh|oh+|mhm|uh-huh|mm-hmm|huh)[\\s,.!?…-]*)*$")

func pattern(_ s: String) -> NSRegularExpression { try! NSRegularExpression(pattern: s, options: .caseInsensitive) }
/// How much of the text the pattern takes up, from its start; nil if it doesn't fit.
func fits(_ p: NSRegularExpression, _ s: String) -> Int? { p.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)).map { $0.range.upperBound } }
func rest(_ s: String, after n: Int) -> String { (s as NSString).substring(from: n).trimmingCharacters(in: .whitespaces) }
func isWord(_ s: String) -> Bool { s.contains { $0.isLetter || $0.isNumber } }
func capital(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }

// MARK: - Events, and the way out

final class Events {
  private let lock = NSLock()
  private var over = false

  /// Each line goes out at once and in one piece, whichever thread it comes from. Nothing follows the last one.
  func send(_ name: String, _ text: String? = nil, last: Bool = false) {
    lock.lock(); defer { lock.unlock() }
    guard !over else { return }
    over = last
    let line = name + (text.map { "\t" + $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") } ?? "") + "\n"
    if !line.utf8CString.withUnsafeBytes({ write(1, $0.baseAddress, $0.count - 1) == $0.count - 1 }), !last {
      over = true; DispatchQueue.global().async { leave(0) }      // nobody reads this any more
    }
  }
}

let events = Events()
var microphone: Microphone?
let leaving = NSLock()

/// Every end comes through here, from any thread: the microphone goes off first, then "closed" is the last line.
func leave(_ code: Int32) -> Never {
  if !leaving.try() { while true { sleep(1) } }
  // Should the sound system hang: the end of the process takes the microphone away as well.
  DispatchQueue.global(qos: .userInteractive).asyncAfter(deadline: .now() + 0.4) {
    _ = fcntl(1, F_SETFL, O_NONBLOCK); write(1, "closed\n", 7); _exit(code)
  }
  microphone?.close()
  events.send("closed", last: true)
  _exit(code)
}

func fail(_ sentence: String) -> Never { events.send("problem", sentence); leave(1) }

// MARK: - Sound

/// Any sound format in, blocks of one channel at 16 kHz out.
final class Blocks {
  private var converter: AVAudioConverter?, format: AVAudioFormat?
  private var waiting: [Int16] = []

  func add(_ sound: AVAudioPCMBuffer) -> [[Int16]] {
    if format != sound.format {                       // the first sound, or another microphone
      format = sound.format
      converter = AVAudioConverter(from: sound.format, to: SOUND)
      converter?.channelMap = [0]                     // with voice processing a Mac may deliver many; the first is the voice
    }
    let room = AVAudioFrameCount(Double(sound.frameLength) * RATE / sound.format.sampleRate) + 64
    guard let converter, let out = AVAudioPCMBuffer(pcmFormat: SOUND, frameCapacity: room) else { return [] }
    var given = false
    converter.convert(to: out, error: nil) { _, status in
      status.pointee = given ? .noDataNow : .haveData
      defer { given = true }
      return given ? nil : sound
    }
    waiting += UnsafeBufferPointer(start: out.int16ChannelData![0], count: Int(out.frameLength))
    var blocks: [[Int16]] = []
    while waiting.count >= BLOCK { blocks.append(Array(waiting.prefix(BLOCK))); waiting.removeFirst(BLOCK) }
    return blocks
  }
}

/// Tells sound that stands out from the steady background. It only has to be sensitive: whether it was a voice is
/// for the recogniser to say.
struct Background {
  private var levels: [Double] = [], oldest = 0
  private var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0

  /// How loud the latest block was, in bars from 0 to 15, like the input level in System Settings > Sound. Each is 4 dB, and
  /// 15 is the loudest that a microphone can tell. (Apple doesn't say how its own bars are measured, so they may differ a little.)
  private(set) var bars = 0.0

  mutating func standsOut(_ block: [Int16]) -> Bool {
    // Without what lies below 150 Hz: hum and rumble can be loud, but they aren't a voice.
    var sum = 0.0
    for sample in block {
      let x = Double(sample) / 32768, y = 0.95920 * (x - 2 * x1 + x2) + 1.91674 * y1 - 0.92006 * y2
      (x2, x1, y2, y1) = (x1, x, y1, y)
      sum += y * y
    }
    let level = max(-80, 10 * log10(sum / Double(block.count) + 1e-12))
    bars = min(15, max(0, (level + 60) / 4))
    // The background is as loud as the quietest moments of the last 10 seconds: between words there are some too.
    if levels.count < 200 { levels.append(level) } else { levels[oldest] = level; oldest = (oldest + 1) % 200 }
    let background = levels.count < 10 ? -65 : levels.sorted()[levels.count / 33]
    return level > max(background + 8, -62)
  }
}

var ownVoice: pid_t = -1      // lib/voice, which says Offhand's answers: lib/listen.js knows what it is saying
/// Is another app playing sound? Asking needs no permission.
func otherAppPlays() -> Bool {
  if let pretend = ENV["OFFHAND_EARS_SOUND"] { return access(pretend, F_OK) == 0 }
  func read<T>(_ object: AudioObjectID, _ what: AudioObjectPropertySelector, _ value: inout T) -> Bool {
    var address = AudioObjectPropertyAddress(mSelector: what, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    var size = UInt32(MemoryLayout<T>.size)
    return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr
  }
  var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
  var size: UInt32 = 0
  guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size) == noErr else { return false }
  var apps = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
  guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &apps) == noErr else { return false }
  return apps.prefix(Int(size) / MemoryLayout<AudioObjectID>.size).contains { app in
    var plays: UInt32 = 0, pid: pid_t = 0
    return read(app, kAudioProcessPropertyIsRunningOutput, &plays) && plays != 0 && read(app, kAudioProcessPropertyPID, &pid) && pid != getpid() && pid != ownVoice
  }
}

/// A microphone or loudspeaker, as macOS describes it.
struct Device {
  var id: AudioObjectID = 0, name = "", wireless = false, own = false, apple = false, hears = false, plays = false
  var airPods: Bool { wireless && (apple || name.localizedCaseInsensitiveContains("AirPods")) }

  init(_ id: AudioObjectID) {
    self.id = id
    var transport: UInt32 = 0
    _ = Device.get(id, kAudioDevicePropertyTransportType, &transport)
    wireless = [kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE].contains(transport)
    own = transport == kAudioDeviceTransportTypeBuiltIn
    name = Device.words(id, kAudioObjectPropertyName)
    apple = Device.words(id, kAudioDevicePropertyModelUID).lowercased().hasSuffix(" 4c")        // the maker's number: Apple
    hears = Device.streams(id, kAudioObjectPropertyScopeInput); plays = Device.streams(id, kAudioObjectPropertyScopeOutput)
  }
  /// For tests: "7 Kim's AirPods|wireless hears".
  init(_ line: Substring) {
    let half = line.split(separator: "|"), space = half[0].firstIndex(of: " ")!
    id = AudioObjectID(half[0][..<space])!; name = String(half[0][half[0].index(after: space)...])
    let has = half[1].split(separator: " ")
    wireless = has.contains("wireless"); own = has.contains("own"); apple = has.contains("apple"); hears = has.contains("hears"); plays = has.contains("plays")
  }

  static func get<T>(_ id: AudioObjectID, _ what: AudioObjectPropertySelector, _ value: inout T) -> Bool {
    var address = AudioObjectPropertyAddress(mSelector: what, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    var size = UInt32(MemoryLayout<T>.size)
    return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr
  }
  static func words(_ id: AudioObjectID, _ what: AudioObjectPropertySelector) -> String {
    var text: Unmanaged<CFString>?
    return get(id, what, &text) ? (text?.takeRetainedValue() as String?) ?? "" : ""
  }
  static func streams(_ id: AudioObjectID, _ scope: AudioObjectPropertyScope) -> Bool {
    var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams, mScope: scope, mElement: kAudioObjectPropertyElementMain), size: UInt32 = 0
    return AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr && size > 0
  }
  static func usual(_ what: AudioObjectPropertySelector) -> AudioObjectID { var id: AudioObjectID = 0; _ = get(AudioObjectID(kAudioObjectSystemObject), what, &id); return id }
  static func all() -> [Device] {
    var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain), size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size) == noErr else { return [] }
    var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
    guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &ids) == noErr else { return [] }
    return ids.prefix(Int(size) / MemoryLayout<AudioObjectID>.size).map { Device($0) }
  }
}

/// Which microphone to use. As soon as the one in headphones is on, they switch from music to a call: that takes seconds, and
/// music then sounds like a telephone. So with headphones, it's the Mac's own. AirPods are the exception: with them you can walk
/// around, and they pick up mostly the one who wears them.
struct Choice {
  var microphone: Device?                            // read directly; nil: what macOS uses anyway, with echo cancellation
  var headset = false, name = ""

  init(_ all: [Device] = Device.all(), input: AudioObjectID = Device.usual(kAudioHardwarePropertyDefaultInputDevice), output: AudioObjectID = Device.usual(kAudioHardwarePropertyDefaultOutputDevice)) {
    let usual = all.first { $0.id == input }, out = all.first { $0.id == output }
    name = usual?.name ?? "the usual microphone"
    // Worn AirPods are the loudspeaker, too. Their microphone is a device of its own, with the same name.
    if let pods = usual?.airPods == true ? usual : out?.airPods == true ? all.first(where: { $0.hears && $0.airPods && $0.name == out!.name }) : nil {
      headset = true; name = pods.name; microphone = pods
    } else if usual?.wireless == true || usual?.own == true && out?.wireless == true {      // then leave the headphones alone completely
      if let own = all.first(where: { $0.own && $0.hears }) {
        microphone = own; name = own.name
      } else { headset = true; microphone = usual }  // a Mac without one, or with its lid closed
    }
  }
}

/// Reads one microphone directly. AVAudioEngine can't do that: it always opens the usual microphone and loudspeaker first, and
/// headphones then switch to a call, whatever is chosen after that. This touches nothing but the one device.
final class DirectInput {
  private let device: AudioObjectID, format: AVAudioFormat
  private let incoming = DispatchQueue(label: "sound from the microphone", qos: .userInteractive), work = DispatchQueue(label: "its blocks", qos: .userInteractive)
  private var proc: AudioDeviceIOProcID?

  /// Nil if the device doesn't tell its format or can't be started.
  init?(_ device: AudioObjectID, _ hear: @escaping (AVAudioPCMBuffer) -> Void) {
    var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreamFormat, mScope: kAudioObjectPropertyScopeInput, mElement: kAudioObjectPropertyElementMain)
    var about = AudioStreamBasicDescription(), size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
    guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &about) == noErr, about.mSampleRate > 0, about.mChannelsPerFrame > 0,
          let format = AVAudioFormat(streamDescription: &about) else { return nil }
    self.device = device; self.format = format
    let work = work
    let made = AudioDeviceCreateIOProcIDWithBlock(&proc, device, incoming) { _, data, _, _, _ in
      // What is there is only valid for a moment, so it is copied, and looked at on another queue.
      guard let there = AVAudioPCMBuffer(pcmFormat: format, bufferListNoCopy: data), there.frameLength > 0,
            let copy = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: there.frameLength) else { return }
      copy.frameLength = there.frameLength
      let from = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: data)), to = UnsafeMutableAudioBufferListPointer(copy.mutableAudioBufferList)
      for (a, b) in zip(from, to) { if let a = a.mData, let target = b.mData { memcpy(target, a, Int(min(from[0].mDataByteSize, b.mDataByteSize))) } }
      work.async { hear(copy) }
    }
    guard made == noErr, let proc else { return nil }
    guard AudioDeviceStart(device, proc) == noErr else { AudioDeviceDestroyIOProcID(device, proc); return nil }
  }
  /// Does the device still deliver what it said at the start? Headphones may change that when they switch to a call.
  var fits: Bool {
    var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreamFormat, mScope: kAudioObjectPropertyScopeInput, mElement: kAudioObjectPropertyElementMain)
    var about = AudioStreamBasicDescription(), size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
    return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &about) != noErr || about.mSampleRate == format.sampleRate && about.mChannelsPerFrame == format.channelCount
  }
  func stop() {
    guard let proc else { return }
    AudioDeviceStop(device, proc); AudioDeviceDestroyIOProcID(device, proc)
    self.proc = nil
  }
}

/// The microphone, with macOS's echo cancellation if possible. All of it happens on one queue, because these calls
/// can take a while, and a restart must never overlap with closing.
final class Microphone {
  private let queue = DispatchQueue(label: "microphone")
  private let hear: (AVAudioPCMBuffer) -> Void
  private var engine: AVAudioEngine?, direct: DirectInput?, watch: DispatchSourceTimer?, change: NSObjectProtocol?
  private var closed = false, attempt = 0         // since the last sound data: 0 is the best way, and each one after it is simpler
  private var choice = Choice(), echoCancelling = true
  private var began = DispatchTime.now(), lastSound: DispatchTime?
  private var changes = 0
  private let lock = NSLock()
  private var gotSound = false

  init(_ hear: @escaping (AVAudioPCMBuffer) -> Void) { self.hear = hear }

  func open() {
    queue.sync { start() }
    // A new default microphone or loudspeaker (AirPods, a display): start again with it.
    for what in [kAudioHardwarePropertyDefaultInputDevice, kAudioHardwarePropertyDefaultOutputDevice] {
      var address = AudioObjectPropertyAddress(mSelector: what, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
      AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, queue) { [weak self] _, _ in self?.deviceChanged() }
    }
    let timer = DispatchSource.makeTimerSource(queue: queue)
    timer.schedule(deadline: .now() + 0.25, repeating: 0.25)
    timer.setEventHandler { [weak self] in self?.check() }
    timer.resume(); watch = timer
  }

  func close() { queue.sync { closed = true; watch?.cancel(); stop() } }

  private func start() {
    guard !closed else { return }
    choice = Choice(); began = .now(); lastSound = nil
    // In your ears, a loudspeaker makes no echo, so with headphones there is none to cancel. If this doesn't work, it is tried
    // again, and never the other way: that would switch the headphones.
    if let chosen = choice.microphone {
      echoCancelling = false
      direct = DirectInput(chosen.id) { [weak self] sound in
        guard let self else { return }
        self.lock.lock(); self.gotSound = true; self.lock.unlock()
        self.hear(sound)
      }
      return                                         // check() tries again if there is no sound
    }
    echoCancelling = attempt == 0
    let engine = AVAudioEngine()
    self.engine = engine
    do {
      let input = engine.inputNode
      if echoCancelling {
        try input.setVoiceProcessingEnabled(true)
        input.voiceProcessingOtherAudioDuckingConfiguration = .init(enableAdvancedDucking: false, duckingLevel: .min)
      }
      let format = input.outputFormat(forBus: 0)
      guard format.sampleRate > 0, format.channelCount > 0 else { throw NSError(domain: "no input", code: 0) }
      input.installTap(onBus: 0, bufferSize: AVAudioFrameCount(format.sampleRate / 20), format: nil) { [weak self] sound, _ in
        guard let self else { return }
        self.lock.lock(); self.gotSound = true; self.lock.unlock()
        self.hear(sound)
      }
      // macOS stops the engine when the device changes its format; then it needs a fresh start.
      change = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { [weak self] _ in
        guard let self else { return }
        self.queue.async { if self.engine === engine, !engine.isRunning { self.restart() } }
      }
      engine.prepare()
      try engine.start()
    } catch { stop() }        // check() tries again
  }

  /// For the log: which one it is, and how it started.
  var described: String { queue.sync { choice.name + (choice.microphone != nil ? ", read directly" : echoCancelling ? ", with echo cancellation" : ", without echo cancellation") + (attempt > 0 ? ", attempt \(attempt + 1)" : "") } }

  private func stop() {
    direct?.stop(); direct = nil
    if let change { NotificationCenter.default.removeObserver(change) }
    change = nil
    engine?.inputNode.removeTap(onBus: 0)
    engine?.stop()
    engine = nil
  }

  private func restart() { if !closed { stop(); start() } }

  /// AirPods change the microphone and the loudspeaker at nearly the same time: that's one restart, once both have settled.
  private func deviceChanged() {
    changes += 1
    let latest = changes
    queue.asyncAfter(deadline: .now() + 0.4) { [weak self] in
      guard let self, latest == self.changes else { return }
      self.attempt = 0
      self.restart()
    }
  }

  /// Four times a second: does sound arrive? If not, start again in a simpler way. A Mac's own microphone needs less than a second,
  /// headphones may need a few.
  private func check() {
    lock.lock(); let sound = gotSound; gotSound = false; lock.unlock()
    if let direct, !direct.fits { return restart() }  // the headphones have switched to a call
    if sound { lastSound = .now(); attempt = 0; return }
    let quiet = Double(DispatchTime.now().uptimeNanoseconds - (lastSound ?? began).uptimeNanoseconds) / 1e9
    guard (engine == nil && direct == nil && quiet >= 0.5) || quiet >= (lastSound != nil ? 3 : choice.headset ? 5 : 1.75) else { return }
    if attempt >= 4 { DispatchQueue.global().async { fail("No sound comes from the microphone. Check System Settings → Sound → Input, then switch hands-free mode on again.") }; return }
    attempt += 1
    restart()
  }
}

// MARK: - Speech

/// Do this, but don't wait for ever. False if it failed or took too long.
func within(_ seconds: Double, _ work: @escaping @Sendable () async throws -> Void) async -> Bool {
  let lock = NSLock()
  nonisolated(unsafe) var answer: CheckedContinuation<Bool, Never>?
  @Sendable func reply(_ ok: Bool) { lock.lock(); answer?.resume(returning: ok); answer = nil; lock.unlock() }
  return await withCheckedContinuation {
    answer = $0
    Task { do { try await work(); reply(true) } catch { reply(false) } }
    Task { try? await Task.sleep(for: .seconds(seconds)); reply(false) }
  }
}

/// Apple's speech recogniser, on this Mac, for one stretch of sound. It could go on after giving its final words, but
/// then it loses the first word of what follows (macOS 27.3). So every stretch gets a new one, made ready beforehand.
final class Recogniser {
  private let analyzer: SpeechAnalyzer, words: SpeechTranscriber, sound: AsyncStream<AnalyzerInput>.Continuation
  private var results: Task<Void, Error>?

  init() async throws {
    words = SpeechTranscriber(locale: Locale(identifier: "en_US"), transcriptionOptions: [], reportingOptions: [.volatileResults, .fastResults],
      attributeOptions: [.audioTimeRange, .transcriptionConfidence])
    analyzer = SpeechAnalyzer(modules: [words], options: .init(priority: .userInitiated, modelRetention: .processLifetime))
    try await analyzer.prepareToAnalyze(in: SOUND)
    let (stream, sound) = AsyncStream<AnalyzerInput>.makeStream()
    self.sound = sound
    try await analyzer.start(inputSequence: stream)
  }

  func report(to take: @escaping @Sendable (SpeechTranscriber.Result) async -> Void) {
    results = Task { [words] in for try await result in words.results { await take(result) } }
  }

  func hear(_ samples: [Int16]) {
    guard !samples.isEmpty, let buffer = AVAudioPCMBuffer(pcmFormat: SOUND, frameCapacity: AVAudioFrameCount(samples.count)) else { return }
    buffer.frameLength = AVAudioFrameCount(samples.count)
    samples.withUnsafeBufferPointer { buffer.int16ChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
    sound.yield(AnalyzerInput(buffer: buffer))
  }

  /// Get its final words; this takes about 0.1 s, and all of them have arrived when it returns. False if it failed.
  func finish() async -> Bool {
    sound.finish()
    let done = await within(5) { [analyzer, results] in try await analyzer.finalizeAndFinishThroughEndOfInput(); try await results?.value }
    if !done { results?.cancel(); Task { [analyzer] in await analyzer.cancelAndFinishNow() } }
    return done
  }
}

// MARK: - Ears

actor Ears {
  private struct Phrase { var text: String, start: Double, end: Double, said: Double, sure: Double, cut: Bool }

  private var pause: Double, level: Double, working = false, muted = false, speaking = false
  private var background = Background()
  private var now = 0.0                           // seconds of sound so far: the clock for everything here
  private var voiceFrom = -9.0, voiceTo = -9.0    // the latest stretch of sound that stands out
  private var early: [Int16] = []                 // the latest sound that no recogniser has heard
  private var recogniser: Recogniser?, heardFrom = 0.0, heard: [Int16] = []      // the one that listens now, and what it has heard
  private var spare: Task<Recogniser, Error>?     // the next one
  private var settling = false, peeked = false
  private var phrases: [Phrase] = []              // the final words of this prompt,
  private var guess = "", newsAt = 0.0            // and those that may still change; when the last new words came
  private var guessed: [Substring] = []           // the words of the latest guess that aren't final yet
  private var stops = 0, shown = "", told = ""
  private var playing = false, played: [(from: Double, to: Double)] = []      // when other apps made sound

  private var louds: [(at: Double, bars: Double)] = []        // the sound that stood out lately, and how loud it was

  init(pause: Double, level: Double) { self.pause = pause; self.level = level }

  func start() async { prepare(); _ = await take(); prepare() }        // the first one also loads the model

  func command(_ line: String) async {
    let words = line.split(separator: " ").map(String.init)
    switch (words.first, words.last) {
    case ("pause", let seconds?): if let s = Double(seconds), s.isFinite { pause = min(max(s, 0.5), 10) }
    case ("level", let bars?): if let b = Double(bars), b.isFinite { level = min(max(b, 0), 15) }
    case ("ignore", let program?): ownVoice = pid_t(program) ?? -1
    case ("speaking", "on"): speaking = true
    case ("speaking", "off"): speaking = false
    case ("working", "on"): working = true
    case ("working", "off"): working = false
    case ("mute", "on"): muted = true; await settle(); forget(); early = []
    case ("mute", "off"): muted = false
    default: break
    }
  }

  func sound(_ on: Bool) {
    playing = on
    events.send("sound", on ? "on" : "off")
    // It's noticed up to a quarter of a second late.
    if on { played.append((now - 0.3, .infinity)) } else if !played.isEmpty { played[played.count - 1].to = now + AFTER_SOUND }
    if played.count > 50 { played.removeFirst() }
  }

  // MARK: recognisers

  private func prepare() { spare = Task { try await Recogniser() } }

  private func take() async -> Recogniser {
    defer { spare = nil }
    if let ready = try? await spare?.value { return ready }
    do { return try await Recogniser() } catch { fail("macOS's speech recognition doesn't work. Restart the Mac if this happens again.") }
  }

  /// From here on a recogniser hears everything, beginning with the sound that came just before.
  private func listen() async {
    let new = await take()
    new.report { await self.got($0) }
    recogniser = new; guessed = []; heardFrom = now - Double(early.count) / RATE; heard = []; peeked = false; newsAt = now
    give(early); early = []
    prepare()
  }

  private func give(_ samples: [Int16]) { recogniser?.hear(samples); heard += samples }

  /// Let the recogniser finish with what it has heard. Meanwhile new sound queues up outside, so no word is lost or cut.
  private func settle() async {
    guard let old = recogniser else { return }
    settling = true
    if await !old.finish() {                      // it may fail after a long sleep, for example: once more, with a new one
      phrases.removeAll { $0.start >= heardFrom }; guess = ""; guessed = []
      let new = await take()
      new.report { await self.got($0) }
      new.hear(heard)
      if await !new.finish() { fail("macOS's speech recognition stopped working. Switch hands-free mode on again.") }
      prepare()
    }
    // A voice after the last word, and no words for it? Have it heard again before it could get lost.
    if !muted, let last = phrases.last, voiceTo - max(last.said, heardFrom) > 0.4, let more = await secondLook(from: max(last.said, heardFrom)), let end = more.end {
      phrases.append(Phrase(text: more.text, start: max(last.said, heardFrom), end: near(end), said: end, sure: 1, cut: true))
    }
    settling = false; recogniser = nil; heard = []; guess = ""
    if !muted { look(all: true) }
  }

  /// What another recogniser makes of the sound since then: its words, and when the last one ended. This leaves the first
  /// recogniser undisturbed: it must never be made to finish while a word may be under way, or that word is lost.
  private func secondLook(from: Double) async -> (text: String, end: Double?)? {
    let words = Words(), second = await take(), start = max(from, heardFrom)
    prepare()
    second.report { await words.take($0) }
    second.hear(Array(heard.dropFirst(Int((start - heardFrom) * RATE))))
    guard await second.finish() else { return nil }
    return (await words.text.trimmingCharacters(in: .whitespacesAndNewlines), await words.end.map { start + $0 })
  }

  /// While a task runs, a short remark may be "stop", so it's looked at as soon as the voice rests.
  private func peek() async {
    guard let look = await secondLook(from: heardFrom) else { return }
    let before = (phrases, guess)
    phrases.removeAll { $0.start >= heardFrom }; guess = look.text      // it has heard these again
    lookForStop(current())
    (phrases, guess) = before
  }

  /// Something stays loud, but no new words come. If there really are none, end the prompt, and start afresh for the next one.
  private func endInNoise() async {
    let look = await secondLook(from: now - 20)
    let last = look?.end ?? phrases.last?.end ?? heardFrom, silent = now - last
    guard look != nil, silent >= wait(look!.text) else { newsAt += 0.5; return }      // look again in half a second
    let latest = Array(heard.suffix(Int(min(1, silent) * RATE)))        // the next word may have begun in here
    await settle()
    if !phrases.isEmpty { finish() }
    early = latest
    await listen()
  }

  // MARK: one block of sound at a time

  func hear(_ block: [Int16]) async {
    let length = Double(block.count) / RATE
    now += length
    let loud = background.standsOut(block)
    if muted { return }
    if loud { louds.append((now, background.bars)); if louds.count > 12000 { louds.removeFirst(6000) } }
    if loud { if now - voiceTo > 0.4 { voiceFrom = now - length }; voiceTo = now; peeked = false }
    if recogniser != nil { give(block) } else {
      early += block
      let most = Int(LOOK_BACK * RATE)
      if early.count > most { early.removeFirst(early.count - most) }
      if loud { await listen() }
    }
    await decide()
  }

  private func decide() async {
    let quiet = now - voiceTo
    if let first = phrases.first, now - first.start > LONGEST {
      await settle(); forget()
      return events.send("dropped", "someone talked for five minutes without a pause")
    }
    if recogniser != nil {
      var short = quiet >= WHOLE_GAP && !working && !speaking && phrases.isEmpty && !guess.isEmpty && isWhole()
      if !short, quiet >= WHOLE_GAP, quiet < PHRASE_GAP, !working, !speaking, !peeked, phrases.isEmpty, voiceTo - voiceFrom < 2 {   // its guess comes late: look once for ourselves
        peeked = true
        if let look = await secondLook(from: heardFrom), fits(whole, rest(look.text, after: fits(name, look.text) ?? 0)) != nil { short = true }
      }
      if quiet >= PHRASE_GAP || short { await settle(); if let text = draft() { tellHow(current().text); events.send("early", text) } } else if (working || speaking) && quiet >= WORD_GAP && !peeked && voiceTo - voiceFrom < 3 {
        peeked = true; await peek()
      } else if now - newsAt >= (guess.isEmpty && phrases.isEmpty ? 15 : max(1.2, wait() - 1)) && now - voiceFrom >= 1.2 { return await endInNoise() }
    }
    // While a recogniser still listens, the next word may be under way.
    guard recogniser == nil, let last = phrases.last else { return }
    if now - last.end >= wait() { finish() }
  }

  private func isWhole() -> Bool { let all = current().text; return fits(whole, rest(all, after: fits(name, all) ?? 0)) != nil }

  /// The pause after the last word that ends the prompt.
  private func wait(_ text: String = "") -> Double {
    if text.isEmpty && !working && isWhole() { return min(pause, WHOLE_GAP) }
    return fits(unfinished, text.isEmpty ? phrases.last?.text ?? "" : text) == nil ? pause : pause + UNFINISHED
  }

  // MARK: words

  /// When did the last word end? In a quiet room, when the voice did.
  private func near(_ end: Double) -> Double { end > voiceTo || voiceTo - end < 0.4 ? voiceTo : end }

  private func got(_ result: SpeechTranscriber.Result) {
    if muted { return }
    let text = String(result.text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
    if result.isFinal {
      let words = timed(result.text), last = words.last, whole = complete(text)
      if isWord(whole) {
        // Without a time for the words, the voice tells when they were.
        let start = words.first.map { heardFrom + $0.audioTimeRange!.start.seconds } ?? max(voiceFrom, heardFrom)
        let end = last.map { near(heardFrom + ending(result.text, $0)) } ?? voiceTo
        let sure = words.isEmpty ? 1 : words.map { $0.transcriptionConfidence ?? 1 }.reduce(0, +) / Double(words.count)
        phrases.append(Phrase(text: whole, start: start, end: end, said: heardFrom + (last?.audioTimeRange!.end.seconds ?? result.range.end.seconds), sure: sure, cut: settling))
        newsAt = now
      }
      guess = ""
    } else if isWord(text) && text != guess { guess = text; guessed = text.split(separator: " "); newsAt = now }
    look(all: false)
  }

  /// Sometimes the recogniser's final words lack the first ones, although its guess had them (macOS 27.3). So if they're
  /// only the end of the guess, the guess is right.
  private func complete(_ text: String) -> String {
    func plain(_ words: ArraySlice<Substring>) -> [String] { words.map { $0.lowercased().filter { $0.isLetter || $0.isNumber } }.filter { !$0.isEmpty } }
    let final = plain(text.split(separator: " ")[...]), all = plain(guessed[...])
    if !final.isEmpty && all.starts(with: final) { guessed = Array(guessed.dropFirst(final.count)); return text }
    defer { guessed = [] }
    return all.count > final.count && Array(all.suffix(final.count)) == final ? guessed.joined(separator: " ") : text
  }

  /// The prompt so far, and how many times it was cut short by a stop word, which also cancels what was said before.
  private func current() -> (text: String, stop: String, stops: Int) {
    var sentences: [String] = [], before: Phrase?
    for phrase in phrases + (guess.isEmpty ? [] : [Phrase(text: guess, start: max(voiceFrom, heardFrom), end: now, said: now, sure: 1, cut: false)]) {
      var parts = phrase.text.replacingOccurrences(of: "([.!?])\\s+", with: "$1\n", options: .regularExpression).components(separatedBy: "\n")
      // Where the recogniser had to finish early, its full stop means nothing: only a real gap starts a new sentence.
      if let b = before, b.cut || fits(sentenceEnd, b.text) == nil, let last = sentences.popLast() {
        let end = fits(unfinished, last) == nil ? last : last.trimmingCharacters(in: CharacterSet(charactersIn: ". …"))
        if phrase.start - b.end < 0.5 { parts[0] = end + " " + parts[0] } else { sentences.append(end) }
      }
      sentences += parts; before = phrase
    }
    guard working || speaking || stops > 0 else { return (sentences.joined(separator: " "), "", 0) }
    var kept: [String] = [], stop = "", count = 0
    for sentence in sentences {
      if let n = fits(stopAlone, sentence) {
        kept = [capital(rest(sentence, after: n))].filter(isWord)
        stop = String(sentence.prefix(n)); count += 1
      } else if let n = fits(stopFirst, sentence) { kept = [sentence]; stop = String(sentence.prefix(n)); count += 1 }
      else { kept.append(sentence) }
    }
    return (kept.joined(separator: " "), stop, count)
  }

  /// Report a stop word, once.
  private func lookForStop(_ found: (text: String, stop: String, stops: Int)) {
    guard found.stops > stops else { return }
    stops = found.stops; shown = ""
    if working || speaking { events.send("stop", found.stop.trimmingCharacters(in: CharacterSet(charactersIn: " ,;:-"))) }
  }

  /// Report what's new in the words so far.
  private func look(all: Bool) {
    let found = current(), text = found.text
    lookForStop(found)
    // A second look may have found a stop word that these words don't have yet, and final words can briefly be fewer than
    // the guess before them: both are no change worth showing.
    if !all && found.stops < stops { return }
    if text == shown || (!all && shown.hasPrefix(text)) || !isWord(text) || !allowed(text) || !loudEnough() { return }
    shown = text
    tellHow(text)
    events.send("words", text)
  }

  /// While another app plays sound, the words may be its own. Only the name tells that the user is talking to Offhand.
  private func allowed(_ text: String) -> Bool {
    let from = phrases.first?.start ?? max(voiceFrom, heardFrom), to = phrases.last?.end ?? now
    let during = played.map { max(0, min($0.to, to) - max($0.from, from)) }.reduce(0, +)
    // A short sound in the middle, such as a notification, doesn't matter.
    let doubtful = played.contains { $0.from <= from && from <= $0.to } || during > 3
    return !doubtful || fits(name, text) != nil
  }

  /// Was this said to Offhand, or somewhere in the background? What counts is the whole prompt: if a part of it is loud enough,
  /// its quieter words count, too. A knock is loud, but too short.
  private func loudEnough() -> Bool { level <= 0 || loudest() >= level }
  /// The bars that it has reached twice for at least 0.15 seconds without a break. Knocks and clicks are shorter than that.
  private func loudest() -> Double {
    let from = (phrases.first?.start ?? max(voiceFrom, heardFrom)) - 0.3, to = (phrases.last?.end ?? now) + 0.3
    let all = louds.filter { from <= $0.at && $0.at <= to }
    let held = all.indices.dropFirst(2).filter { all[$0].at - all[$0 - 2].at < 0.12 }.map { min(all[$0].bars, all[$0 - 1].bars, all[$0 - 2].bars) }.sorted(by: >)
    return held.count > 1 ? held[1] : 0
  }

  /// For lib/listen.js, which decides whether this is meant for Offhand: how loud it is, and whether it begins with the name.
  private func how(_ text: String) -> String { "\(Int(loudest()))" + (fits(name, text) != nil ? " named" : "") }
  private func tellHow(_ text: String) { let now = how(text); if now != told { told = now; events.send("how", now) } }

  /// What finish() would send if nothing more came. Offhand's AI may think about that already, but does nothing yet.
  private func draft() -> String? {
    guard !working, !muted, stops == 0, !phrases.isEmpty, wait() == pause, loudEnough() else { return nil }
    let text = current().text, sure = phrases.map(\.sure).reduce(0, +) / Double(phrases.count)
    guard isWord(text), sure >= 0.25, allowed(text) else { return nil }
    let prompt = capital(rest(text, after: fits(name, text) ?? 0))
    return isWord(prompt) && fits(filler, prompt) == nil ? prompt : nil
  }

  private func finish() {
    let loud = loudEnough(), bars = Int(loudest())
    let (text, _, stopped) = current()
    let sure = phrases.map(\.sure).reduce(0, +) / Double(phrases.count), ok = allowed(text), manner = how(text)
    forget()
    if !isWord(text) { return }                   // it was only "stop", which has been reported, however quiet
    if !loud { return events.send("dropped", "too quiet: \(bars) of 15 bars, and \(Int(level.rounded())) are needed") }
    if !ok { return events.send("dropped", "another app was playing sound, and it didn't begin with “Offhand”") }
    let prompt = capital(rest(text, after: fits(name, text) ?? 0))
    if !isWord(prompt) { return events.send("dropped", "only the name") }
    if fits(filler, prompt) != nil { return events.send("dropped", "only a filler word") }
    if sure < 0.25 && stopped == 0 { return events.send("dropped", "too unclear") }
    events.send("loud", "\(bars) of 15 bars")
    events.send("how", manner)
    events.send("prompt", prompt)
  }

  private func forget() {
    phrases = []; guess = ""; shown = ""; told = ""; stops = 0; louds = louds.filter { $0.at > now - 0.7 }
    if !playing { played = played.filter { $0.to > now } }
  }
}

/// Collects the final words of a second look.
actor Words {
  var text = "", end: Double?
  func take(_ result: SpeechTranscriber.Result) {
    guard result.isFinal else { return }
    text += String(result.text.characters)
    if let last = timed(result.text).last { end = ending(result.text, last) }
  }
}

func timed(_ text: AttributedString) -> [AttributedString.Runs.Run] {
  text.runs.filter { $0.audioTimeRange != nil && isWord(String(text[$0.range].characters)) }
}

/// The recogniser may let the last word reach to the end of what it heard. When it began is certain; its length tells
/// roughly the rest.
func ending(_ text: AttributedString, _ last: AttributedString.Runs.Run) -> Double {
  let time = last.audioTimeRange!
  return min(time.end.seconds, time.start.seconds + 0.35 + 0.09 * Double(text[last.range].characters.count))
}

let sentenceEnd = pattern("[.!?]\\s*$")

// MARK: - Start

enum Input { case sound([Int16]), other(Bool), command(String) }

@main struct Main {
  static func main() async {
    var files: [String] = [], pause = 1.5, level = 0.0, args = Array(CommandLine.arguments.dropFirst())
    while !args.isEmpty {
      switch args.removeFirst() {
      case "--check": await check()
      case "--which":                                 // only looks which microphone it would be, and doesn't switch it on
        let c: Choice
        if args.count >= 3 { c = Choice(args[2...].map { Device(Substring($0)) }, input: AudioObjectID(args[0])!, output: AudioObjectID(args[1])!) } else { c = Choice() }
        print("\(c.name)\(c.headset ? ", as a headset" : "")\(c.microphone == nil ? "" : ", read directly")"); exit(0)
      case "--file" where !args.isEmpty: files.append(args.removeFirst())
      case "--pause" where !args.isEmpty: pause = min(max(Double(args.removeFirst()) ?? 2, 0.5), 10)
      case "--level" where !args.isEmpty: level = min(max(Double(args.removeFirst()) ?? 0, 0), 15)
      default: FileHandle.standardError.write(Data("usage: ears [--pause SECONDS] [--level BARS] [--file AUDIO]... | --check\n".utf8)); exit(2)
      }
    }
    let (inputs, input) = AsyncStream<Input>.makeStream()

    // The ways to end it come first, so that they work at any time.
    signal(SIGPIPE, SIG_IGN)
    let signals = [SIGTERM, SIGINT, SIGHUP].map { number in
      signal(number, SIG_IGN)
      let source = DispatchSource.makeSignalSource(signal: number, queue: .global(qos: .userInteractive))
      source.setEventHandler { leave(0) }
      source.resume(); return source
    }
    Thread.detachNewThread {
      while let line = readLine() { if line == "quit" { break }; input.yield(.command(line)) }
      leave(0)
    }

    guard await hasModel() else { fail("The speech model for English isn't on this Mac, and hands-free mode needs it.") }
    let ears = Ears(pause: pause, level: level)
    await ears.start()

    if files.isEmpty {
      guard await AVCaptureDevice.requestAccess(for: .audio) else {
        fail("Offhand can't use the microphone: turn on Terminal in System Settings → Privacy & Security → Microphone.")
      }
      let blocks = Blocks()
      var ready = false
      microphone = Microphone { sound in
        if !ready {                                              // only now does it really hear
          ready = true; events.send("ready")
          DispatchQueue.global().async { if let microphone { events.send("mic", microphone.described) } }
        }
        for block in blocks.add(sound) { input.yield(.sound(block)) }
      }
      microphone!.open()
    } else {
      let sounds = files.map { path in
        guard let file = try? AVAudioFile(forReading: URL(fileURLWithPath: path)) else { fail("The file \(path) can't be read.") }
        return file
      }
      events.send("ready")
      Thread.detachNewThread { play(sounds, into: input) }
    }

    Thread.detachNewThread {
      var before = false
      while true {
        let plays = otherAppPlays()
        if plays != before { before = plays; input.yield(.other(plays)) }
        usleep(250_000)
      }
    }
    for await next in inputs {
      switch next {
      case .sound(let block): await ears.hear(block)
      case .other(let on): await ears.sound(on)
      case .command(let line): await ears.command(line)
      }
    }
    withExtendedLifetime(signals) {}
  }

  static func hasModel() async -> Bool {
    guard SpeechTranscriber.isAvailable else { return false }
    return await SpeechTranscriber.installedLocales.contains { $0.identifier(.bcp47) == "en-US" }
  }

  static func check() async -> Never {
    let model = await hasModel(), microphone: String
    switch AVCaptureDevice.authorizationStatus(for: .audio) {
    case .authorized: microphone = "allowed"
    case .notDetermined: microphone = "not asked yet"
    default: microphone = "not allowed"
    }
    print("speech model: \(model ? "installed" : "missing"), microphone: \(microphone)")
    exit(model && microphone != "not allowed" ? 0 : 1)
  }

  /// "Hear" the files at the pace of real sound, then silence.
  static func play(_ files: [AVAudioFile], into input: AsyncStream<Input>.Continuation) {
    let blocks = Blocks(), speed = Double(ENV["OFFHAND_EARS_SPEED"] ?? "") ?? 1, start = DispatchTime.now()
    var played = 0.0
    func hear(_ sound: AVAudioPCMBuffer) {
      played += Double(sound.frameLength) / sound.format.sampleRate / speed
      let ahead = played - Double(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1e9
      if ahead > 0 { usleep(UInt32(ahead * 1e6)) }
      for block in blocks.add(sound) { input.yield(.sound(block)) }
    }
    for file in files {
      let size = AVAudioFrameCount(file.processingFormat.sampleRate / 20)
      while file.framePosition < file.length {
        guard let sound = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: size), (try? file.read(into: sound, frameCount: size)) != nil, sound.frameLength > 0 else { break }
        hear(sound)
      }
    }
    let silence = AVAudioPCMBuffer(pcmFormat: SOUND, frameCapacity: AVAudioFrameCount(BLOCK))!
    silence.frameLength = AVAudioFrameCount(BLOCK)
    memset(silence.int16ChannelData![0], 0, BLOCK * 2)
    while true { hear(silence) }
  }
}
