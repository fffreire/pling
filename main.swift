import AVFoundation
import CoreServices
import Foundation
import SQLite3

let discordBundleID = "com.hnc.discord"
let defaultSound = "/System/Library/Sounds/Glass.aiff"
let fallbackPollInterval: TimeInterval = 2.0

let home = FileManager.default.homeDirectoryForCurrentUser.path
let databaseDirectory = home + "/Library/Group Containers/group.com.apple.usernoted/db2"
let databasePath = databaseDirectory + "/db"
let logPath = home + "/Library/Logs/Pling.log"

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

var lastDatabaseError = ""

func latestDiscordNotificationID() -> Int64? {
  var db: OpaquePointer?
  guard sqlite3_open_v2(databasePath, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
    lastDatabaseError = "open: \(String(cString: sqlite3_errmsg(db))) (errno \(sqlite3_system_errno(db)))"
    sqlite3_close(db)
    return nil
  }
  defer { sqlite3_close(db) }

  let sql = """
    select coalesce(max(r.rec_id), 0) from record r
    join app a on a.app_id = r.app_id
    where lower(a.identifier) = ?
    """
  var statement: OpaquePointer?
  guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
    lastDatabaseError = "query: \(String(cString: sqlite3_errmsg(db))) (errno \(sqlite3_system_errno(db)))"
    return nil
  }
  defer { sqlite3_finalize(statement) }
  let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
  sqlite3_bind_text(statement, 1, discordBundleID, -1, transient)
  guard sqlite3_step(statement) == SQLITE_ROW else { return nil }
  return sqlite3_column_int64(statement, 0)
}

let arguments = Array(CommandLine.arguments.dropFirst())
let testMode = arguments.contains("--test")
let soundPath = arguments.first { !$0.hasPrefix("--") } ?? defaultSound

guard let player = try? AVAudioPlayer(contentsOf: URL(fileURLWithPath: soundPath)) else {
  log("cannot load sound file: \(soundPath)")
  exit(1)
}
player.prepareToPlay()

func play() {
  player.currentTime = 0
  player.play()
}

guard let startID = latestDiscordNotificationID() else {
  log("cannot read the notification database (\(lastDatabaseError)); grant Full Disk Access to pling-watcher")
  exit(2)
}

if testMode {
  log("test: database readable, latest Discord notification id \(startID), playing \(soundPath)")
  play()
  Thread.sleep(forTimeInterval: 2)
  exit(0)
}

enum Watcher {
  static var lastID: Int64 = 0
  static var onNewNotification: () -> Void = {}

  static func check() {
    guard let currentID = latestDiscordNotificationID(), currentID > lastID else { return }
    lastID = currentID
    onNewNotification()
    log("new Discord notification id \(currentID), played sound")
  }
}
Watcher.lastID = startID
Watcher.onNewNotification = play

let streamCallback: FSEventStreamCallback = { _, _, _, _, _, _ in
  Watcher.check()
}
guard
  let stream = FSEventStreamCreate(
    nil, streamCallback, nil, [databaseDirectory] as CFArray,
    FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0,
    FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagNoDefer))
else {
  log("cannot watch the notification database")
  exit(3)
}
FSEventStreamSetDispatchQueue(stream, DispatchQueue.main)
FSEventStreamStart(stream)

let fallbackTimer = DispatchSource.makeTimerSource(queue: DispatchQueue.main)
fallbackTimer.schedule(deadline: .now() + fallbackPollInterval, repeating: fallbackPollInterval)
fallbackTimer.setEventHandler(handler: Watcher.check)
fallbackTimer.resume()

log("watching Discord notifications from id \(startID), sound \(soundPath)")
dispatchMain()
