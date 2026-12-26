import Foundation

/// Установочный файл. Проверяем его до того, как трогать iPhone.
struct IPAPackage: Sendable {
    enum Problem: LocalizedError {
        case damaged, wrongApp
        var errorDescription: String? {
            switch self {
            case .damaged: return String(localized: "Скачанный файл повреждён. Попробуйте ещё раз.")
            case .wrongApp: return String(localized: "App Store прислал другое приложение. Установка отменена.")
            }
        }
    }

    let url: URL
    let bundleID: String
    let version: String
    /// Лицензия Apple на это приложение для этого Apple ID.
    let sinf: Data
    let storeMetadata: Data

    init(url: URL, expectedBundleID: String? = nil) throws {
        self.url = url
        do {
            let zip = try ZipReader(url: url)
            guard let infoEntry = zip.entries.first(where: { entry in
                let parts = entry.name.split(separator: "/")
                return parts.count == 3 && parts[0] == "Payload" && parts[1].hasSuffix(".app") && parts[2] == "Info.plist"
            }) else { throw Problem.damaged }
            let license = infoEntry.name.dropLast("Info.plist".count) + "SC_Info/"

            guard let info = try PropertyListSerialization.propertyList(from: zip.data(infoEntry), format: nil) as? [String: Any],
                  let bundleID = info["CFBundleIdentifier"] as? String,
                  let executable = info["CFBundleExecutable"] as? String,
                  let sinfEntry = zip.entries.first(where: { $0.name == "\(license)\(executable).sinf" })
                    ?? zip.entries.first(where: { $0.name.hasPrefix(license) && $0.name.hasSuffix(".sinf") }),
                  let metadataEntry = zip.entries.first(where: { $0.name == "iTunesMetadata.plist" })
            else { throw Problem.damaged }
            if let expectedBundleID, expectedBundleID != bundleID { throw Problem.wrongApp }

            self.bundleID = bundleID
            version = (info["CFBundleShortVersionString"] as? String) ?? (info["CFBundleVersion"] as? String) ?? ""
            sinf = try zip.data(sinfEntry)
            storeMetadata = try zip.data(metadataEntry)
        } catch is ZipReader.Damaged {
            throw Problem.damaged
        }
    }

    /// Контрольные суммы всего архива: обрыв скачивания лучше заметить здесь, а не на iPhone.
    func verify() async throws {
        let path = url.path
        let status: Int32 = try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
                process.arguments = ["-tqq", path]
                process.standardOutput = FileHandle.nullDevice
                process.standardError = FileHandle.nullDevice
                do { try process.run() } catch { continuation.resume(throwing: error); return }
                process.waitUntilExit()
                continuation.resume(returning: process.terminationStatus)
            }
        }
        // 1 — предупреждение, содержимое при этом целое
        guard status <= 1 else { throw Problem.damaged }
    }
}
