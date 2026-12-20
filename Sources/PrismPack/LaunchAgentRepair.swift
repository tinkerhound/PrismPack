import Foundation

extension LaunchAgent {
    /// If the agent's plist points at an executable that no longer exists
    /// (the app was moved), or at a test build while this is the
    /// installed copy in /Applications, point it at this app and reload it.
    /// Otherwise leaves a working agent alone, so a test build never takes it
    /// over from the installed copy.
    static func repairIfNeeded() async {
        guard let data = FileManager.default.contents(atPath: plistURL.path),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let stored = (plist["ProgramArguments"] as? [String])?.first,
              let exe = Bundle.main.executablePath,
              stored != exe,
              !FileManager.default.fileExists(atPath: stored)
                || (exe.hasPrefix("/Applications/") && !stored.hasPrefix("/Applications/"))
        else { return }
        let minutes = (plist["StartInterval"] as? Int).map { $0 / 60 } ?? Prefs.checkIntervalMinutes
        do {
            try await install(intervalMinutes: minutes)
            NSLog("Launch agent repaired, %@ to %@", stored, exe)
        } catch {
            NSLog("Launch agent repair failed: %@", error.localizedDescription)
        }
    }
}
