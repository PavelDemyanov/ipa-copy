import SwiftUI

/// Верх окна: откуда и куда переносим.
struct DeviceBar: View {
    let model: AppModel

    var body: some View {
        HStack(spacing: 14) {
            DeviceCard(title: "Старый iPhone", emptyText: "Подключите старый iPhone", device: model.source, choices: model.devices,
                       trustMessage: model.source.flatMap { model.trustMessage[$0.id] },
                       onChoose: model.choose(source:), onTrust: model.trust)
            Button { model.swapDevices() } label: {
                Image(systemName: "arrow.right")
                    .font(.title2.bold())
                    .foregroundStyle(.tint)
                    .frame(width: 36, height: 36)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(model.devices.count < 2)
            .help("Поменять местами")
            .accessibilityLabel("Поменять местами")
            DeviceCard(title: "Новый iPhone", emptyText: "Подключите новый iPhone", device: model.target, choices: model.devices,
                       trustMessage: model.target.flatMap { model.trustMessage[$0.id] },
                       onChoose: model.choose(target:), onTrust: model.trust)
        }
        .padding(16)
        .disabled(model.isTransferring)
    }
}

private struct DeviceCard: View {
    let title: LocalizedStringKey
    let emptyText: LocalizedStringKey
    let device: Device?
    let choices: [Device]
    let trustMessage: String?
    let onChoose: (String) -> Void
    let onTrust: (String) -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: device == nil ? "iphone.slash" : "iphone")
                .font(.system(size: 30))
                .foregroundStyle(device == nil ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.tint))
                .frame(width: 34)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.caption).foregroundStyle(.secondary)
                if let device {
                    DeviceName(device: device, choices: choices, onChoose: onChoose)
                    DeviceStatus(device: device, trustMessage: trustMessage, onTrust: onTrust)
                } else {
                    Text(emptyText).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12))
    }
}

private struct DeviceName: View {
    let device: Device
    let choices: [Device]
    let onChoose: (String) -> Void

    var body: some View {
        if choices.count > 2 {
            Menu {
                ForEach(choices) { choice in
                    Button { onChoose(choice.id) } label: { Text(verbatim: "\(choice.name) — \(choice.modelName)") }
                }
            } label: {
                Text(device.name).font(.headline)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        } else {
            Text(device.name).font(.headline).lineLimit(1)
        }
    }
}

private struct DeviceStatus: View {
    let device: Device
    let trustMessage: String?
    let onTrust: (String) -> Void

    var body: some View {
        switch device.state {
        case .ready:
            HStack(spacing: 5) {
                Text(verbatim: "\(device.modelName) · iOS \(device.systemVersion)")
                Image(systemName: device.link == .usb ? "cable.connector" : "wifi")
                    .help(device.link == .usb ? "Подключён кабелем" : "Подключён по Wi‑Fi")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        case .needsTrust:
            if let trustMessage {
                Text(trustMessage).font(.caption).foregroundStyle(.orange)
            } else {
                Button("Разрешить доступ…") { onTrust(device.id) }.controlSize(.small)
            }
        case .locked:
            Text("Разблокируйте iPhone").font(.caption).foregroundStyle(.orange)
        case .unavailable(let text):
            Text(text).font(.caption).foregroundStyle(.orange).lineLimit(2).help(text)
        }
    }
}
