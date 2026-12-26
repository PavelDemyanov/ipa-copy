import Compression
import Foundation

/// Чтение отдельных файлов из ZIP по оглавлению, без распаковки всего архива.
/// Системный unzip спотыкается на именах с кириллицей, а в .ipa они обычное дело.
struct ZipReader {
    struct Entry { let name: String; let method: UInt16; let packed: UInt64; let size: UInt64; let offset: UInt64 }
    struct Damaged: Error {}

    let entries: [Entry]
    private let url: URL

    init(url: URL) throws {
        self.url = url
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        let length = try file.seekToEnd()

        // Оглавление ищем с конца: запись о нём стоит последней, за ней может быть комментарий
        let tailSize = min(length, 66_000)
        try file.seek(toOffset: length - tailSize)
        let tail = Bytes(try file.read(upToCount: Int(tailSize)) ?? Data())
        guard tail.count >= 22, let end = stride(from: tail.count - 22, through: 0, by: -1).first(where: { tail.u32($0) == 0x0605_4b50 }) else { throw Damaged() }
        var size = UInt64(tail.u32(end + 12)), offset = UInt64(tail.u32(end + 16))

        // Большие архивы (ZIP64) хранят настоящие числа отдельно
        if offset == 0xFFFF_FFFF || size == 0xFFFF_FFFF, end >= 20, tail.u32(end - 20) == 0x0706_4b50 {
            try file.seek(toOffset: tail.u64(end - 20 + 8))
            let record = Bytes(try file.read(upToCount: 56) ?? Data())
            guard record.count == 56, record.u32(0) == 0x0606_4b50 else { throw Damaged() }
            size = record.u64(40); offset = record.u64(48)
        }
        guard size <= length, offset <= length - size else { throw Damaged() }
        try file.seek(toOffset: offset)
        let table = Bytes(try file.read(upToCount: Int(size)) ?? Data())

        var entries: [Entry] = [], position = 0
        while position + 46 <= table.count, table.u32(position) == 0x0201_4b50 {
            let nameLength = Int(table.u16(position + 28)), extraLength = Int(table.u16(position + 30))
            let next = position + 46 + nameLength + extraLength + Int(table.u16(position + 32))
            guard next <= table.count else { throw Damaged() }
            var packed = UInt64(table.u32(position + 20)), unpacked = UInt64(table.u32(position + 24)), start = UInt64(table.u32(position + 42))
            var extra = position + 46 + nameLength
            let extraEnd = extra + extraLength
            while extra + 4 <= extraEnd {
                let id = table.u16(extra), fieldEnd = extra + 4 + Int(table.u16(extra + 2))
                if id == 1, fieldEnd <= extraEnd {
                    var field = extra + 4
                    func wide(_ value: inout UInt64) {
                        if value == 0xFFFF_FFFF, field + 8 <= fieldEnd { value = table.u64(field); field += 8 }
                    }
                    wide(&unpacked); wide(&packed); wide(&start)
                }
                extra = fieldEnd
            }
            entries.append(Entry(name: table.string(position + 46, nameLength), method: table.u16(position + 10),
                                 packed: packed, size: unpacked, offset: start))
            position = next
        }
        guard !entries.isEmpty else { throw Damaged() }
        self.entries = entries
    }

    func data(_ entry: Entry) throws -> Data {
        // Нам нужны только мелкие служебные файлы
        guard entry.packed < 1 << 26, entry.size < 1 << 26 else { throw Damaged() }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        try file.seek(toOffset: entry.offset)
        let header = Bytes(try file.read(upToCount: 30) ?? Data())
        guard header.count == 30, header.u32(0) == 0x0403_4b50 else { throw Damaged() }
        try file.seek(toOffset: entry.offset + 30 + UInt64(header.u16(26)) + UInt64(header.u16(28)))
        let packed = entry.packed == 0 ? Data() : (try file.read(upToCount: Int(entry.packed)) ?? Data())
        guard packed.count == Int(entry.packed) else { throw Damaged() }

        switch entry.method {
        case 0: return packed
        case 8:
            guard entry.size > 0 else { return Data() }
            var output = Data(count: Int(entry.size))
            let count = output.withUnsafeMutableBytes { target in
                packed.withUnsafeBytes { source in
                    compression_decode_buffer(target.bindMemory(to: UInt8.self).baseAddress!, target.count,
                                              source.bindMemory(to: UInt8.self).baseAddress!, source.count, nil, COMPRESSION_ZLIB)
                }
            }
            guard count == Int(entry.size) else { throw Damaged() }
            return output
        default: throw Damaged()
        }
    }

    private struct Bytes {
        private let raw: [UInt8]
        init(_ data: Data) { raw = [UInt8](data) }
        var count: Int { raw.count }
        func u16(_ at: Int) -> UInt16 { UInt16(raw[at]) | UInt16(raw[at + 1]) << 8 }
        func u32(_ at: Int) -> UInt32 { UInt32(u16(at)) | UInt32(u16(at + 2)) << 16 }
        func u64(_ at: Int) -> UInt64 { UInt64(u32(at)) | UInt64(u32(at + 4)) << 32 }
        func string(_ at: Int, _ length: Int) -> String { String(decoding: raw[at..<(at + length)], as: UTF8.self) }
    }
}
