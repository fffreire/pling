import Foundation


struct AppSound: Codable, Hashable {
  var name: String
  var sound: String?
}

struct Config: Codable, Equatable {
  var enabled = true
  var sound = "Built-in/Pling.wav"
  var volume = 0.8
  var shuffle = false
  var apps: [AppSound]?

  var appSounds: [AppSound] {
    var seen = Set<String>()
    return (apps ?? [AppSound(name: "Discord")]).filter { app in
      let key = app.name.trimmingCharacters(in: .whitespaces).lowercased()
      return !key.isEmpty && seen.insert(key).inserted
    }
  }

  func sound(for app: AppSound) -> String { app.sound ?? sound }
}
