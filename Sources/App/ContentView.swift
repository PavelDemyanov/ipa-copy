import SwiftUI

struct ContentView: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            DeviceBar(model: model)
            Divider()
            MainArea(model: model)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            BottomBar(model: model)
        }
        .sheet(item: $model.login) { login in
            LoginSheet(login: login)
                .interactiveDismissDisabled()
        }
        .alert("Не получилось", isPresented: Binding(get: { model.alertText != nil }, set: { if !$0 { model.alertText = nil } })) {
            Button("Понятно") {}
        } message: {
            Text(model.alertText ?? "")
        }
    }
}

/// Середина окна: либо подсказка, что сделать, либо список.
private struct MainArea: View {
    let model: AppModel

    var body: some View {
        switch model.listState {
        case .loading:
            VStack(spacing: 12) {
                ProgressView()
                Text("Смотрю, что установлено на iPhone…").foregroundStyle(.secondary)
            }
        case .failed(let text):
            ContentUnavailableView {
                Label("Не удалось прочитать список", systemImage: "exclamationmark.triangle")
            } description: {
                Text(text)
            } actions: {
                Button("Повторить") { model.reload() }
            }
        case .empty:
            ConnectHint(searched: model.searchedDevices)
        case .ready where model.sections.isEmpty:
            ContentUnavailableView("Всё уже на новом iPhone", systemImage: "checkmark.circle",
                                   description: Text("На старом iPhone нет приложений, которых не хватает на новом."))
        case .ready:
            AppList(model: model)
        }
    }
}

private struct ConnectHint: View {
    let searched: Bool

    var body: some View {
        if searched {
            VStack(spacing: 22) {
                Image(systemName: "cable.connector")
                    .font(.system(size: 42))
                    .foregroundStyle(.tint)
                Text("Подключите оба iPhone").font(.title2.bold())
                VStack(alignment: .leading, spacing: 12) {
                    HintRow(number: 1, text: "Подключите старый и новый iPhone к Mac кабелем.")
                    HintRow(number: 2, text: "Разблокируйте их и нажмите «Доверять», если iPhone спросит.")
                    HintRow(number: 3, text: "Программа сама найдёт приложения, которых нет на новом iPhone.")
                }
            }
            .padding(32)
        } else {
            ProgressView()
        }
    }
}

private struct HintRow: View {
    let number: Int
    let text: LocalizedStringKey

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(number, format: .number)
                .font(.callout.bold())
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(.tint, in: .circle)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: 420, alignment: .leading)
    }
}
