import Foundation
import Observation

/// Один вход в Apple ID: от пустых полей до ответа Apple.
@MainActor @Observable
final class LoginModel: Identifiable {
    enum Phase: Equatable { case credentials, preparing, code(retry: Bool), checking }

    nonisolated let id = UUID()
    /// Apple ID, с которого куплены выбранные приложения.
    let suggestedEmail: String?
    var email: String
    var password = ""
    var code = ""
    var phase: Phase = .credentials
    var errorText: String?

    private let tool: IPATool?
    private var task: Task<Void, Never>?
    private var codeAnswer: CheckedContinuation<String?, Never>?
    private var finish: ((IPATool.Account?) -> Void)?

    /// tool == nil — демонстрация, вход понарошку.
    init(suggestedEmail: String?, tool: IPATool?, finish: @escaping (IPATool.Account?) -> Void) {
        self.suggestedEmail = suggestedEmail
        self.tool = tool
        self.finish = finish
        email = suggestedEmail ?? ""
    }

    var canSubmit: Bool {
        switch phase {
        case .credentials: !email.trimmingCharacters(in: .whitespaces).isEmpty && !password.isEmpty
        case .code: code.filter(\.isNumber).count == 6
        case .preparing, .checking: false
        }
    }

    func submit() {
        guard canSubmit else { return }
        switch phase {
        case .credentials: start()
        case .code: answer(code)
        case .preparing, .checking: break
        }
    }

    func cancel() {
        answer(nil)
        task?.cancel()
        complete(nil)
    }

    private func start() {
        errorText = nil
        code = ""
        phase = .preparing
        let email = email.trimmingCharacters(in: .whitespaces), password = password
        task = Task { [self, tool] in
            guard let tool else {
                try? await Task.sleep(for: .seconds(1.5))
                guard await askCode(retry: false) != nil else { return }
                phase = .checking
                try? await Task.sleep(for: .seconds(1.5))
                complete(IPATool.Account(email: email, name: ""))
                return
            }
            do {
                let account = try await tool.signIn(email: email, password: password) { step in
                    Task { @MainActor in self.show(step) }
                } code: { retry in
                    await self.askCode(retry: retry)
                }
                complete(account)
            } catch is CancellationError {
                return
            } catch {
                fail(error)
            }
        }
    }

    private func show(_ step: IPATool.LoginStep) {
        switch step {
        case .preparing: phase = .preparing
        case .needCode: break // экран с кодом открывает askCode
        case .checking: phase = .checking
        }
    }

    private func askCode(retry: Bool) async -> String? {
        await withCheckedContinuation { continuation in
            guard finish != nil else { continuation.resume(returning: nil); return }
            codeAnswer = continuation
            code = ""
            phase = .code(retry: retry)
        }
    }

    private func answer(_ value: String?) {
        codeAnswer?.resume(returning: value)
        codeAnswer = nil
    }

    private func fail(_ error: Error) {
        guard finish != nil else { return }
        errorText = error.localizedDescription
        phase = .credentials
    }

    private func complete(_ account: IPATool.Account?) {
        password = ""
        finish?(account)
        finish = nil
    }
}
