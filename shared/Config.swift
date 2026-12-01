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
    (apps ?? [AppSound(name: "Discord")]).filter { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
  }

  func sound(for app: AppSound) -> String { app.sound ?? sound }
}
