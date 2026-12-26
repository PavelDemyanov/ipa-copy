import AppKit
import Observation

@MainActor @Observable
final class AppModel {
    enum ListState: Equatable { case empty, loading, ready, failed(String) }

    struct Summary: Equatable { var moved: Int; var failed: Int }

    private(set) var devices: [Device] = []
    private(set) var searchedDevices = false
    private(set) var sourceID: String?
    private(set) var targetID: String?
    private(set) var listState: ListState = .empty
    private(set) var sections = AppSections()
    private(set) var account: IPATool.Account?
    private(set) var trustMessage: [String: String] = [:]
    private(set) var isTransferring = false
    private(set) var position = (current: 0, total: 0)
    private(set) var currentName = ""
    var summary: Summary?
    var login: LoginModel?
    var alertText: String?

    @ObservationIgnored let isDemo: Bool
    @ObservationIgnored private let manager = DeviceManager()
    @ObservationIgnored private let tool = IPATool.bundled()
    @ObservationIgnored let library = IPALibrary.standard
    @ObservationIgnored private var monitor: Task<Void, Never>?
    @ObservationIgnored private var loading: Task<Void, Never>?
    @ObservationIgnored private var transfer: Task<Void, Never>?
    @ObservationIgnored private var trusting: Set<String> = []
    /// Человек сам выбрал, откуда и куда. Пока оба телефона на месте, выбор не меняем.
    @ObservationIgnored private var isChosenByHand = false
    @ObservationIgnored private var listedSourceID: String?
    @ObservationIgnored private var ages: [String: Double] = [:]

    init(isDemo: Bool = CommandLine.arguments.contains("--demo")) { self.isDemo = isDemo }

    var source: Device? { devices.first { $0.id == sourceID } }
    var target: Device? { devices.first { $0.id == targetID } }
    var selected: [AppItem] { sections.transferable.filter { $0.isSelected && $0.job != .done } }
    var canTransfer: Bool { !isTransferring && !selected.isEmpty && source != nil && target?.state == .ready }

    // MARK: - Устройства

    func start() {
        guard monitor == nil else { return }
        if isDemo { loadDemo(); return }
        monitor = Task { [weak self] in
            var known: [String: Device.Link] = [:]
            while !Task.isCancelled {
                guard let self else { return }
                if !self.isTransferring {
                    let now = await self.manager.connected()
                    // Подробно опрашиваем телефоны, только когда что-то изменилось или кто-то ещё не готов
                    if now != known || !self.searchedDevices || self.devices.contains(where: { $0.state != .ready }) {
                        known = now
                        await self.continueTrust()
                        self.update(await self.manager.devices())
                    }
                }
                try? await Task.sleep(for: .seconds(2))
            }
        }
        Task { account = await tool.currentAccount() }
    }

    private func update(_ found: [Device]) {
        guard !isTransferring else { return }
        let sourceBefore = source?.state, targetBefore = target?.state
        devices = found
        searchedDevices = true

        // Модель запоминаем: телефон на Wi‑Fi отвечает не с первого раза, и тогда она пустая
        for device in found { if let age = Self.age(device) { ages[device.id] = age } }
        let pair = isChosenByHand ? DevicePair(source: sourceID, target: targetID) : nil
        let (newSource, newTarget) = Self.choosePair(found.map(\.id), ages: ages, chosen: pair)
        let changed = newSource != sourceID || newTarget != targetID
        sourceID = newSource
        targetID = newTarget
        if changed || source?.state != sourceBefore || target?.state != targetBefore { reload() }
    }

    /// «iPhone18,2» → 18.02: номер модели растёт с каждым поколением.
    private static func age(_ device: Device) -> Double? {
        let numbers = device.productType.drop { !$0.isNumber }.split(separator: ",").compactMap { Double($0) }
        guard let major = numbers.first else { return nil }
        return major + (numbers.dropFirst().first ?? 0) / 100
    }

    struct DevicePair { var source: String?; var target: String? }

    /// Более старая модель — откуда, более новая — куда. Если человек выбрал сам, его выбор сохраняем, пока телефон на месте.
    static func choosePair(_ ids: [String], ages: [String: Double], chosen: DevicePair?) -> (String?, String?) {
        // Телефон с ещё неизвестной моделью считаем новым: так он не окажется источником по ошибке
        let ordered = ids.sorted { (ages[$0] ?? .infinity, $0) < (ages[$1] ?? .infinity, $1) }
        let source = chosen?.source.flatMap { ids.contains($0) ? $0 : nil }
        let target = chosen?.target.flatMap { ids.contains($0) ? $0 : nil }
        switch (source, target) {
        case (let source?, let target?): return (source, target)
        case (let source?, nil): return (source, ordered.last { $0 != source })
        case (nil, let target?): return (ordered.first { $0 != target }, target)
        case (nil, nil): return (ordered.first, ordered.dropFirst().last)
        }
    }

    func choose(source id: String) {
        guard !isTransferring, id != sourceID else { return }
        if id == targetID { targetID = sourceID }
        sourceID = id
        isChosenByHand = true
        reload()
    }

    func choose(target id: String) {
        guard !isTransferring, id != targetID else { return }
        if id == sourceID { sourceID = targetID }
        targetID = id
        isChosenByHand = true
        reload()
    }

    func swapDevices() {
        guard !isTransferring else { return }
        (sourceID, targetID) = (targetID, sourceID)
        isChosenByHand = true
        reload()
    }

    func trust(_ id: String) {
        trusting.insert(id)
        Task { await continueTrust() }
    }

    /// Пока человек не нажал «Доверять» на телефоне, запрос нужно повторять: так устроен протокол.
    private func continueTrust() async {
        for id in trusting {
            do {
                try await manager.requestTrust(id)
                trusting.remove(id)
                trustMessage[id] = nil
            } catch {
                trustMessage[id] = error.localizedDescription
                if let error = error as? DeviceError, error == .trustDenied || error == .trustNeedsUSB || error == .notConnected { trusting.remove(id) }
            }
        }
    }

    // MARK: - Список приложений

    func reload() {
        guard !isTransferring else { return }
        loading?.cancel()
        summary = nil
        guard !isDemo else { loadDemo(); return }
        guard let source, source.state == .ready else { listState = .empty; sections = AppSections(); return }
        let targetID = target?.state == .ready ? target?.id : nil
        // Связь по Wi‑Fi иногда пропадает на секунду: тот же список не прячем и галочки не сбрасываем
        let previous = listedSourceID == source.id ? sections.transferable : []
        if previous.isEmpty { listState = .loading }
        loading = Task { [manager] in
            do {
                async let oldApps = manager.apps(on: source.id)
                async let newApps = targetID == nil ? [] : manager.apps(on: targetID!)
                let (old, new) = try await (oldApps, newApps)
                var there = Set(new.map(\.bundleID))
                #if DEBUG
                // Проверка переноса на приложении, которое уже стоит: -treatAsMissing com.example.app
                if let id = UserDefaults.standard.string(forKey: "treatAsMissing") { there.remove(id) }
                #endif
                let left = old.filter { !there.contains($0.bundleID) }
                let availability = await StoreLookup.availability(of: left)
                try Task.checkCancellation()
                var fresh = Self.sort(left, availability: availability)
                fresh.alreadyThere = old.count - left.count
                let before = Dictionary(uniqueKeysWithValues: previous.map { ($0.id, $0) })
                for item in fresh.transferable {
                    guard let old = before[item.id] else { continue }
                    item.isSelected = old.isSelected
                    item.icon = old.icon
                }
                sections = fresh
                listedSourceID = source.id
                listState = .ready
                await loadIcons(from: source.id)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                listState = .failed(error.localizedDescription)
            }
        }
    }

    static func sort(_ apps: [InstalledApp], availability: [String: StoreAvailability]) -> AppSections {
        var result = AppSections()
        for app in apps.sorted(by: { $0.name.localizedStandardCompare($1.name) == .orderedAscending }) {
            guard app.isFromAppStore else { result.unsupported.append(AppItem(app)); continue }
            switch availability[app.bundleID] ?? .unknown {
            case .missing: result.gone.append(AppItem(app, isSelected: true))
            case .available: result.available.append(AppItem(app))
            case .unknown: result.unknown.append(AppItem(app))
            }
        }
        return result
    }

    private func loadIcons(from id: String) async {
        let items = Dictionary(uniqueKeysWithValues: (sections.transferable + sections.unsupported).map { ($0.id, $0) })
        // Без иконки список работает, поэтому ошибка здесь не важна
        try? await manager.icons(on: id, bundleIDs: Array(items.keys)) { bundleID, data in
            Task { @MainActor in items[bundleID]?.icon = NSImage(data: data) }
        }
    }

    // MARK: - Учётная запись

    /// Показывает окно входа и ждёт, чем оно закончится.
    func signIn(as email: String?) async -> IPATool.Account? {
        let result = await withCheckedContinuation { continuation in
            login = LoginModel(suggestedEmail: email, tool: isDemo ? nil : tool) { continuation.resume(returning: $0) }
        }
        login = nil
        if let result { account = result }
        return result
    }

    func signOut() {
        guard !isTransferring else { return }
        Task {
            if !isDemo {
                do { try await tool.signOut() } catch { alertText = error.localizedDescription; return }
            }
            account = nil
        }
    }

    // MARK: - Перенос

    func startTransfer() {
        guard canTransfer, let target else { return }
        let items = selected
        summary = nil
        isTransferring = true
        items.forEach { $0.job = .waiting }
        position = (0, items.count)
        transfer = Task {
            let activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: "Перенос приложений")
            await run(items, to: target)
            ProcessInfo.processInfo.endActivity(activity)
            for item in items where item.job == .waiting || item.job.isRunning { item.job = .idle }
            let moved = items.count { $0.job == .done }
            let failed = items.count { if case .failed = $0.job { true } else { false } }
            if moved + failed > 0 { summary = Summary(moved: moved, failed: failed) }
            for item in items where item.job == .done { item.isSelected = false }
            isTransferring = false
        }
    }

    func stopTransfer() {
        login?.cancel()
        transfer?.cancel()
    }

    private func run(_ items: [AppItem], to device: Device) async {
        // Сначала приложения того Apple ID, под которым уже вошли: так меньше входов
        let current = account?.email.lowercased()
        let groups = Dictionary(grouping: items) { $0.app.appleID?.lowercased() ?? current ?? "" }
            .sorted { ($0.key == current ? 0 : 1, $0.key) < ($1.key == current ? 0 : 1, $1.key) }
        for (email, group) in groups {
            var session = Session(email: email.isEmpty ? nil : group.first?.app.appleID ?? email)
            for item in group {
                if Task.isCancelled { return }
                position.current += 1
                currentName = item.app.name
                do {
                    try await move(item, to: device, session: &session)
                    item.job = .done
                } catch is CancellationError {
                    return
                } catch {
                    if Task.isCancelled { return }
                    item.job = .failed(error.localizedDescription)
                }
            }
        }
    }

    /// Состояние входа для приложений одного Apple ID.
    private struct Session {
        let email: String?
        /// Человек уже вошёл именно для этой группы. Адрес в ответе Apple может отличаться от адреса покупки.
        var confirmed = false
        var declined = false
    }

    private func move(_ item: AppItem, to device: Device, session: inout Session) async throws {
        if isDemo { try await demoMove(item); return }
        let app = item.app
        let package = try await package(for: item, device: device, session: &session)
        item.job = .copying(0)
        try await manager.install(package, on: device.id) { step in
            Task { @MainActor in
                guard item.job.isRunning else { return }
                switch step {
                case .copying(let value): item.job = .copying(value)
                case .installing(let value): item.job = .installing(value)
                }
            }
        }
        guard try await manager.isInstalled(app.bundleID, on: device.id) else {
            throw DeviceError.install(code: "NotFoundAfterInstall", details: "")
        }
        if !UserDefaults.standard.keepsCopies { try? FileManager.default.removeItem(at: package.url) }
    }

    /// Берёт сохранённую копию, а если её нет — скачивает.
    private func package(for item: AppItem, device: Device, session: inout Session) async throws -> IPAPackage {
        let app = item.app
        if let saved = library.savedCopy(of: app) {
            item.job = .checking
            if let package = try? IPAPackage(url: saved, expectedBundleID: app.bundleID), (try? await package.verify()) != nil { return package }
            try? FileManager.default.removeItem(at: saved)
        }

        try library.prepare()
        let final = library.location(for: app)
        // Пока файл не проверен, он лежит под чужим именем и готовой копией не считается
        let draft = library.folder.appending(path: ".\(UUID().uuidString).download")
        defer { removeDrafts(draft) }

        try await ensureAccount(&session)
        do {
            try await download(item, device: device, to: draft)
        } catch let error as IPATool.Failure where [.notSignedIn, .sessionExpired, .codeRequired].contains(error) {
            session.confirmed = false
            account = nil
            try await ensureAccount(&session)
            try await download(item, device: device, to: draft)
        }
        item.job = .checking
        let package = try IPAPackage(url: draft, expectedBundleID: app.bundleID)
        try await package.verify()
        try? FileManager.default.removeItem(at: final)
        try FileManager.default.moveItem(at: draft, to: final)
        return try IPAPackage(url: final, expectedBundleID: app.bundleID)
    }

    private func download(_ item: AppItem, device: Device, to draft: URL) async throws {
        guard let storeID = item.app.storeID else { throw IPATool.Failure.notOwned }
        item.job = .downloading(nil)
        let platform = device.productType.hasPrefix("iPad") ? "ipad" : "iphone"
        let progress: @Sendable (Double) -> Void = { value in
            Task { @MainActor in if case .downloading = item.job { item.job = .downloading(value) } }
        }
        do {
            try await tool.download(storeID: storeID, externalVersionID: nil, platform: platform, to: draft, progress: progress)
        } catch IPATool.Failure.unavailable(let message) {
            // Последнюю версию Apple не отдала — просим ровно ту, что стоит на старом iPhone
            guard let version = item.app.externalVersionID else { throw IPATool.Failure.unavailable(message) }
            removeDrafts(draft)
            try await tool.download(storeID: storeID, externalVersionID: version, platform: platform, to: draft, progress: progress)
        }
    }

    private func ensureAccount(_ session: inout Session) async throws {
        if session.confirmed, account != nil { return }
        if session.declined { throw IPATool.Failure.notSignedIn }
        if let account, session.email == nil || account.email.lowercased() == session.email?.lowercased() {
            session.confirmed = true
            return
        }
        guard await signIn(as: session.email) != nil else {
            session.declined = true
            throw IPATool.Failure.notSignedIn
        }
        session.confirmed = true
    }

    /// ipatool держит рядом с файлом свои временные части.
    private func removeDrafts(_ draft: URL) {
        let name = draft.lastPathComponent
        let items = (try? FileManager.default.contentsOfDirectory(at: library.folder, includingPropertiesForKeys: nil)) ?? []
        for item in items where item.lastPathComponent.hasPrefix(name) { try? FileManager.default.removeItem(at: item) }
    }

    // MARK: - Демонстрация

    private func loadDemo() {
        devices = Demo.devices
        searchedDevices = true
        sourceID = sourceID ?? devices[0].id
        targetID = targetID ?? devices[1].id
        account = IPATool.Account(email: Demo.email, name: "")
        sections = Self.sort(Demo.apps, availability: Demo.availability)
        sections.alreadyThere = 118
        for item in sections.transferable + sections.unsupported { item.icon = Demo.icon(for: item.app) }
        listState = .ready
    }

    private func demoMove(_ item: AppItem) async throws {
        for step in 1...8 { item.job = .downloading(Double(step) / 8); try await Task.sleep(for: .milliseconds(180)) }
        for step in 1...4 { item.job = .installing(Double(step) / 4); try await Task.sleep(for: .milliseconds(180)) }
    }
}

extension UserDefaults {
    static let keepsCopiesKey = "keepsCopies"
    var keepsCopies: Bool { object(forKey: Self.keepsCopiesKey) as? Bool ?? true }
}
