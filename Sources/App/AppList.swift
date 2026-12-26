import SwiftUI

struct AppList: View {
    let model: AppModel
    @State private var query = ""

    var body: some View {
        // Apple ID показываем, только если приложения куплены с разных
        let showsAccount = Set(model.sections.transferable.compactMap { $0.app.appleID?.lowercased() }).count > 1
        List {
            AppSection(title: "Пропали из App Store", note: "Без переноса их не вернуть. Программа запросит их у Apple из ваших покупок.",
                       items: filtered(model.sections.gone), showsAccount: showsAccount, isLocked: model.isTransferring)
            AppSection(title: "Не удалось проверить", note: "App Store не ответил, но перенести их можно попробовать.",
                       items: filtered(model.sections.unknown), showsAccount: showsAccount, isLocked: model.isTransferring)
            AppSection(title: "Есть в App Store", note: "Их можно перенести здесь или скачать на новом iPhone.",
                       items: filtered(model.sections.available), showsAccount: showsAccount, isLocked: model.isTransferring)
            UnsupportedSection(items: filtered(model.sections.unsupported))
        }
        .listStyle(.inset)
        .safeAreaInset(edge: .top, spacing: 0) {
            ListHeader(query: $query, alreadyThere: model.sections.alreadyThere)
        }
    }

    private func filtered(_ items: [AppItem]) -> [AppItem] { items.filter { $0.matches(query) } }
}

private struct ListHeader: View {
    @Binding var query: String
    let alreadyThere: Int

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Уже на новом iPhone: \(alreadyThere)").foregroundStyle(.secondary)
                Spacer()
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Поиск", text: $query).textFieldStyle(.plain)
                    if !query.isEmpty {
                        Button("Очистить", systemImage: "xmark.circle.fill") { query = "" }
                            .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 7))
                .frame(width: 220)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            Divider()
        }
        .background(.bar)
    }
}

private struct AppSection: View {
    let title: LocalizedStringKey
    let note: LocalizedStringKey
    let items: [AppItem]
    let showsAccount: Bool
    let isLocked: Bool

    var body: some View {
        if !items.isEmpty {
            Section {
                ForEach(items) { item in
                    AppRow(item: item, showsAccount: showsAccount, isLocked: isLocked)
                }
            } header: {
                SectionTitle(title: title, note: note, count: items.count) {
                    let left = items.filter { $0.job != .done }
                    let all = left.allSatisfy(\.isSelected)
                    if !left.isEmpty {
                        Button(all ? "Снять все" : "Выбрать все") { left.forEach { $0.isSelected = !all } }
                            .buttonStyle(.link)
                            .disabled(isLocked)
                    }
                }
            }
        }
    }
}

private struct UnsupportedSection: View {
    let items: [AppItem]

    var body: some View {
        if !items.isEmpty {
            Section {
                ForEach(items) { item in
                    HStack(spacing: 12) {
                        AppIcon(image: item.icon)
                        Text(item.app.name)
                        Spacer()
                    }
                    .opacity(0.55)
                    .padding(.vertical, 2)
                }
            } header: {
                SectionTitle(title: "Нельзя перенести", note: "Поставлены не из App Store: сборки разработчиков, TestFlight, корпоративные.",
                             count: items.count) { EmptyView() }
            }
        }
    }
}

private struct SectionTitle<Action: View>: View {
    let title: LocalizedStringKey
    let note: LocalizedStringKey
    let count: Int
    @ViewBuilder let action: Action

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title).font(.headline).foregroundStyle(.primary)
                    Text(count, format: .number).font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
                }
                Text(note).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            action
        }
        .padding(.vertical, 6)
    }
}

private struct AppRow: View {
    @Bindable var item: AppItem
    let showsAccount: Bool
    let isLocked: Bool

    var body: some View {
        HStack(spacing: 12) {
            Toggle(isOn: $item.isSelected) { Text(item.app.name) }
                .labelsHidden()
                .toggleStyle(.checkbox)
                .disabled(isLocked || item.job == .done)
            AppIcon(image: item.icon)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.app.name).lineLimit(1)
                AppDetails(seller: item.app.seller, version: item.app.version, appleID: showsAccount ? item.app.appleID : nil)
            }
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
            Spacer(minLength: 16)
            JobStatus(job: item.job)
        }
        .padding(.vertical, 2)
        .contentShape(.rect)
        .onTapGesture { if !isLocked, item.job != .done { item.isSelected.toggle() } }
    }
}

private struct AppDetails: View {
    let seller: String
    let version: String
    let appleID: String?

    var body: some View {
        Text(verbatim: [seller, version, appleID ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.middle)
    }
}

private struct AppIcon: View {
    let image: NSImage?

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().interpolation(.high)
            } else {
                Rectangle().fill(.quaternary)
            }
        }
        .frame(width: 38, height: 38)
        .clipShape(.rect(cornerRadius: 9, style: .continuous))
        .accessibilityHidden(true)
    }
}

private struct JobStatus: View {
    let job: JobState

    var body: some View {
        switch job {
        case .idle: EmptyView()
        case .waiting: Text("В очереди").font(.callout).foregroundStyle(.secondary)
        case .downloading(let value): StepProgress(title: "Скачиваю", value: value)
        case .checking: StepProgress(title: "Проверяю", value: nil)
        case .copying(let value): StepProgress(title: "Передаю на iPhone", value: value)
        case .installing(let value): StepProgress(title: "Устанавливаю", value: value)
        case .done: Label("Перенесено", systemImage: "checkmark.circle.fill").font(.callout).foregroundStyle(.green)
        case .failed(let text):
            Label { Text(text).lineLimit(3).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: "exclamationmark.triangle.fill") }
                .font(.caption)
                .foregroundStyle(.orange)
                .frame(maxWidth: 300, alignment: .trailing)
                .textSelection(.enabled)
        }
    }
}

private struct StepProgress: View {
    let title: LocalizedStringKey
    let value: Double?

    var body: some View {
        VStack(alignment: .trailing, spacing: 3) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            ProgressView(value: value).progressViewStyle(.linear).frame(width: 150)
        }
    }
}
