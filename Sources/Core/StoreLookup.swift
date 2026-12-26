import Foundation

/// Проверяет по открытому справочнику Apple, есть ли приложения в App Store.
/// Уходят только номера приложений и страна: ни Apple ID, ни данных телефона.
enum StoreLookup {
    static func availability(of apps: [InstalledApp]) async -> [String: StoreAvailability] {
        let fallback = Locale.current.region?.identifier.lowercased() ?? "us"
        var result: [String: StoreAvailability] = [:]
        let groups = Dictionary(grouping: apps.filter(\.isFromAppStore), by: { $0.storefront ?? fallback })
        await withTaskGroup(of: [String: StoreAvailability].self) { tasks in
            for (country, group) in groups {
                for start in stride(from: 0, to: group.count, by: 100) {
                    let part = Array(group[start..<min(start + 100, group.count)])
                    tasks.addTask { await check(part, country: country) }
                }
            }
            for await part in tasks { result.merge(part) { $1 } }
        }
        return result
    }

    private static func check(_ apps: [InstalledApp], country: String) async -> [String: StoreAvailability] {
        struct Answer: Decodable {
            struct Item: Decodable { let trackId: Int64? }
            let results: [Item]
        }
        var components = URLComponents(string: "https://itunes.apple.com/lookup")!
        components.queryItems = [
            URLQueryItem(name: "id", value: apps.compactMap(\.storeID).map(String.init).joined(separator: ",")),
            URLQueryItem(name: "country", value: country),
            URLQueryItem(name: "limit", value: "200"),
        ]
        var request = URLRequest(url: components.url!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        // Сбой сети — это «неизвестно», а не «пропало»
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let answer = try? JSONDecoder().decode(Answer.self, from: data) else { return [:] }
        let found = Set(answer.results.compactMap(\.trackId))
        return Dictionary(uniqueKeysWithValues: apps.map { ($0.bundleID, found.contains($0.storeID ?? 0) ? .available : .missing) })
    }
}
