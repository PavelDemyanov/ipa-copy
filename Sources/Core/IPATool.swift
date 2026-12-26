import Foundation

/// Вход в App Store и скачивание. Сам протокол Apple реализует открытая программа ipatool (MIT),
/// она лежит внутри приложения. Здесь — только разговор с ней.
///
/// Пароль и код передаются через псевдотерминал, как если бы их набрал человек:
/// в аргументах запуска их увидела бы любая программа через список процессов.
actor IPATool {
    struct Account: Equatable, Sendable {
        let email: String
        let name: String
    }

    enum Failure: LocalizedError, Equatable {
        case notSignedIn
        case wrongPassword
        case wrongCode
        case codeRequired
        case sessionExpired
        case notOwned
        case unavailable(String)
        case network
        case other(String)

        var errorDescription: String? {
            switch self {
            case .notSignedIn: return String(localized: "Нужно войти в Apple ID.")
            case .wrongPassword: return String(localized: "Apple не приняла Apple ID или пароль. Проверьте их и попробуйте ещё раз.")
            case .wrongCode: return String(localized: "Apple не приняла код или пароль. Проверьте их и войдите заново.")
            case .codeRequired: return String(localized: "Apple просит подтвердить вход кодом. Войдите ещё раз.")
            case .sessionExpired: return String(localized: "Вход в Apple ID устарел. Войдите ещё раз.")
            case .notOwned: return String(localized: "Этого приложения нет в покупках вашего Apple ID.")
            case .unavailable(let message): return String(localized: "Apple не отдаёт это приложение: \(message)")
            case .network: return String(localized: "Нет связи с серверами Apple. Проверьте интернет и повторите.")
            case .other(let message): return String(localized: "Ошибка App Store: \(message)")
            }
        }
    }

    enum LoginStep: Sendable { case preparing, needCode(retry: Bool), checking }

    private let executable: URL

    init(executable: URL) { self.executable = executable }

    static func bundled() -> IPATool {
        IPATool(executable: Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/ipatool"))
    }

    // MARK: - Учётная запись

    func currentAccount() async -> Account? {
        guard let answer = try? await run(["auth", "info"], interactive: false) else { return nil }
        return Self.account(answer)
    }

    func signOut() async throws { _ = try await run(["auth", "revoke"], interactive: false) }

    func signIn(email: String, password: String, onStep: @escaping @Sendable (LoginStep) -> Void,
                code: @escaping @Sendable (_ retry: Bool) async -> String?) async throws -> Account {
        onStep(.preparing)
        let codeAsked = CancelFlag()
        let answer: [String: Any]
        do {
            answer = try await run(["auth", "login", "--email", email], interactive: true, onPrompt: { prompt in
                switch prompt {
                case .password: return password + "\r"
                case .code(let retry):
                    codeAsked.set()
                    onStep(.needCode(retry: retry))
                    guard let value = await code(retry) else { return nil }
                    onStep(.checking)
                    return value.filter(\.isNumber) + "\n"
                }
            })
        } catch Failure.wrongPassword where codeAsked.isSet {
            // Apple просит код и при неверном пароле, поэтому причину назвать точно нельзя
            throw Failure.wrongCode
        }
        guard let account = Self.account(answer) else { throw Failure.other("auth login") }
        return account
    }

    private static func account(_ answer: [String: Any]) -> Account? {
        guard let email = answer["email"] as? String, !email.isEmpty else { return nil }
        return Account(email: email, name: (answer["name"] as? String) ?? "")
    }

    // MARK: - Скачивание

    func download(storeID: Int64, externalVersionID: Int64?, platform: String, to destination: URL,
                  progress: @escaping @Sendable (Double) -> Void) async throws {
        var arguments = ["download", "--app-id", String(storeID), "--platform", platform, "--output", destination.path]
        if let externalVersionID { arguments += ["--external-version-id", String(externalVersionID)] }
        _ = try await run(arguments, interactive: true, onOutput: { text in
            if let value = Self.percent(in: text) { progress(value) }
        })
    }

    /// Полоса загрузки ipatool печатает «downloading  42% …», отдельного формата для программ у неё нет.
    static func percent(in text: String) -> Double? {
        guard let range = text.range(of: #"(\d{1,3})%"#, options: [.regularExpression, .backwards]),
              let value = Double(text[range].dropLast()), value <= 100 else { return nil }
        return value / 100
    }

    // MARK: - Запуск

    enum Prompt: Sendable { case password, code(retry: Bool) }

    private func run(_ arguments: [String], interactive: Bool,
                     onOutput: (@Sendable (String) -> Void)? = nil,
                     onPrompt: (@Sendable (Prompt) async -> String?)? = nil) async throws -> [String: Any] {
        let session = try ToolSession(executable: executable,
                                      arguments: arguments + ["--format", "json"] + (interactive ? [] : ["--non-interactive"]))
        return try await withTaskCancellationHandler {
            var last: [String: Any] = [:]
            var failure: String?
            for await event in session.events {
                switch event {
                case .output(let text):
                    onOutput?(text)
                    for line in text.split(whereSeparator: { $0 == "\n" || $0 == "\r" }) {
                        // Полоса загрузки и ответ могут прийти одной строкой
                        guard let start = line.firstIndex(of: "{"),
                              let json = try? JSONSerialization.jsonObject(with: Data(line[start...].utf8)) as? [String: Any] else { continue }
                        if let error = json["error"] as? String { failure = error } else { last = json }
                    }
                case .prompt(let prompt):
                    guard let onPrompt, let answer = await onPrompt(prompt) else {
                        session.terminate()
                        throw CancellationError()
                    }
                    session.write(answer)
                }
            }
            try Task.checkCancellation()
            if let failure { throw Self.failure(failure) }
            guard session.exitCode == 0 else { throw Failure.other("exit \(session.exitCode)") }
            return last
        } onCancel: { session.terminate() }
    }

    static func failure(_ text: String) -> Failure {
        let message = text.lowercased()
        func has(_ parts: String...) -> Bool { parts.contains { message.contains($0) } }
        if has("invalid credentials") { return .wrongPassword }
        if has("invalid or expired 2fa") { return .wrongCode }
        if has("auth code is required") { return .codeRequired }
        if has("password token is expired") { return .sessionExpired }
        if has("license is required") { return .notOwned }
        if has("could not be found in the keyring", "item not found", "failed to get account", "not signed in") { return .notSignedIn }
        if has("no such host", "connection refused", "i/o timeout", "network is unreachable", "timeout exceeded", "connection reset") { return .network }
        if let range = text.range(of: "received error: ") { return .unavailable(String(text[range.upperBound...])) }
        return .other(text)
    }
}

/// Один запуск ipatool: ввод — псевдотерминал, вывод — обычные каналы.
private final class ToolSession: @unchecked Sendable {
    enum Event: Sendable { case output(String), prompt(IPATool.Prompt) }

    let events: AsyncStream<Event>
    private let process = Process()
    private let master: FileHandle
    private(set) var exitCode: Int32 = -1

    init(executable: URL, arguments: [String]) throws {
        var masterFD: Int32 = 0, slaveFD: Int32 = 0
        guard openpty(&masterFD, &slaveFD, nil, nil, nil) == 0 else { throw IPATool.Failure.other("openpty") }
        // Без эха: набранное не должно вернуться к нам в вывод
        var settings = termios()
        tcgetattr(slaveFD, &settings)
        settings.c_lflag &= ~tcflag_t(ECHO)
        tcsetattr(slaveFD, TCSANOW, &settings)
        master = FileHandle(fileDescriptor: masterFD, closeOnDealloc: true)
        let slave = FileHandle(fileDescriptor: slaveFD, closeOnDealloc: true)

        let output = Pipe(), errors = Pipe()
        process.executableURL = executable
        process.arguments = arguments
        process.standardInput = slave
        process.standardOutput = output
        process.standardError = errors

        let (stream, continuation) = AsyncStream.makeStream(of: Event.self)
        events = stream
        let done = DispatchGroup()
        let queue = DispatchQueue(label: "ipatool.output")
        var pendingOutput = Data(), pendingError = ""

        done.enter()
        output.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            // Снимаем обработчик сразу: на конце файла система зовёт его снова и снова
            if data.isEmpty { handle.readabilityHandler = nil }
            queue.async {
                guard !data.isEmpty else {
                    if !pendingOutput.isEmpty { continuation.yield(.output(String(decoding: pendingOutput, as: UTF8.self))) }
                    pendingOutput = Data()
                    done.leave()
                    return
                }
                pendingOutput.append(data)
                // Отдаём только целые строки: ответ JSON может прийти по частям
                if let end = pendingOutput.lastIndex(where: { $0 == 10 || $0 == 13 }) {
                    continuation.yield(.output(String(decoding: pendingOutput[...end], as: UTF8.self)))
                    pendingOutput = Data(pendingOutput[(end + 1)...])
                }
            }
        }
        done.enter()
        errors.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil }
            queue.async {
                guard !data.isEmpty else { done.leave(); return }
                pendingError += String(decoding: data, as: UTF8.self)
                if pendingError.hasSuffix("enter password: ") { continuation.yield(.prompt(.password)); pendingError = "" }
                else if pendingError.hasSuffix("invalid 2FA code, please try again: ") { continuation.yield(.prompt(.code(retry: true))); pendingError = "" }
                else if pendingError.hasSuffix("enter 2FA code: ") { continuation.yield(.prompt(.code(retry: false))); pendingError = "" }
            }
        }
        done.enter()
        process.terminationHandler = { [weak self] process in
            self?.exitCode = process.terminationStatus
            done.leave()
        }
        do { try process.run() } catch {
            output.fileHandleForReading.readabilityHandler = nil
            errors.fileHandleForReading.readabilityHandler = nil
            continuation.finish()
            throw error
        }
        try? slave.close()
        // Ответ разбираем только когда дочитан весь вывод и процесс завершён
        done.notify(queue: queue) { continuation.finish() }
    }

    func write(_ text: String) { try? master.write(contentsOf: Data(text.utf8)) }
    func terminate() { if process.isRunning { process.terminate() } }
}
