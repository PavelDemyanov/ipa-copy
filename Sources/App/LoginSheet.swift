import SwiftUI

struct LoginSheet: View {
    @Bindable var login: LoginModel

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            switch login.phase {
            case .credentials: CredentialsStep(login: login)
            case .preparing:
                WaitStep(title: "Вхожу в Apple ID…",
                         note: "Первый вход занимает пару минут: программа загружает всё, что для него нужно.")
            case .code(let retry): CodeStep(login: login, retry: retry)
            case .checking: WaitStep(title: "Проверяю код…", note: nil)
            }
            HStack {
                Spacer()
                Button("Отмена", role: .cancel) { login.cancel() }.keyboardShortcut(.cancelAction)
                if login.phase == .credentials || login.isAskingCode {
                    Button(login.isAskingCode ? "Продолжить" : "Войти") { login.submit() }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                        .disabled(!login.canSubmit)
                }
            }
        }
        .padding(24)
        .frame(width: 440)
    }
}

extension LoginModel {
    var isAskingCode: Bool { if case .code = phase { true } else { false } }
}

private struct CredentialsStep: View {
    @Bindable var login: LoginModel
    @FocusState private var focus: Field?
    private enum Field { case email, password }

    var body: some View {
        StepTitle(symbol: "person.crop.circle.badge.checkmark", title: "Вход в Apple ID") {
            if let email = login.suggestedEmail {
                Text("Приложения куплены с \(email). Войдите в этот Apple ID, чтобы App Store отдал их ещё раз.")
            } else {
                Text("Войдите в Apple ID, с которого куплены приложения.")
            }
        }
        VStack(spacing: 10) {
            TextField("Почта Apple ID", text: $login.email)
                .textContentType(.username)
                .focused($focus, equals: .email)
            SecureField("Пароль", text: $login.password)
                .textContentType(.password)
                .focused($focus, equals: .password)
        }
        .textFieldStyle(.roundedBorder)
        .controlSize(.large)
        .onAppear { focus = login.email.isEmpty ? .email : .password }
        if let error = login.errorText { ErrorText(text: error) }
        Label("Пароль уходит только на серверы Apple и хранится в Связке ключей этого Mac. Кнопка «Выйти» его удаляет.", systemImage: "lock.fill")
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct CodeStep: View {
    @Bindable var login: LoginModel
    let retry: Bool
    @FocusState private var isFocused: Bool

    var body: some View {
        StepTitle(symbol: "lock.iphone", title: "Введите код от Apple") {
            Text("Он появится на ваших устройствах Apple: сначала нажмите там «Разрешить».")
        }
        TextField("000000", text: $login.code)
            .font(.system(size: 30, weight: .medium, design: .monospaced))
            .multilineTextAlignment(.center)
            .textFieldStyle(.roundedBorder)
            .textContentType(.oneTimeCode)
            .focused($isFocused)
            .onAppear { isFocused = true }
            .onChange(of: login.code) { _, value in
                let digits = String(value.filter(\.isNumber).prefix(6))
                if digits != value { login.code = digits }
            }
        if retry { ErrorText(text: String(localized: "Код не подошёл. Введите новый.")) }
        // Apple просит код, даже если пароль неверный, поэтому подсказать это можем только мы
        Text("Код не приходит? Возможно, Apple ID или пароль введены с ошибкой: нажмите «Отмена» и войдите заново. Код можно получить и вручную: Настройки → ваше имя → «Вход и безопасность».")
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct WaitStep: View {
    let title: LocalizedStringKey
    let note: LocalizedStringKey?

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ProgressView().controlSize(.small).padding(.top, 2)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline)
                if let note {
                    Text(note).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 90, alignment: .leading)
    }
}

private struct StepTitle<Note: View>: View {
    let symbol: String
    let title: LocalizedStringKey
    @ViewBuilder let note: Note

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol).font(.system(size: 30)).foregroundStyle(.tint).frame(width: 38).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.title3.bold())
                note.font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct ErrorText: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .font(.callout)
            .foregroundStyle(.orange)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
    }
}
