import AVFoundation
import AppKit
import ApplicationServices

let notificationCenterBundleID = "com.apple.notificationcenterui"
let sourceAppName = "Discord"
let defaultSound = "/System/Library/Sounds/Glass.aiff"
let scanInterval: TimeInterval = 0.25
let logPath = FileManager.default.homeDirectoryForCurrentUser.path + "/Library/Logs/Pling.log"

func log(_ message: String) {
  let line = "\(ISO8601DateFormatter().string(from: Date())) \(message)\n"
  let data = Data(line.utf8)
  FileHandle.standardError.write(data)
  if let handle = FileHandle(forWritingAtPath: logPath) {
    handle.seekToEndOfFile()
    handle.write(data)
    try? handle.close()
  } else {
    FileManager.default.createFile(atPath: logPath, contents: data)
  }
}

let arguments = Array(CommandLine.arguments.dropFirst())
let debug = arguments.contains("--debug")
let soundPath = arguments.first { !$0.hasPrefix("--") } ?? defaultSound

guard let player = try? AVAudioPlayer(contentsOf: URL(fileURLWithPath: soundPath)) else {
  log("cannot load sound file: \(soundPath)")
  exit(1)
}
player.prepareToPlay()

func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
  var value: CFTypeRef?
  guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
  return value
}

func string(_ element: AXUIElement, _ name: String) -> String? {
  attribute(element, name) as? String
}

func children(_ element: AXUIElement) -> [AXUIElement] {
  guard let value = attribute(element, kAXChildrenAttribute), CFGetTypeID(value) == CFArrayGetTypeID()
  else { return [] }
  return (value as? [AnyObject] ?? []).compactMap { item in
    CFGetTypeID(item) == AXUIElementGetTypeID() ? (item as! AXUIElement) : nil
  }
}

func isBanner(_ element: AXUIElement) -> Bool {
  guard let subrole = string(element, kAXSubroleAttribute) else { return false }
  return subrole.hasPrefix("AXNotificationCenter")
}

func banners(in element: AXUIElement, depth: Int = 0) -> [AXUIElement] {
  if isBanner(element) { return [element] }
  guard depth < 8 else { return [] }
  return children(element).flatMap { banners(in: $0, depth: depth + 1) }
}

func texts(in element: AXUIElement, depth: Int = 0) -> [String] {
  let own = [kAXDescriptionAttribute, kAXTitleAttribute, kAXValueAttribute]
    .compactMap { string(element, $0) }
    .filter { !$0.isEmpty }
  guard depth < 4 else { return own }
  return own + children(element).flatMap { texts(in: $0, depth: depth + 1) }
}

func isFromSourceApp(_ banner: AXUIElement) -> Bool {
  texts(in: banner).contains { text in
    text == sourceAppName || text.hasPrefix(sourceAppName + ",")
  }
}

enum Watcher {
  static var app: AXUIElement?
  static var appPID: pid_t = 0
  static var observer: AXObserver?
  static var seen: [AXUIElement] = []
  static var trusted = false
  static var onDiscordBanner: () -> Void = {}

  static func attach() {
    guard
      let running = NSRunningApplication.runningApplications(
        withBundleIdentifier: notificationCenterBundleID
      ).first
    else { return }
    let pid = running.processIdentifier
    guard pid != appPID else { return }
    appPID = pid
    let element = AXUIElementCreateApplication(pid)
    app = element
    seen = banners(in: element)

    var newObserver: AXObserver?
    let callback: AXObserverCallback = { _, _, _, _ in Watcher.scan() }
    guard AXObserverCreate(pid, callback, &newObserver) == .success, let newObserver else { return }
    for name in [kAXWindowCreatedNotification, kAXCreatedNotification, kAXLayoutChangedNotification] {
      AXObserverAddNotification(newObserver, element, name as CFString, nil)
    }
    CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(newObserver), .defaultMode)
    observer = newObserver
    log("watching Discord notification banners, sound \(soundPath)")
  }

  static func scan() {
    guard let app else { return }
    let current = banners(in: app)
    for banner in current where !seen.contains(where: { CFEqual($0, banner) }) {
      let fromSource = isFromSourceApp(banner)
      if debug {
        let preview = texts(in: banner).prefix(1).map { String($0.prefix(40)) }
        log("banner \(fromSource ? "from Discord" : "from another app"): \(preview)")
      }
      if fromSource {
        onDiscordBanner()
        log("Discord banner appeared, played sound")
      }
    }
    seen = current
  }

  static func tick() {
    if !trusted {
      trusted = AXIsProcessTrusted()
      if !trusted { return }
      log("Accessibility access granted")
    }
    attach()
    scan()
  }
}

Watcher.onDiscordBanner = {
  player.currentTime = 0
  player.play()
}

let promptKey = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
if !AXIsProcessTrustedWithOptions([promptKey: true] as CFDictionary) {
  log("waiting for Accessibility access: System Settings > Privacy & Security > Accessibility > pling-watcher")
}

let timer = Timer(timeInterval: scanInterval, repeats: true) { _ in Watcher.tick() }
RunLoop.main.add(timer, forMode: .common)
CFRunLoopRun()
