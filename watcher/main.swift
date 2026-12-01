import AVFoundation
import AppKit
import ApplicationServices

let notificationCenterBundleID = "com.apple.notificationcenterui"
let scanInterval: TimeInterval = 0.25
let audioExtensions: Set<String> = ["mp3", "wav", "aiff", "aif", "m4a", "caf"]

let home = FileManager.default.homeDirectoryForCurrentUser
let supportURL = home.appendingPathComponent("Library/Application Support/Pling")
let soundsURL = supportURL.appendingPathComponent("Sounds")
let configURL = supportURL.appendingPathComponent("config.json")
let statusURL = supportURL.appendingPathComponent("status.json")
let logPath = home.appendingPathComponent("Library/Logs/Pling.log").path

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

enum Settings {
  static var config = Config()
  static var configModified: Date?
  static var players: [String: AVAudioPlayer] = [:]

  static func reloadIfChanged() {
    let modified = (try? FileManager.default.attributesOfItem(atPath: configURL.path))?[.modificationDate] as? Date
    guard modified != configModified else { return }
    configModified = modified
    guard let data = try? Data(contentsOf: configURL) else { return }
    do {
      config = try JSONDecoder().decode(Config.self, from: data)
    } catch {
      log("cannot read config.json, keeping previous settings: \(error)")
      return
    }
    let apps = config.appSounds.map { "\($0.name): \(config.sound(for: $0))" }.joined(separator: ", ")
    log("settings loaded: \(apps.isEmpty ? "no apps" : apps), volume \(Int(config.volume * 100))%, \(config.enabled ? "on" : "paused")\(config.shuffle ? ", shuffle" : "")")
  }

  static func allSounds() -> [String] {
    guard let walker = FileManager.default.enumerator(at: soundsURL, includingPropertiesForKeys: nil) else { return [] }
    return walker.compactMap { item in
      guard let url = item as? URL, audioExtensions.contains(url.pathExtension.lowercased()) else { return nil }
      return String(url.path.dropFirst(soundsURL.path.count + 1))
    }
  }

  static func preparedPlayer(for sound: String) -> AVAudioPlayer? {
    if let cached = players[sound] { return cached }
    let url = soundsURL.appendingPathComponent(sound)
    guard let loaded = try? AVAudioPlayer(contentsOf: url) else {
      log("cannot load sound: \(url.path)")
      return nil
    }
    loaded.prepareToPlay()
    players[sound] = loaded
    return loaded
  }

  static func play(for app: AppSound) {
    guard config.enabled else { return }
    let chosen = config.sound(for: app)
    let sound = config.shuffle ? (allSounds().randomElement() ?? chosen) : chosen
    let played = preparedPlayer(for: sound).map { (sound, $0) } ?? preparedPlayer(for: config.sound).map { (config.sound, $0) }
    guard let (path, player) = played else { return }
    player.volume = Float(config.volume)
    player.currentTime = 0
    player.play()
    log("\(app.name) banner appeared, played \(path)")
  }

  static func writeStatus(accessibility: Bool) {
    let json = "{\"accessibility\": \(accessibility), \"pid\": \(getpid())}\n"
    try? json.write(to: statusURL, atomically: true, encoding: .utf8)
  }
}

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

func banners(in element: AXUIElement, depth: Int = 0) -> [AXUIElement] {
  if string(element, kAXSubroleAttribute)?.hasPrefix("AXNotificationCenter") == true { return [element] }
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

func matchingApp(_ banner: AXUIElement, in apps: [AppSound]) -> AppSound? {
  let bannerTexts = texts(in: banner)
  return apps.first { app in
    bannerTexts.contains {
      $0.caseInsensitiveCompare(app.name) == .orderedSame || $0.lowercased().hasPrefix(app.name.lowercased() + ",")
    }
  }
}

enum Watcher {
  static var app: AXUIElement?
  static var appPID: pid_t = 0
  static var observer: AXObserver?
  static var seen: [AXUIElement] = []
  static var trusted = false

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
    log("watching notification banners")
  }

  static func scan() {
    guard let app else { return }
    let current = banners(in: app)
    let apps = Settings.config.appSounds
    for banner in current where !seen.contains(where: { CFEqual($0, banner) }) {
      if let match = matchingApp(banner, in: apps) { Settings.play(for: match) }
    }
    seen = current
  }

  static func tick() {
    Settings.reloadIfChanged()
    if !trusted {
      trusted = AXIsProcessTrusted()
      if !trusted { return }
      Settings.writeStatus(accessibility: true)
      log("Accessibility access granted")
    }
    attach()
    scan()
  }
}

try? FileManager.default.createDirectory(at: soundsURL, withIntermediateDirectories: true)
Settings.reloadIfChanged()
Settings.writeStatus(accessibility: false)
Settings.config.appSounds.forEach { _ = Settings.preparedPlayer(for: Settings.config.sound(for: $0)) }

let promptKey = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
if !AXIsProcessTrustedWithOptions([promptKey: true] as CFDictionary) {
  log("waiting for Accessibility access: System Settings > Privacy & Security > Accessibility > pling-watcher")
}

let timer = Timer(timeInterval: scanInterval, repeats: true) { _ in Watcher.tick() }
RunLoop.main.add(timer, forMode: .common)
CFRunLoopRun()
