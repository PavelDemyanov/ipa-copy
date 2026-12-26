import Foundation

struct Device: Identifiable, Hashable, Sendable {
    enum Link: Sendable { case usb, wifi }
    enum State: Hashable, Sendable {
        case ready
        /// iPhone ещё не доверяет этому Mac.
        case needsTrust
        /// iPhone заблокирован кодом-паролем.
        case locked
        case unavailable(String)
    }

    let id: String
    var name: String
    var productType: String
    var modelName: String
    var systemVersion: String
    var link: Link
    var state: State
}

struct InstalledApp: Identifiable, Hashable, Sendable {
    let bundleID: String
    var name: String
    var version: String
    var seller: String
    /// Номер приложения в App Store. Без него скачать приложение нельзя.
    var storeID: Int64?
    /// Номер именно той версии, что стоит на телефоне.
    var externalVersionID: Int64?
    /// Apple ID, с которого приложение было получено.
    var appleID: String?
    /// Страна магазина, где его получили.
    var storefront: String?

    var id: String { bundleID }
    var isFromAppStore: Bool { storeID != nil }
}

/// Есть ли приложение в App Store сейчас. «Неизвестно» и «нет» — разные ответы:
/// при сбое сети нельзя пугать пользователя тем, что приложение пропало.
enum StoreAvailability: Sendable { case unknown, available, missing }
