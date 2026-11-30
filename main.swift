import Foundation
import SQLite3

let discordBundleID = "com.hnc.discord"
let defaultSound = "/System/Library/Sounds/Glass.aiff"
let pollInterval: TimeInterval = 1.0

let home = FileManager.default.homeDirectoryForCurrentUser.path
let databasePath = home + "/Library/Group Containers/group.com.apple.usernoted/db2/db"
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

func latestDiscordNotificationID() -> Int64? {
  var db: OpaquePointer?
  guard sqlite3_open_v2(databasePath, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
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
  guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return nil }
  defer { sqlite3_finalize(statement) }
  let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
  sqlite3_bind_text(statement, 1, discordBundleID, -1, transient)
  guard sqlite3_step(statement) == SQLITE_ROW else { return nil }
  return sqlite3_column_int64(statement, 0)
}

func play(_ soundPath: String) {
  let process = Process()
  process.executableURL = URL(fileURLWithPath: "/usr/bin/afplay")
  process.arguments = [soundPath]
  do {
    try process.run()
  } catch {
    log("could not play \(soundPath): \(error)")
  }
}

let arguments = Array(CommandLine.arguments.dropFirst())
let testMode = arguments.contains("--test")
let soundPath = arguments.first { !$0.hasPrefix("--") } ?? defaultSound

guard FileManager.default.fileExists(atPath: soundPath) else {
  log("sound file not found: \(soundPath)")
  exit(1)
}

guard let startID = latestDiscordNotificationID() else {
  log("cannot read the notification database; grant Full Disk Access to Pling.app")
  exit(2)
}

if testMode {
  log("test: database readable, latest Discord notification id \(startID), playing \(soundPath)")
  play(soundPath)
  Thread.sleep(forTimeInterval: 2)
  exit(0)
}

log("watching Discord notifications from id \(startID), sound \(soundPath)")
var lastID = startID
while true {
  Thread.sleep(forTimeInterval: pollInterval)
  guard let currentID = latestDiscordNotificationID() else { continue }
  if currentID > lastID {
    log("new Discord notification id \(currentID), playing sound")
    play(soundPath)
  }
  lastID = max(lastID, currentID)
}
