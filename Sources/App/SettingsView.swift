import SwiftUI

struct SettingsView: View {
    let library: IPALibrary
    @AppStorage(UserDefaults.keepsCopiesKey) private var keepsCopies = true
    @State private var size: Int64 = 0
    @State private var asksToRemove = false

    var body: some View {
        Form {
            Section {
                Toggle("Хранить копии установочных файлов", isOn: $keepsCopies)
                LabeledContent("Занимают на Mac") { Text(size, format: .byteCount(style: .file)) }
                HStack {
                    Button("Показать в Finder") {
                        try? library.prepare()
                        NSWorkspace.shared.open(library.folder)
                    }
                    Button("Удалить копии…", role: .destructive) { asksToRemove = true }.disabled(size == 0)
                }
            } footer: {
                Text("С копией приложение можно поставить снова, даже если Apple перестанет его отдавать. Она работает только с вашим Apple ID.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { size = library.totalSize }
        .confirmationDialog("Удалить все сохранённые копии?", isPresented: $asksToRemove) {
            Button("Удалить", role: .destructive) {
                try? library.removeAll()
                size = library.totalSize
            }
        } message: {
            Text("Приложения на iPhone останутся. Скачать пропавшие из App Store приложения ещё раз может не получиться.")
        }
    }
}
