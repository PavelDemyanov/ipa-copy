import AppKit
import Observation

/// Что сейчас происходит с одним приложением.
enum JobState: Equatable {
    case idle, waiting
    case downloading(Double?)
    case checking
    case copying(Double)
    case installing(Double)
    case done
    case failed(String)

    var isRunning: Bool {
        switch self {
        case .downloading, .checking, .copying, .installing: true
        default: false
        }
    }
}

/// Строка списка. Отдельный объект на приложение, чтобы ход загрузки перерисовывал одну строку, а не весь список.
@MainActor @Observable
final class AppItem: Identifiable {
    nonisolated let app: InstalledApp
    var icon: NSImage?
    var isSelected = false
    var job: JobState = .idle

    nonisolated var id: String { app.bundleID }

    init(_ app: InstalledApp, isSelected: Bool = false) {
        self.app = app
        self.isSelected = isSelected
    }

    func matches(_ query: String) -> Bool {
        query.isEmpty || app.name.localizedCaseInsensitiveContains(query) || app.seller.localizedCaseInsensitiveContains(query)
    }
}

/// Приложения старого iPhone, разложенные по тому, что с ними можно сделать.
@MainActor
struct AppSections {
    /// Нет ни на новом iPhone, ни в App Store: ради них программа и нужна.
    var gone: [AppItem] = []
    /// Нет на новом iPhone, но в App Store они есть.
    var available: [AppItem] = []
    /// Проверить App Store не удалось.
    var unknown: [AppItem] = []
    /// Поставлены не из App Store: переносить нечем.
    var unsupported: [AppItem] = []
    var alreadyThere = 0

    var transferable: [AppItem] { gone + available + unknown }
    var isEmpty: Bool { gone.isEmpty && available.isEmpty && unknown.isEmpty && unsupported.isEmpty }
}
