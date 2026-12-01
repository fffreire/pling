import AVFoundation
import AppKit
import SwiftUI
import UniformTypeIdentifiers

let libraryBaseURL = URL(string: "https://raw.githubusercontent.com/fffreire/pling/main/sounds/library/")!
let librarySounds = ["Kalimba", "Glass rim", "Pop", "Bright chord", "Blip", "Harp run"]
let audioExtensions: Set<String> = ["mp3", "wav", "aiff", "aif", "m4a", "caf"]

let supportURL = FileManager.default.homeDirectoryForCurrentUser
  .appendingPathComponent("Library/Application Support/Pling")
let soundsURL = supportURL.appendingPathComponent("Sounds")
let configURL = supportURL.appendingPathComponent("config.json")
let statusURL = supportURL.appendingPathComponent("status.json")

let chime = Color(red: 0.098, green: 0.776, blue: 0.690)

struct Status: Codable {
  var accessibility = false
  var pid: Int32 = 0
}

struct Sound: Identifiable, Hashable {
  let path: String
  var id: String { path }
  var name: String { ((path as NSString).lastPathComponent as NSString).deletingPathExtension }
}

@MainActor
final class Model: ObservableObject {
  @Published var config = Config() { didSet { save() } }
  @Published var builtIn: [Sound] = []
  @Published var yours: [Sound] = []
  @Published var watcherRunning = false
  @Published var accessibility = false
  @Published var downloading: Set<String> = []
  @Published var message = ""
  @Published var selectedApp = ""
  private var preview: AVAudioPlayer?
  private var loading = true
  private var configUnreadable = false

  init() {
    try? FileManager.default.createDirectory(at: soundsURL, withIntermediateDirectories: true)
    if let data = try? Data(contentsOf: configURL) {
      do {
        config = try JSONDecoder().decode(Config.self, from: data)
      } catch {
        configUnreadable = true
        message = "config.json has an error, so changes won't be saved until it's fixed"
      }
    }
    loading = false
    refresh()
  }

  func refresh() {
    builtIn = sounds(in: "Built-in") + sounds(in: "Downloaded")
    yours = sounds(in: "Yours")
    if let data = try? Data(contentsOf: statusURL), let status = try? JSONDecoder().decode(Status.self, from: data) {
      watcherRunning = status.pid > 0 && kill(status.pid, 0) == 0
      accessibility = watcherRunning && status.accessibility
    } else {
      watcherRunning = false
      accessibility = false
    }
  }

  private func sounds(in folder: String) -> [Sound] {
    let url = soundsURL.appendingPathComponent(folder)
    let names = (try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []
    return names
      .filter { audioExtensions.contains(($0 as NSString).pathExtension.lowercased()) }
      .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
      .map { Sound(path: "\(folder)/\($0)") }
  }

  private func save() {
    guard !loading else { return }
    if configUnreadable {
      message = "config.json has an error, so changes won't be saved until it's fixed"
      return
    }
    guard let data = try? JSONEncoder().encode(config) else { return }
    try? data.write(to: configURL, options: .atomic)
  }

  var statusLine: String {
    if !watcherRunning { return "Not running. Run install.sh" }
    if !accessibility { return "Needs Accessibility permission" }
    if !config.enabled { return "Paused" }
    let names = config.appSounds.map(\.name)
    if names.isEmpty { return "No apps selected" }
    let listening = "Listening for \(names.joined(separator: ", "))"
    return config.shuffle ? "\(listening) · shuffling" : listening
  }

  func play(_ sound: Sound) {
    guard let player = try? AVAudioPlayer(contentsOf: soundsURL.appendingPathComponent(sound.path)) else {
      message = "\(sound.name) can't be played"
      return
    }
    player.volume = Float(config.volume)
    player.play()
    preview = player
  }

  var apps: [AppSound] { config.appSounds }
  var currentApp: AppSound? { apps.first { $0.name == selectedApp } ?? apps.first }
  var currentSound: String { currentApp.map { config.sound(for: $0) } ?? config.sound }

  func select(_ sound: Sound) {
    if let index = apps.firstIndex(where: { $0.name == currentApp?.name }) {
      var updated = apps
      updated[index].sound = sound.path
      config.apps = updated
    } else {
      config.sound = sound.path
    }
    play(sound)
  }

  func surprise() {
    let pool = (builtIn + yours).filter { $0.path != currentSound }
    if let pick = pool.randomElement() { select(pick) }
  }

  func test() {
    let pool = builtIn + yours
    let sound = config.shuffle ? pool.randomElement() : pool.first { $0.path == currentSound }
    if let sound { play(sound) }
  }

  func addApp() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.application]
    panel.directoryURL = URL(fileURLWithPath: "/Applications")
    panel.prompt = "Add"
    NSApp.activate(ignoringOtherApps: true)
    guard panel.runModal() == .OK, let url = panel.url else { return }
    let info = Bundle(url: url)?.localizedInfoDictionary ?? Bundle(url: url)?.infoDictionary
    let name = (info?["CFBundleDisplayName"] ?? info?["CFBundleName"]) as? String ?? url.deletingPathExtension().lastPathComponent
    if !apps.contains(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
      config.apps = apps + [AppSound(name: name, sound: currentSound)]
    }
    selectedApp = name
    if !configUnreadable { message = "Pick a sound for \(name)" }
  }

  func removeApp(_ app: AppSound) {
    config.apps = apps.filter { $0.name != app.name }
    if selectedApp == app.name { selectedApp = "" }
  }

  func soundName(for app: AppSound) -> String {
    let path = config.sound(for: app)
    let exists = FileManager.default.fileExists(atPath: soundsURL.appendingPathComponent(path).path)
    return exists ? Sound(path: path).name : "Missing sound"
  }

  func addFile(_ url: URL) {
    guard audioExtensions.contains(url.pathExtension.lowercased()) else {
      message = "Pick an MP3, WAV, AIFF or M4A file"
      return
    }
    let folder = soundsURL.appendingPathComponent("Yours")
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let destination = folder.appendingPathComponent(url.lastPathComponent)
    try? FileManager.default.removeItem(at: destination)
    do {
      try FileManager.default.copyItem(at: url, to: destination)
    } catch {
      message = "Couldn't copy \(url.lastPathComponent): \(error.localizedDescription)"
      return
    }
    refresh()
    select(Sound(path: "Yours/\(url.lastPathComponent)"))
    if !configUnreadable { message = "\(url.lastPathComponent) now plays for \(currentApp?.name ?? "your apps")" }
  }

  func chooseFile() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.mp3, .wav, .aiff, .mpeg4Audio]
    panel.allowsMultipleSelection = false
    NSApp.activate(ignoringOtherApps: true)
    if panel.runModal() == .OK, let url = panel.url { addFile(url) }
  }

  func isDownloaded(_ name: String) -> Bool {
    builtIn.contains { $0.name == name }
  }

  func download(_ name: String) async {
    downloading.insert(name)
    defer { downloading.remove(name) }
    let fileName = "\(name).wav"
    guard let source = URL(string: fileName.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? "", relativeTo: libraryBaseURL)
    else { return }
    do {
      let (data, response) = try await URLSession.shared.data(from: source)
      guard (response as? HTTPURLResponse)?.statusCode == 200 else {
        message = "Couldn't download \(name). Try again later."
        return
      }
      let folder = soundsURL.appendingPathComponent("Downloaded")
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      try data.write(to: folder.appendingPathComponent(fileName), options: .atomic)
      refresh()
      message = "\(name) added to Sounds"
    } catch {
      message = "Couldn't download \(name): \(error.localizedDescription)"
    }
  }

  func downloadRandom() async {
    let fresh = librarySounds.filter { !isDownloaded($0) }.shuffled().prefix(3)
    guard !fresh.isEmpty else {
      message = "You have all the free sounds"
      return
    }
    for name in fresh { await download(name) }
    message = "Added \(fresh.joined(separator: ", "))"
  }
}

func glyphImage() -> NSImage {
  let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
    let scale: CGFloat = 18 / 24
    let transform = NSAffineTransform()
    transform.scale(by: scale)
    transform.concat()
    NSColor.black.setStroke()
    let stem = NSBezierPath()
    stem.move(to: NSPoint(x: 7, y: 20))
    stem.line(to: NSPoint(x: 7, y: 9))
    stem.lineWidth = 2.4
    stem.lineCapStyle = .round
    stem.stroke()
    let bowl = NSBezierPath(ovalIn: NSRect(x: 7, y: 7.8, width: 7.2, height: 7.2))
    bowl.lineWidth = 2.4
    bowl.stroke()
    for (radius, width) in [(6.6, 2.0), (9.6, 1.8)] as [(CGFloat, CGFloat)] {
      let arc = NSBezierPath()
      arc.appendArc(withCenter: NSPoint(x: 11.6, y: 11.5), radius: radius, startAngle: -38, endAngle: 38)
      arc.lineWidth = width
      arc.lineCapStyle = .round
      arc.stroke()
    }
    return true
  }
  image.isTemplate = true
  return image
}

struct SoundRow: View {
  @ObservedObject var model: Model
  let sound: Sound

  var body: some View {
    let selected = model.currentSound == sound.path
    HStack(spacing: 10) {
      Button { model.play(sound) } label: {
        Image(systemName: "play.fill").font(.system(size: 9)).frame(width: 24, height: 24)
          .background(Circle().fill(Color.primary.opacity(0.08)))
      }
      .buttonStyle(.plain)
      .help("Preview \(sound.name)")
      Text(sound.name).lineLimit(1).truncationMode(.middle)
      Spacer()
      Image(systemName: "checkmark").foregroundStyle(chime).opacity(selected ? 1 : 0)
    }
    .padding(.horizontal, 8).padding(.vertical, 4)
    .background(RoundedRectangle(cornerRadius: 7).fill(selected ? chime.opacity(0.14) : .clear))
    .contentShape(Rectangle())
    .onTapGesture { model.select(sound) }
    .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
  }
}

func appIcon(_ name: String) -> NSImage {
  let folders = ["/Applications", "/System/Applications", "/Applications/Utilities", "\(NSHomeDirectory())/Applications"]
  for folder in folders where FileManager.default.fileExists(atPath: "\(folder)/\(name).app") {
    return NSWorkspace.shared.icon(forFile: "\(folder)/\(name).app")
  }
  return NSWorkspace.shared.icon(for: .application)
}

struct AppRow: View {
  @ObservedObject var model: Model
  let app: AppSound

  var body: some View {
    let selected = model.currentApp == app
    HStack(spacing: 10) {
      Image(nsImage: appIcon(app.name)).resizable().frame(width: 22, height: 22)
      Text(app.name).lineLimit(1)
      Spacer()
      Text(model.soundName(for: app)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
      Button { model.removeApp(app) } label: {
        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
      }
      .buttonStyle(.plain)
      .help("Stop playing a sound for \(app.name)")
    }
    .padding(.horizontal, 8).padding(.vertical, 4)
    .background(RoundedRectangle(cornerRadius: 7).fill(selected ? chime.opacity(0.14) : .clear))
    .contentShape(Rectangle())
    .onTapGesture { model.selectedApp = app.name }
    .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
  }
}

struct SectionHeader<Trailing: View>: View {
  let title: String
  @ViewBuilder let trailing: Trailing

  var body: some View {
    HStack {
      Text(title.uppercased()).font(.system(size: 10, weight: .semibold)).tracking(0.6).foregroundStyle(.secondary)
      Spacer()
      trailing
    }
    .padding(.horizontal, 8)
  }
}

struct PlingMenu: View {
  @ObservedObject var model: Model
  @State private var dropTargeted = false

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 12) {
        Image(nsImage: NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)).resizable().frame(width: 32, height: 32)
        VStack(alignment: .leading, spacing: 1) {
          Text("Pling").font(.system(size: 15, weight: .bold))
          HStack(spacing: 5) {
            Circle().fill(model.accessibility && model.config.enabled ? chime : Color.secondary).frame(width: 6, height: 6)
            Text(model.statusLine).font(.caption).foregroundStyle(.secondary)
          }
        }
        Spacer()
        Toggle("", isOn: $model.config.enabled).toggleStyle(.switch).tint(chime).labelsHidden()
          .help("Turn Pling on or off")
      }
      .padding(14)

      Divider()
      ScrollView {
        VStack(alignment: .leading, spacing: 12) {
          VStack(spacing: 2) {
            SectionHeader(title: "Apps") {
              Button("Add app…") { model.addApp() }.buttonStyle(.link).font(.caption)
            }
            if model.apps.isEmpty {
              Text("Add an app to play a sound for its notifications").font(.callout).foregroundStyle(.secondary)
                .padding(.horizontal, 8).padding(.vertical, 4).frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(model.apps, id: \.name) { AppRow(model: model, app: $0) }
          }

          VStack(spacing: 2) {
            SectionHeader(title: model.currentApp.map { "Sound for \($0.name)" } ?? "Sounds") {
              Button("Surprise me") { model.surprise() }.buttonStyle(.link).font(.caption)
            }
            LazyVGrid(columns: [GridItem(spacing: 2), GridItem(spacing: 2)], spacing: 2) {
              ForEach(model.builtIn) { SoundRow(model: model, sound: $0) }
            }
          }

          VStack(spacing: 2) {
            SectionHeader(title: "Your sounds") { EmptyView() }
            ForEach(model.yours) { SoundRow(model: model, sound: $0) }
            Button { model.chooseFile() } label: {
              Text("Add MP3, WAV or M4A… or drop it here").font(.callout).frame(maxWidth: .infinity).padding(8)
                .overlay(
                  RoundedRectangle(cornerRadius: 9)
                    .strokeBorder(dropTargeted ? chime : Color.secondary.opacity(0.4), style: StrokeStyle(lineWidth: 1.2, dash: [4]))
                )
            }
            .buttonStyle(.plain).foregroundStyle(.secondary).padding(.horizontal, 8).padding(.top, 4)
            .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
              guard let provider = providers.first else { return false }
              _ = provider.loadObject(ofClass: URL.self) { url, _ in
                if let url { Task { @MainActor in model.addFile(url) } }
              }
              return true
            }
          }

          VStack(spacing: 2) {
            SectionHeader(title: "More free sounds") {
              Button("Get 3 at random") { Task { await model.downloadRandom() } }.buttonStyle(.link).font(.caption)
            }
            ForEach(librarySounds, id: \.self) { name in
              HStack {
                Text(name)
                Spacer()
                if model.downloading.contains(name) {
                  ProgressView().controlSize(.small)
                } else if model.isDownloaded(name) {
                  Text("Added").font(.caption).foregroundStyle(.secondary)
                } else {
                  Button("Get") { Task { await model.download(name) } }.controlSize(.small)
                }
              }
              .padding(.horizontal, 8).padding(.vertical, 3)
            }
          }
        }
        .padding(.vertical, 10).padding(.horizontal, 6)
      }
      .frame(height: 380)

      Divider()
      VStack(spacing: 8) {
        HStack {
          Image(systemName: "speaker.fill").foregroundStyle(.secondary)
          Slider(value: $model.config.volume, in: 0...1).tint(chime)
        }
        Toggle("Play a random sound for every app", isOn: $model.config.shuffle).toggleStyle(.switch).tint(chime)
          .controlSize(.small)
      }
      .padding(.horizontal, 14).padding(.vertical, 10)

      if !model.message.isEmpty {
        Text(model.message).font(.caption).foregroundStyle(.secondary).padding(.horizontal, 14).padding(.bottom, 6)
          .frame(maxWidth: .infinity, alignment: .leading)
      }

      Divider()
      HStack {
        Circle().fill(model.accessibility ? chime : Color.orange).frame(width: 6, height: 6)
        Text(model.accessibility ? "Accessibility on" : "Accessibility off").font(.caption).foregroundStyle(.secondary)
        if !model.accessibility {
          Button("Open") {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
          }
          .buttonStyle(.link).font(.caption)
        }
        Spacer()
        Button("Test") { model.test() }.controlSize(.small)
        Button("Quit") { NSApp.terminate(nil) }.controlSize(.small)
      }
      .padding(.horizontal, 14).padding(.vertical, 10)
    }
    .frame(width: 340)
    .onAppear { model.refresh() }
  }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  static let model = Model()
  private var window: NSWindow?

  static let showWindowNotification = Notification.Name("app.pling.menu.show")

  func applicationDidFinishLaunching(_ notification: Notification) {
    let others = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
      .filter { $0.processIdentifier != getpid() }
    if !others.isEmpty {
      if !CommandLine.arguments.contains("--login") {
        DistributedNotificationCenter.default().postNotificationName(
          Self.showWindowNotification, object: nil, deliverImmediately: true)
      }
      NSApp.terminate(nil)
      return
    }
    DistributedNotificationCenter.default().addObserver(
      forName: Self.showWindowNotification, object: nil, queue: .main
    ) { _ in
      MainActor.assumeIsolated { self.showWindow() }
    }
    if !CommandLine.arguments.contains("--login") { showWindow() }
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    showWindow()
    return false
  }

  func showWindow() {
    if window == nil {
      let created = NSWindow(
        contentRect: .zero, styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
      created.title = "Pling"
      created.contentView = NSHostingView(rootView: PlingMenu(model: Self.model))
      created.isReleasedWhenClosed = false
      created.center()
      window = created
    }
    NSApp.activate(ignoringOtherApps: true)
    window?.makeKeyAndOrderFront(nil)
  }
}

@main
struct PlingApp: App {
  @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
  @ObservedObject private var model = AppDelegate.model

  var body: some Scene {
    MenuBarExtra {
      PlingMenu(model: model)
    } label: {
      Image(nsImage: glyphImage())
    }
    .menuBarExtraStyle(.window)
  }
}
