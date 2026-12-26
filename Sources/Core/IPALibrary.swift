import Foundation

/// Сохранённые установочные файлы. Если Apple когда-нибудь перестанет отдавать приложение,
/// его всё ещё можно будет поставить отсюда.
struct IPALibrary: Sendable {
    let folder: URL

    static let standard = IPALibrary(folder: URL.applicationSupportDirectory.appending(path: "IPA Copy/Apps", directoryHint: .isDirectory))

    func prepare() throws { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }

    func location(for app: InstalledApp) -> URL {
        let title = "\(app.name) \(app.version)".components(separatedBy: CharacterSet(charactersIn: "/:\\\n")).joined(separator: "-")
        return folder.appending(path: "\(title.prefix(80)) [\(app.bundleID)].ipa")
    }

    func savedCopy(of app: InstalledApp) -> URL? {
        files().first { $0.lastPathComponent.hasSuffix("[\(app.bundleID)].ipa") }
    }

    func files() -> [URL] {
        let items = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return items.filter { $0.pathExtension == "ipa" }
    }

    var totalSize: Int64 {
        files().reduce(0) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
    }

    func removeAll() throws { for file in files() { try FileManager.default.removeItem(at: file) } }
}
