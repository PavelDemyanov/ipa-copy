import Foundation

/// Открытая сессия с одним iPhone. Живёт, пока идёт одна операция, и сама закрывается.
/// Все вызовы блокирующие: использовать только с фоновой очереди.
final class DeviceConnection {
    private let api: MobileDeviceAPI
    private let device: CFTypeRef

    private init(api: MobileDeviceAPI, device: CFTypeRef) {
        self.api = api
        self.device = device
    }

    static func api() throws -> MobileDeviceAPI {
        guard let api = MobileDeviceAPI.shared else { throw DeviceError.frameworkMissing }
        return api
    }

    /// Все подключённые устройства. Один iPhone может быть виден и по кабелю, и по Wi‑Fi:
    /// оставляем кабель, он быстрее.
    static func references() throws -> [(id: String, link: Device.Link, ref: CFTypeRef)] {
        let api = try api()
        let list = (api.createDeviceList()?.takeRetainedValue() as? [AnyObject]) ?? []
        var found: [String: (id: String, link: Device.Link, ref: CFTypeRef)] = [:]
        for item in list {
            let ref = item as CFTypeRef
            guard let id = api.copyIdentifier(ref)?.takeRetainedValue() as String? else { continue }
            let link: Device.Link = api.interfaceType(ref) == 1 ? .usb : .wifi
            if let known = found[id], known.link == .usb { continue }
            found[id] = (id, link, ref)
        }
        return found.values.sorted { $0.id < $1.id }
    }

    static func with<T>(_ id: String, _ body: (DeviceConnection) throws -> T) throws -> T {
        guard let item = try references().first(where: { $0.id == id }) else { throw DeviceError.notConnected }
        return try with(item.ref, body)
    }

    static func with<T>(_ ref: CFTypeRef, _ body: (DeviceConnection) throws -> T) throws -> T {
        let api = try api()
        try check(api.connect(ref))
        defer { _ = api.disconnect(ref) }
        guard api.isPaired(ref) != 0 else { throw DeviceError.needsTrust }
        try check(api.validatePairing(ref))
        try check(api.startSession(ref))
        defer { _ = api.stopSession(ref) }
        return try body(DeviceConnection(api: api, device: ref))
    }

    /// Просит iPhone показать «Доверять этому компьютеру?».
    static func requestTrust(_ id: String) throws {
        let api = try api()
        guard let item = try references().first(where: { $0.id == id }) else { throw DeviceError.notConnected }
        try check(api.connect(item.ref))
        defer { _ = api.disconnect(item.ref) }
        if api.isPaired(item.ref) != 0, api.validatePairing(item.ref) == 0 { return }
        try check(api.pair(item.ref))
    }

    /// Имя и модель iOS отдаёт и без доверия.
    static func basicValue(_ ref: CFTypeRef, _ key: String) -> String? {
        guard let api = MobileDeviceAPI.shared, api.connect(ref) == 0 else { return nil }
        defer { _ = api.disconnect(ref) }
        return api.copyValue(ref, nil, key as CFString)?.takeRetainedValue() as? String
    }

    static func check(_ status: Int32) throws {
        if status != 0 { throw DeviceError(status: status) }
    }

    func value(_ key: String, domain: String? = nil) -> Any? {
        api.copyValue(device, domain as CFString?, key as CFString)?.takeRetainedValue()
    }

    func applications(attributes: [String], bundleIDs: [String]? = nil) throws -> [String: [String: Any]] {
        var options: [String: Any] = ["ApplicationType": "User", "ReturnAttributes": attributes]
        if let bundleIDs { options["BundleIDs"] = bundleIDs }
        var result: Unmanaged<CFDictionary>?
        try Self.check(api.lookupApplications(device, options as CFDictionary, &result))
        return (result?.takeRetainedValue() as? [String: [String: Any]]) ?? [:]
    }

    func startService(_ name: String) throws -> DeviceService {
        var service: Unmanaged<CFTypeRef>?
        let status = api.secureStartService(device, name as CFString, nil, &service)
        guard status == 0, let service else {
            if status != 0, case let error = DeviceError(status: status), error != .code(UInt32(bitPattern: status)) { throw error }
            throw DeviceError.service(name)
        }
        return DeviceService(api: api, ref: service.takeRetainedValue())
    }
}

/// Канал к одной службе iPhone: сырые байты и сообщения plist.
final class DeviceService {
    private let api: MobileDeviceAPI
    private let ref: CFTypeRef

    init(api: MobileDeviceAPI, ref: CFTypeRef) {
        self.api = api
        self.ref = ref
    }

    deinit { api.serviceInvalidate(ref) }

    func send(_ data: Data) throws {
        try data.withUnsafeBytes { buffer in
            var sent = 0
            while sent < buffer.count {
                let count = api.serviceSend(ref, buffer.baseAddress! + sent, buffer.count - sent)
                guard count > 0 else { throw DeviceError.connectionLost }
                sent += count
            }
        }
    }

    func receive(_ count: Int) throws -> Data {
        guard count > 0 else { return Data() }
        var data = Data(count: count)
        try data.withUnsafeMutableBytes { buffer in
            var received = 0
            while received < count {
                let part = api.serviceReceive(ref, buffer.baseAddress! + received, count - received)
                guard part > 0 else { throw DeviceError.connectionLost }
                received += part
            }
        }
        return data
    }

    func sendMessage(_ message: [String: Any]) throws {
        guard api.serviceSendMessage(ref, message as CFDictionary, .xmlFormat_v1_0) == 0 else { throw DeviceError.connectionLost }
    }

    func receiveMessage() throws -> [String: Any] {
        var message: Unmanaged<CFPropertyList>?
        guard api.serviceReceiveMessage(ref, &message, nil) == 0, let message else { throw DeviceError.connectionLost }
        return (message.takeRetainedValue() as? [String: Any]) ?? [:]
    }
}
