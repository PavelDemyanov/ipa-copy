import Foundation
import UniformTypeIdentifiers

/// Всё, что программа делает с iPhone. Вызовы блокирующие, поэтому каждый уходит на фоновую очередь.
final class DeviceManager: Sendable {
    private static let attributes = [
        "CFBundleIdentifier", "CFBundleDisplayName", "CFBundleName", "CFBundleShortVersionString",
        "iTunesMetadata", "IsAppClip", "SignerIdentity",
    ]
    private static let staging = "PublicStaging"

    /// Быстрый список «что подключено», без обращения к самим телефонам: его можно спрашивать часто.
    func connected() async -> [String: Device.Link] {
        await background {
            Dictionary(uniqueKeysWithValues: ((try? DeviceConnection.references()) ?? []).map { ($0.id, $0.link) })
        }
    }

    func devices() async -> [Device] {
        await background { ((try? DeviceConnection.references()) ?? []).compactMap(Self.describe) }
    }

    private static func describe(_ item: (id: String, link: Device.Link, ref: CFTypeRef)) -> Device? {
        let product = DeviceConnection.basicValue(item.ref, "ProductType") ?? ""
        // Часы и телевизоры здесь не нужны
        guard product.isEmpty || product.hasPrefix("iPhone") || product.hasPrefix("iPad") || product.hasPrefix("iPod") else { return nil }
        var device = Device(
            id: item.id,
            name: DeviceConnection.basicValue(item.ref, "DeviceName") ?? "iPhone",
            productType: product,
            modelName: modelName(product),
            systemVersion: DeviceConnection.basicValue(item.ref, "ProductVersion") ?? "",
            link: item.link,
            state: .ready
        )
        do { try DeviceConnection.with(item.ref) { _ in } } catch let error as DeviceError {
            switch error {
            case .needsTrust, .trustPending, .trustDenied: device.state = .needsTrust
            case .locked: device.state = .locked
            default: device.state = .unavailable(error.localizedDescription)
            }
        } catch { device.state = .unavailable(error.localizedDescription) }
        return device
    }

    /// Название модели знает сама macOS, свой список вести не нужно.
    static func modelName(_ product: String) -> String {
        // Эту модель macOS пока называет просто «iPhone»
        if product == "iPhone19,4" { return "iPhone Duo" }
        let tag = UTTagClass(rawValue: "com.apple.device-model-code")
        let type = UTType(tag: product, tagClass: tag, conformingTo: nil)
        guard let type, type.isDeclared, let name = type.localizedDescription else { return product }
        return name
    }

    func requestTrust(_ id: String) async throws {
        try await background { try DeviceConnection.requestTrust(id) }
    }

    func apps(on id: String) async throws -> [InstalledApp] {
        try await background {
            try DeviceConnection.with(id) { connection in
                try connection.applications(attributes: Self.attributes).compactMap(Self.app)
            }
        }
    }

    private static func app(_ bundleID: String, _ fields: [String: Any]) -> InstalledApp? {
        if fields["IsAppClip"] as? Bool == true { return nil }
        var app = InstalledApp(
            bundleID: bundleID,
            name: (fields["CFBundleDisplayName"] as? String) ?? (fields["CFBundleName"] as? String) ?? bundleID,
            version: (fields["CFBundleShortVersionString"] as? String) ?? "",
            seller: ""
        )
        // Сборки разработчика и TestFlight из App Store не скачать
        let signer = (fields["SignerIdentity"] as? String) ?? ""
        guard signer == "Apple iPhone OS Application Signing",
              let data = fields["iTunesMetadata"] as? Data,
              let metadata = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return app }
        app.seller = (metadata["artistName"] as? String) ?? ""
        app.storeID = (metadata["itemId"] as? NSNumber)?.int64Value
        app.externalVersionID = (metadata["softwareVersionExternalIdentifier"] as? NSNumber)?.int64Value
        app.storefront = (metadata["storefrontCountryCode"] as? String)?.lowercased()
        let info = metadata["com.apple.iTunesStore.downloadInfo"] as? [String: Any]
        app.appleID = (info?["accountInfo"] as? [String: Any])?["AppleID"] as? String
        return app
    }

    func isInstalled(_ bundleID: String, on id: String) async throws -> Bool {
        try await background {
            try DeviceConnection.with(id) {
                try $0.applications(attributes: ["CFBundleIdentifier"], bundleIDs: [bundleID])[bundleID] != nil
            }
        }
    }

    /// Иконки берём с самого iPhone: у пропавших из App Store приложений их больше негде взять.
    func icons(on id: String, bundleIDs: [String], onIcon: @escaping @Sendable (String, Data) -> Void) async throws {
        let flag = CancelFlag()
        try await withTaskCancellationHandler {
            try await background {
                try DeviceConnection.with(id) { connection in
                    let service = try connection.startService("com.apple.springboardservices")
                    for bundleID in bundleIDs {
                        if flag.isSet { throw CancellationError() }
                        try service.sendMessage(["command": "getIconPNGData", "bundleId": bundleID])
                        if let data = try service.receiveMessage()["pngData"] as? Data { onIcon(bundleID, data) }
                    }
                }
            }
        } onCancel: { flag.set() }
    }

    enum InstallStep: Sendable { case copying(Double), installing(Double) }

    func install(_ package: IPAPackage, on id: String, progress: @escaping @Sendable (InstallStep) -> Void) async throws {
        let flag = CancelFlag()
        try await withTaskCancellationHandler {
            try await background {
                try DeviceConnection.with(id) { connection in
                    let files = AFCClient(try connection.startService("com.apple.afc"))
                    let remote = "\(Self.staging)/\(package.bundleID).ipa"
                    try files.makeDirectory(Self.staging)
                    defer { files.remove(remote) }
                    try files.upload(package.url, to: remote, progress: { progress(.copying($0)) }, isCancelled: { flag.isSet })
                    if flag.isSet { throw CancellationError() }
                    try Self.runInstall(package, remote: remote, connection: connection, progress: progress)
                }
            }
        } onCancel: { flag.set() }
    }

    private static func runInstall(_ package: IPAPackage, remote: String, connection: DeviceConnection,
                                   progress: (InstallStep) -> Void) throws {
        let service = try connection.startService("com.apple.mobile.installation_proxy")
        try service.sendMessage([
            "Command": "Install",
            "PackagePath": remote,
            "ClientOptions": [
                "CFBundleIdentifier": package.bundleID,
                "ApplicationSINF": package.sinf,
                "iTunesMetadata": package.storeMetadata,
            ] as [String: Any],
        ])
        while true {
            let message = try service.receiveMessage()
            if let error = message["Error"] as? String {
                throw DeviceError.install(code: error, details: (message["ErrorDescription"] as? String) ?? "")
            }
            if let percent = message["PercentComplete"] as? Double { progress(.installing(percent / 100)) }
            if message["Status"] as? String == "Complete" { return }
        }
    }

    private func background<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async { continuation.resume(with: Result(catching: work)) }
        }
    }

    private func background<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async { continuation.resume(returning: work()) }
        }
    }
}

final class CancelFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    var isSet: Bool { lock.withLock { value } }
    func set() { lock.withLock { value = true } }
}
