import SwiftUI

struct BottomBar: View {
    let model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            if let summary = model.summary {
                SummaryBanner(summary: summary) { model.summary = nil }
            }
            HStack(spacing: 16) {
                if model.isTransferring {
                    TransferProgress(current: model.position.current, total: model.position.total, name: model.currentName)
                    Spacer()
                    Button("Остановить") { model.stopTransfer() }.controlSize(.large)
                } else {
                    AccountStatus(email: model.account?.email, onSignIn: { Task { _ = await model.signIn(as: nil) } }, onSignOut: model.signOut)
                    Spacer()
                    TransferButton(model: model)
                }
            }
            .padding(16)
        }
    }
}

private struct TransferButton: View {
    let model: AppModel

    var body: some View {
        let count = model.selected.count
        HStack(spacing: 12) {
            if model.listState == .ready, model.target?.state != .ready {
                Text("Подключите новый iPhone").font(.callout).foregroundStyle(.secondary)
            }
            Button { model.startTransfer() } label: {
                Text(count == 0 ? "Перенести" : "Перенести: \(count)").frame(minWidth: 130)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .disabled(!model.canTransfer)
        }
    }
}

private struct AccountStatus: View {
    let email: String?
    let onSignIn: () -> Void
    let onSignOut: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "person.crop.circle").font(.title2).foregroundStyle(.secondary).accessibilityHidden(true)
            if let email {
                Text(email).lineLimit(1).truncationMode(.middle)
                Button("Выйти", action: onSignOut).buttonStyle(.link)
            } else {
                Text("Вход в Apple ID понадобится при переносе").foregroundStyle(.secondary)
                Button("Войти сейчас", action: onSignIn).buttonStyle(.link)
            }
        }
        .font(.callout)
    }
}

private struct TransferProgress: View {
    let current: Int
    let total: Int
    let name: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Переношу \(current) из \(total): \(name)").lineLimit(1)
            ProgressView(value: Double(max(current - 1, 0)), total: Double(max(total, 1))).frame(maxWidth: 360)
        }
    }
}

private struct SummaryBanner: View {
    let summary: AppModel.Summary
    let onClose: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: summary.failed == 0 ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .font(.title2)
                .foregroundStyle(summary.failed == 0 ? .green : .orange)
            VStack(alignment: .leading, spacing: 3) {
                Text(summary.failed == 0 ? "Готово. Перенесено: \(summary.moved)" : "Перенесено: \(summary.moved). Не удалось: \(summary.failed)")
                    .font(.headline)
                if summary.moved > 0 {
                    Text("Откройте приложения на новом iPhone и войдите в них: данные внутри не переносятся. Старый iPhone не стирайте, пока всё не проверите.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            Button("Закрыть", systemImage: "xmark", action: onClose).labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary)
        }
        .padding(14)
        .background(.quaternary.opacity(0.4))
    }
}
