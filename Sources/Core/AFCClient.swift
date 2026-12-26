import Foundation

/// Минимальный клиент AFC — протокола Apple для передачи файлов на iPhone.
/// Заголовок: метка, полная длина, длина без данных, номер пакета, операция.
final class AFCClient {
    private enum Operation: UInt64 {
        case status = 0x01, data = 0x02, removePath = 0x08, makeDirectory = 0x09
        case fileOpen = 0x0D, fileOpenResult = 0x0E, fileWrite = 0x10, fileClose = 0x14
    }

    private static let magic = Data("CFA6LPAA".utf8)
    private static let headerSize = 40
    private static let chunkSize = 1 << 20

    private let service: DeviceService
    private var packetNumber: UInt64 = 0

    init(_ service: DeviceService) { self.service = service }

    func makeDirectory(_ path: String) throws {
        try request(.makeDirectory, Self.string(path))
    }

    /// Удаление нужно только для уборки: его ошибка не должна заслонять настоящую.
    func remove(_ path: String) {
        _ = try? request(.removePath, Self.string(path))
    }

    func upload(_ file: URL, to path: String, progress: (Double) -> Void, isCancelled: () -> Bool) throws {
        let input = try FileHandle(forReadingFrom: file)
        defer { try? input.close() }
        let total = try input.seekToEnd()
        try input.seek(toOffset: 0)

        // 3 = открыть на запись, очистив файл
        let answer = try request(.fileOpen, Self.number(3) + Self.string(path))
        guard answer.count >= 8 else { throw DeviceError.connectionLost }
        let handle = answer.prefix(8)

        var sent: UInt64 = 0
        while true {
            if isCancelled() { throw CancellationError() }
            let chunk = try autoreleasepool { try input.read(upToCount: Self.chunkSize) }
            guard let chunk, !chunk.isEmpty else { break }
            try request(.fileWrite, handle, payload: chunk)
            sent += UInt64(chunk.count)
            progress(total == 0 ? 1 : Double(sent) / Double(total))
        }
        try request(.fileClose, handle)
    }

    @discardableResult
    private func request(_ operation: Operation, _ arguments: Data, payload: Data = Data()) throws -> Data {
        packetNumber += 1
        let shortLength = Self.headerSize + arguments.count
        var packet = Self.magic
        packet += Self.number(UInt64(shortLength + payload.count))
        packet += Self.number(UInt64(shortLength))
        packet += Self.number(packetNumber)
        packet += Self.number(operation.rawValue)
        packet += arguments
        packet += payload
        try service.send(packet)

        let header = try service.receive(Self.headerSize)
        guard header.prefix(8) == Self.magic else { throw DeviceError.connectionLost }
        let length = Self.readNumber(header, at: 8)
        guard length >= UInt64(Self.headerSize), length < 1 << 26 else { throw DeviceError.connectionLost }
        let body = try service.receive(Int(length) - Self.headerSize)
        if Self.readNumber(header, at: 32) == Operation.status.rawValue {
            let status = body.count >= 8 ? Self.readNumber(body, at: 0) : 0
            // 16 = такой путь уже есть; для папки это не ошибка
            if status == 18 { throw DeviceError.noSpace }
            if status != 0, !(operation == .makeDirectory && status == 16) { throw DeviceError.service("AFC \(status)") }
        }
        return body
    }

    private static func string(_ value: String) -> Data { Data(value.utf8) + [0] }
    private static func number(_ value: UInt64) -> Data { withUnsafeBytes(of: value.littleEndian) { Data($0) } }
    private static func readNumber(_ data: Data, at offset: Int) -> UInt64 {
        data.dropFirst(offset).prefix(8).reversed().reduce(0) { $0 << 8 | UInt64($1) }
    }
}
