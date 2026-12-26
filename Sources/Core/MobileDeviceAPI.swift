import Foundation

/// Обёртка над системным MobileDevice.framework: тем же, через который с iPhone работает Finder.
/// Он есть на каждом Mac, поэтому Xcode и сторонние утилиты пользователю не нужны.
/// Фреймворк приватный: загружается на лету, а отсутствие функции — обычная ошибка, а не падение.
final class MobileDeviceAPI: @unchecked Sendable {
    typealias DeviceRef = CFTypeRef
    typealias ServiceRef = CFTypeRef

    static let shared = MobileDeviceAPI()

    let createDeviceList: @convention(c) () -> Unmanaged<CFArray>?
    let connect: @convention(c) (DeviceRef) -> Int32
    let disconnect: @convention(c) (DeviceRef) -> Int32
    let isPaired: @convention(c) (DeviceRef) -> Int32
    let pair: @convention(c) (DeviceRef) -> Int32
    let validatePairing: @convention(c) (DeviceRef) -> Int32
    let startSession: @convention(c) (DeviceRef) -> Int32
    let stopSession: @convention(c) (DeviceRef) -> Int32
    let copyValue: @convention(c) (DeviceRef, CFString?, CFString?) -> Unmanaged<CFTypeRef>?
    let copyIdentifier: @convention(c) (DeviceRef) -> Unmanaged<CFString>?
    let interfaceType: @convention(c) (DeviceRef) -> Int32
    let lookupApplications: @convention(c) (DeviceRef, CFDictionary?, UnsafeMutablePointer<Unmanaged<CFDictionary>?>) -> Int32
    let secureStartService: @convention(c) (DeviceRef, CFString, CFDictionary?, UnsafeMutablePointer<Unmanaged<CFTypeRef>?>) -> Int32
    let serviceSend: @convention(c) (ServiceRef, UnsafeRawPointer, Int) -> Int
    let serviceReceive: @convention(c) (ServiceRef, UnsafeMutableRawPointer, Int) -> Int
    let serviceSendMessage: @convention(c) (ServiceRef, CFPropertyList, CFPropertyListFormat) -> Int32
    let serviceReceiveMessage: @convention(c) (ServiceRef, UnsafeMutablePointer<Unmanaged<CFPropertyList>?>, UnsafeMutablePointer<CFPropertyListFormat>?) -> Int32
    let serviceInvalidate: @convention(c) (ServiceRef) -> Void

    private init?() {
        let path = "/System/Library/PrivateFrameworks/MobileDevice.framework/MobileDevice"
        guard let handle = dlopen(path, RTLD_NOW) else { return nil }

        func load<T>(_ name: String, as type: T.Type) -> T? {
            guard let symbol = dlsym(handle, name) else { return nil }
            return unsafeBitCast(symbol, to: type)
        }

        typealias Plain = @convention(c) (DeviceRef) -> Int32
        guard
            let createDeviceList = load("AMDCreateDeviceList", as: (@convention(c) () -> Unmanaged<CFArray>?).self),
            let connect = load("AMDeviceConnect", as: Plain.self),
            let disconnect = load("AMDeviceDisconnect", as: Plain.self),
            let isPaired = load("AMDeviceIsPaired", as: Plain.self),
            let pair = load("AMDevicePair", as: Plain.self),
            let validatePairing = load("AMDeviceValidatePairing", as: Plain.self),
            let startSession = load("AMDeviceStartSession", as: Plain.self),
            let stopSession = load("AMDeviceStopSession", as: Plain.self),
            let copyValue = load("AMDeviceCopyValue", as: (@convention(c) (DeviceRef, CFString?, CFString?) -> Unmanaged<CFTypeRef>?).self),
            let copyIdentifier = load("AMDeviceCopyDeviceIdentifier", as: (@convention(c) (DeviceRef) -> Unmanaged<CFString>?).self),
            let interfaceType = load("AMDeviceGetInterfaceType", as: Plain.self),
            let lookupApplications = load("AMDeviceLookupApplications", as: (@convention(c) (DeviceRef, CFDictionary?, UnsafeMutablePointer<Unmanaged<CFDictionary>?>) -> Int32).self),
            let secureStartService = load("AMDeviceSecureStartService", as: (@convention(c) (DeviceRef, CFString, CFDictionary?, UnsafeMutablePointer<Unmanaged<CFTypeRef>?>) -> Int32).self),
            let serviceSend = load("AMDServiceConnectionSend", as: (@convention(c) (ServiceRef, UnsafeRawPointer, Int) -> Int).self),
            let serviceReceive = load("AMDServiceConnectionReceive", as: (@convention(c) (ServiceRef, UnsafeMutableRawPointer, Int) -> Int).self),
            let serviceSendMessage = load("AMDServiceConnectionSendMessage", as: (@convention(c) (ServiceRef, CFPropertyList, CFPropertyListFormat) -> Int32).self),
            let serviceReceiveMessage = load("AMDServiceConnectionReceiveMessage", as: (@convention(c) (ServiceRef, UnsafeMutablePointer<Unmanaged<CFPropertyList>?>, UnsafeMutablePointer<CFPropertyListFormat>?) -> Int32).self),
            let serviceInvalidate = load("AMDServiceConnectionInvalidate", as: (@convention(c) (ServiceRef) -> Void).self)
        else { return nil }

        self.createDeviceList = createDeviceList
        self.connect = connect
        self.disconnect = disconnect
        self.isPaired = isPaired
        self.pair = pair
        self.validatePairing = validatePairing
        self.startSession = startSession
        self.stopSession = stopSession
        self.copyValue = copyValue
        self.copyIdentifier = copyIdentifier
        self.interfaceType = interfaceType
        self.lookupApplications = lookupApplications
        self.secureStartService = secureStartService
        self.serviceSend = serviceSend
        self.serviceReceive = serviceReceive
        self.serviceSendMessage = serviceSendMessage
        self.serviceReceiveMessage = serviceReceiveMessage
        self.serviceInvalidate = serviceInvalidate
    }
}
