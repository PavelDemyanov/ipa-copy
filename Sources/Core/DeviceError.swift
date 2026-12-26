import Foundation

enum DeviceError: LocalizedError, Equatable {
    case frameworkMissing
    case notConnected
    case needsTrust
    case trustPending
    case trustDenied
    case trustNeedsUSB
    case locked
    case noSpace
    case connectionLost
    case service(String)
    case install(code: String, details: String)
    case code(UInt32)

    init(status: Int32) {
        switch UInt32(bitPattern: status) {
        case 0xE800_0025, 0xE800_005C: self = .needsTrust
        case 0xE800_0096: self = .trustPending
        case 0xE800_0095: self = .trustDenied
        case 0xE800_0082: self = .trustNeedsUSB
        case 0xE800_0016, 0xE800_0081: self = .locked
        case 0xE800_00C0: self = .noSpace
        case let other: self = .code(other)
        }
    }

    var errorDescription: String? {
        switch self {
        case .frameworkMissing:
            return String(localized: "Эта версия macOS не поддерживается: не удалось подключить системный модуль для работы с iPhone.")
        case .notConnected:
            return String(localized: "iPhone отключён. Подключите его кабелем и повторите.")
        case .needsTrust:
            return String(localized: "iPhone ещё не доверяет этому Mac.")
        case .trustPending:
            return String(localized: "Нажмите «Доверять» на экране iPhone и введите код-пароль.")
        case .trustDenied:
            return String(localized: "На iPhone нажали «Не доверять». Переподключите кабель и попробуйте снова.")
        case .trustNeedsUSB:
            return String(localized: "Для первого подключения нужен кабель.")
        case .locked:
            return String(localized: "Разблокируйте iPhone и повторите.")
        case .noSpace:
            return String(localized: "На iPhone не хватает места.")
        case .connectionLost:
            return String(localized: "Связь с iPhone прервалась. Проверьте кабель или Wi‑Fi и повторите.")
        case .service(let name):
            return String(localized: "iPhone не ответил на запрос (\(name)).")
        case .install(let code, let details):
            return Self.installMessage(code: code, details: details)
        case .code(let value):
            return String(localized: "Ошибка связи с iPhone (код \(String(value, radix: 16))).")
        }
    }

    private static func installMessage(code: String, details: String) -> String {
        switch code {
        case "DeviceOSVersionTooLow", "MinimumOSVersion":
            return String(localized: "Приложению нужна более новая версия iOS.")
        case "ApplicationVerificationFailed":
            return String(localized: "iPhone не принял подпись приложения.")
        case "DeviceFamilyNotSupported", "DeviceNotSupportedByThinning", "MismatchedApplicationIdentifierEntitlement":
            return String(localized: "Приложение не подходит для этого iPhone.")
        case "NotEnoughSpace", "InsufficientSpace":
            return String(localized: "На iPhone не хватает места.")
        default:
            return String(localized: "iPhone отказался устанавливать приложение (\(code)).")
        }
    }
}
