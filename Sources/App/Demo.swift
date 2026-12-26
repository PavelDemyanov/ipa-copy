import AppKit

/// Выдуманные телефоны и приложения (запуск с --demo): для снимков экрана и проверки окна без iPhone.
enum Demo {
    static let email = "anna@example.com"

    static let devices = [
        Device(id: "demo-old", name: "iPhone Анны", productType: "iPhone15,2", modelName: "iPhone 14 Pro", systemVersion: "26.5", link: .usb, state: .ready),
        Device(id: "demo-new", name: "iPhone Анны (новый)", productType: "iPhone18,1", modelName: "iPhone 17 Pro", systemVersion: "27.2", link: .wifi, state: .ready),
    ]

    private static let catalog: [(name: String, seller: String, version: String, symbol: String, hue: CGFloat, availability: StoreAvailability?)] = [
        ("Копилка", "Severny Studio", "4.2.1", "banknote.fill", 0.38, .missing),
        ("Почта Маяк", "Mayak Labs", "11.0", "envelope.fill", 0.58, .missing),
        ("Радио Волна", "Volna Media", "2.8", "dot.radiowaves.left.and.right", 0.95, .missing),
        ("Такси Центр", "Center Cars", "7.14", "car.fill", 0.13, .missing),
        ("Дневник бега", "Green Track", "3.0.4", "figure.run", 0.30, .available),
        ("Книжная полка", "Paper & Ink", "5.6", "books.vertical.fill", 0.07, .available),
        ("Погода рядом", "Skyline Apps", "9.1", "cloud.sun.fill", 0.54, .available),
        ("Мой проект", "", "0.3", "hammer.fill", 0.75, nil),
    ]

    static let apps = catalog.enumerated().map { index, item in
        InstalledApp(bundleID: "com.example.demo\(index)", name: item.name, version: item.version, seller: item.seller,
                     storeID: item.availability == nil ? nil : Int64(1000 + index), externalVersionID: nil, appleID: email, storefront: "us")
    }

    static let availability = Dictionary(uniqueKeysWithValues: catalog.enumerated().compactMap { index, item in
        item.availability.map { ("com.example.demo\(index)", $0) }
    })

    @MainActor
    static func icon(for app: InstalledApp) -> NSImage? {
        guard let item = catalog.first(where: { $0.name == app.name }) else { return nil }
        return NSImage(size: NSSize(width: 120, height: 120), flipped: false) { rect in
            NSGradient(starting: NSColor(hue: item.hue, saturation: 0.62, brightness: 0.98, alpha: 1),
                       ending: NSColor(hue: item.hue, saturation: 0.85, brightness: 0.68, alpha: 1))?.draw(in: rect, angle: -90)
            let style = NSImage.SymbolConfiguration(pointSize: 56, weight: .semibold).applying(.init(paletteColors: [.white]))
            if let symbol = NSImage(systemSymbolName: item.symbol, accessibilityDescription: nil)?.withSymbolConfiguration(style) {
                symbol.draw(in: NSRect(x: (rect.width - symbol.size.width) / 2, y: (rect.height - symbol.size.height) / 2,
                                       width: symbol.size.width, height: symbol.size.height))
            }
            return true
        }
    }
}
