import SwiftUI

@main
struct IPACopyApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var model = AppModel()

    var body: some Scene {
        Window("IPA Copy", id: "main") {
            ContentView(model: model)
                .frame(minWidth: 720, minHeight: 560)
                .onAppear {
                    delegate.model = model
                    model.start()
                }
        }
        .defaultSize(width: 820, height: 700)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Обновить список") { model.reload() }
                    .keyboardShortcut("r")
                    .disabled(model.isTransferring)
                Button("Показать сохранённые копии") { model.showCopies() }
            }
            CommandGroup(replacing: .help) {
                Link("Справка на GitHub", destination: URL(string: "https://github.com/PavelDemyanov/ipa-copy")!)
            }
        }

        Settings { SettingsView(library: model.library) }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var model: AppModel?

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let model, model.isTransferring else {
            model?.login?.cancel()
            return .terminateNow
        }
        let alert = NSAlert()
        alert.messageText = String(localized: "Остановить перенос?")
        alert.informativeText = String(localized: "Приложения, которые уже перенесены, останутся на новом iPhone.")
        alert.addButton(withTitle: String(localized: "Продолжить перенос"))
        alert.addButton(withTitle: String(localized: "Остановить и выйти"))
        guard alert.runModal() == .alertSecondButtonReturn else { return .terminateCancel }
        model.stopTransfer()
        return .terminateNow
    }
}

extension AppModel {
    func showCopies() {
        try? library.prepare()
        NSWorkspace.shared.open(library.folder)
    }
}
