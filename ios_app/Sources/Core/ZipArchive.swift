import Foundation
import zlib

/// 轻量纯 Swift ZIP/ZIP64 读写器（仅依赖系统内置 zlib），保留条目顺序、压缩方式、时间戳与权限。
public enum ZipError: LocalizedError {
    case invalidArchive(String)
    case unsupportedCompression(UInt16, String)
    case crcMismatch(String)
    case zlibFailed(Int32, String)

    public var errorDescription: String? {
        switch self {
        case .invalidArchive(let msg): return "ZIP 格式异常：\(msg)"
        case .unsupportedCompression(let m, let name): return "不支持的压缩方式(\(m))：\(name)"
        case .crcMismatch(let name): return "文件校验失败(CRC32)：\(name)"
        case .zlibFailed(let code, let name): return "解压缩失败(\(code))：\(name)"
        }
    }
}

public struct ZipEntry {
    public let name: String
    public let compressionMethod: UInt16 // 0 = stored, 8 = deflated
    public let modTime: UInt16
    public let modDate: UInt16
    public let crc32: UInt32
    public let compressedSize: UInt64
    public let uncompressedSize: UInt64
    public let externalAttr: UInt32
    public let internalAttr: UInt16
    public let versionMadeBy: UInt16
    public let flags: UInt16
    public let localHeaderOffset: UInt64
    public let comment: Data
}

public final class ZipReader {
    private let data: Data
    public let entries: [ZipEntry]
    private let byName: [String: ZipEntry]

    public init(data: Data) throws {
        self.data = data
        guard data.count >= 22 else {
            throw ZipError.invalidArchive("文件过小")
        }
        // 查找 EOCD (0x06054b50)
        let maxSearch = min(data.count, 65557)
        var eocdOffset: Int? = nil
        for i in stride(from: data.count - 22, through: data.count - maxSearch, by: -1) {
            if data[i] == 0x50 && data[i + 1] == 0x4B && data[i + 2] == 0x05 && data[i + 3] == 0x06 {
                let commentLen = Int(Self.u16(data, i + 20))
                if i + 22 + commentLen == data.count {
                    eocdOffset = i
                    break
                }
            }
        }
        guard let eocd = eocdOffset else {
            throw ZipError.invalidArchive("未找到 ZIP 结尾目录(EOCD)")
        }

        var cdCount = UInt64(Self.u16(data, eocd + 10))
        var cdSize = UInt64(Self.u32(data, eocd + 12))
        var cdOffset = UInt64(Self.u32(data, eocd + 16))

        // 处理 ZIP64 EOCD Locator (0x07064b50) 与 ZIP64 EOCD (0x06064b50)
        if cdCount == 0xFFFF || cdSize == 0xFFFFFFFF || cdOffset == 0xFFFFFFFF {
            let locPos = eocd - 20
            if locPos >= 0 && Self.u32(data, locPos) == 0x07064b50 {
                let z64Offset = Int(Self.u64(data, locPos + 8))
                if z64Offset >= 0 && z64Offset + 56 <= data.count && Self.u32(data, z64Offset) == 0x06064b50 {
                    if cdCount == 0xFFFF { cdCount = Self.u64(data, z64Offset + 32) }
                    if cdSize == 0xFFFFFFFF { cdSize = Self.u64(data, z64Offset + 40) }
                    if cdOffset == 0xFFFFFFFF { cdOffset = Self.u64(data, z64Offset + 48) }
                }
            }
        }

        guard cdOffset <= UInt64(data.count), cdOffset + cdSize <= UInt64(data.count) else {
            throw ZipError.invalidArchive("中央目录越界(offset=\(cdOffset), size=\(cdSize), file=\(data.count))")
        }

        var list: [ZipEntry] = []
        list.reserveCapacity(Int(min(cdCount, 65536)))
        var map: [String: ZipEntry] = [:]
        var pos = Int(cdOffset)
        let cdEnd = Int(cdOffset + cdSize)

        for _ in 0..<Int(cdCount) {
            guard pos + 46 <= cdEnd, Self.u32(data, pos) == 0x02014b50 else {
                throw ZipError.invalidArchive("中央目录签名错误")
            }
            let versionMadeBy = Self.u16(data, pos + 4)
            let flags = Self.u16(data, pos + 8)
            let method = Self.u16(data, pos + 10)
            let modTime = Self.u16(data, pos + 12)
            let modDate = Self.u16(data, pos + 14)
            let crc = Self.u32(data, pos + 16)
            let compSize32 = Self.u32(data, pos + 20)
            let uncompSize32 = Self.u32(data, pos + 24)
            let nameLen = Int(Self.u16(data, pos + 28))
            let extraLen = Int(Self.u16(data, pos + 30))
            let commentLen = Int(Self.u16(data, pos + 32))
            let internalAttr = Self.u16(data, pos + 36)
            let externalAttr = Self.u32(data, pos + 38)
            let localOffset32 = Self.u32(data, pos + 42)

            let nameStart = pos + 46
            let extraStart = nameStart + nameLen
            let commentStart = extraStart + extraLen
            let nextPos = commentStart + commentLen
            guard nextPos <= data.count else {
                throw ZipError.invalidArchive("条目越界")
            }

            var compSize = UInt64(compSize32)
            var uncompSize = UInt64(uncompSize32)
            var localOffset = UInt64(localOffset32)

            // 解析 ZIP64 扩展字段 (Header ID = 0x0001)
            if extraLen >= 4 && (compSize32 == 0xFFFFFFFF || uncompSize32 == 0xFFFFFFFF || localOffset32 == 0xFFFFFFFF) {
                var ep = extraStart
                while ep + 4 <= commentStart {
                    let headerID = Self.u16(data, ep)
                    let chunkLen = Int(Self.u16(data, ep + 2))
                    let chunkStart = ep + 4
                    let chunkEnd = chunkStart + chunkLen
                    if chunkEnd > commentStart { break }
                    if headerID == 0x0001 {
                        var cur = chunkStart
                        if uncompSize32 == 0xFFFFFFFF && cur + 8 <= chunkEnd {
                            uncompSize = Self.u64(data, cur)
                            cur += 8
                        }
                        if compSize32 == 0xFFFFFFFF && cur + 8 <= chunkEnd {
                            compSize = Self.u64(data, cur)
                            cur += 8
                        }
                        if localOffset32 == 0xFFFFFFFF && cur + 8 <= chunkEnd {
                            localOffset = Self.u64(data, cur)
                            cur += 8
                        }
                        break
                    }
                    ep = chunkEnd
                }
            }

            let nameData = data.subdata(in: nameStart..<extraStart)
            let name = String(data: nameData, encoding: .utf8) ?? String(decoding: nameData, as: UTF8.self)
            let comment = commentLen > 0 ? data.subdata(in: commentStart..<nextPos) : Data()

            let entry = ZipEntry(
                name: name,
                compressionMethod: method,
                modTime: modTime,
                modDate: modDate,
                crc32: crc,
                compressedSize: compSize,
                uncompressedSize: uncompSize,
                externalAttr: externalAttr,
                internalAttr: internalAttr,
                versionMadeBy: versionMadeBy,
                flags: flags,
                localHeaderOffset: localOffset,
                comment: comment
            )
            list.append(entry)
            map[name] = entry
            pos = nextPos
        }
        self.entries = list
        self.byName = map
    }

    public func contains(_ name: String) -> Bool {
        byName[name] != nil
    }

    public func read(_ name: String) throws -> Data {
        guard let entry = byName[name] else {
            throw ZipError.invalidArchive("缺少条目：\(name)")
        }
        return try read(entry)
    }

    public func read(_ entry: ZipEntry) throws -> Data {
        let lh = Int(entry.localHeaderOffset)
        guard lh >= 0 && lh + 30 <= data.count, Self.u32(data, lh) == 0x04034b50 else {
            throw ZipError.invalidArchive("本地头签名无效：\(entry.name)")
        }
        let nameLen = Int(Self.u16(data, lh + 26))
        let extraLen = Int(Self.u16(data, lh + 28))
        let payloadStart = lh + 30 + nameLen + extraLen
        guard entry.compressedSize <= UInt64(data.count),
              payloadStart <= data.count - Int(entry.compressedSize) else {
            throw ZipError.invalidArchive("数据段越界：\(entry.name)（start=\(payloadStart), comp=\(entry.compressedSize), total=\(data.count)）")
        }
        let payloadEnd = payloadStart + Int(entry.compressedSize)
        let compressed = data.subdata(in: payloadStart..<payloadEnd)
        let out: Data
        switch entry.compressionMethod {
        case 0:
            out = compressed
        case 8:
            out = try Self.rawInflate(compressed, expectedSize: Int(entry.uncompressedSize), name: entry.name)
        default:
            throw ZipError.unsupportedCompression(entry.compressionMethod, entry.name)
        }
        let computed = Self.computeCRC32(out)
        if computed != entry.crc32 {
            throw ZipError.crcMismatch(entry.name)
        }
        return out
    }

    fileprivate static func u16(_ d: Data, _ o: Int) -> UInt16 {
        UInt16(d[o]) | (UInt16(d[o + 1]) << 8)
    }

    fileprivate static func u32(_ d: Data, _ o: Int) -> UInt32 {
        UInt32(d[o]) | (UInt32(d[o + 1]) << 8) | (UInt32(d[o + 2]) << 16) | (UInt32(d[o + 3]) << 24)
    }

    fileprivate static func u64(_ d: Data, _ o: Int) -> UInt64 {
        let lo = UInt64(u32(d, o))
        let hi = UInt64(u32(d, o + 4))
        return lo | (hi << 32)
    }

    public static func computeCRC32(_ data: Data) -> UInt32 {
        if data.isEmpty { return 0 }
        return data.withUnsafeBytes { raw -> UInt32 in
            guard let ptr = raw.bindMemory(to: Bytef.self).baseAddress else { return 0 }
            let initial = zlib.crc32(0, nil, 0)
            return UInt32(zlib.crc32(initial, ptr, uInt(data.count)))
        }
    }

    fileprivate static func rawInflate(_ input: Data, expectedSize: Int, name: String) throws -> Data {
        if expectedSize == 0 && input.isEmpty { return Data() }
        var stream = z_stream()
        var status = inflateInit2_(&stream, -MAX_WBITS, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size))
        guard status == Z_OK else {
            throw ZipError.zlibFailed(status, name)
        }
        defer { inflateEnd(&stream) }

        var output = Data(count: max(expectedSize, 64))
        try input.withUnsafeBytes { inRaw in
            stream.next_in = UnsafeMutablePointer<Bytef>(mutating: inRaw.bindMemory(to: Bytef.self).baseAddress)
            stream.avail_in = uInt(input.count)
            var totalOut = 0
            while true {
                if totalOut >= output.count {
                    output.count += max(output.count, 16384)
                }
                let avail = output.count - totalOut
                status = output.withUnsafeMutableBytes { outRaw in
                    let base = outRaw.bindMemory(to: Bytef.self).baseAddress!.advanced(by: totalOut)
                    stream.next_out = base
                    stream.avail_out = uInt(avail)
                    return inflate(&stream, Z_NO_FLUSH)
                }
                totalOut = Int(stream.total_out)
                if status == Z_STREAM_END {
                    output.count = totalOut
                    return
                }
                if status != Z_OK {
                    throw ZipError.zlibFailed(status, name)
                }
            }
        }
        return output
    }

    fileprivate static func rawDeflate(_ input: Data, name: String) throws -> Data {
        if input.isEmpty { return Data() }
        var stream = z_stream()
        var status = deflateInit2_(
            &stream,
            Z_DEFAULT_COMPRESSION,
            Z_DEFLATED,
            -MAX_WBITS,
            8,
            Z_DEFAULT_STRATEGY,
            ZLIB_VERSION,
            Int32(MemoryLayout<z_stream>.size)
        )
        guard status == Z_OK else {
            throw ZipError.zlibFailed(status, name)
        }
        defer { deflateEnd(&stream) }

        var output = Data(count: max(input.count + 64, 128))
        try input.withUnsafeBytes { inRaw in
            stream.next_in = UnsafeMutablePointer<Bytef>(mutating: inRaw.bindMemory(to: Bytef.self).baseAddress)
            stream.avail_in = uInt(input.count)
            var totalOut = 0
            while true {
                if totalOut >= output.count {
                    output.count += max(output.count, 16384)
                }
                let avail = output.count - totalOut
                status = output.withUnsafeMutableBytes { outRaw in
                    let base = outRaw.bindMemory(to: Bytef.self).baseAddress!.advanced(by: totalOut)
                    stream.next_out = base
                    stream.avail_out = uInt(avail)
                    return deflate(&stream, Z_FINISH)
                }
                totalOut = Int(stream.total_out)
                if status == Z_STREAM_END {
                    output.count = totalOut
                    return
                }
                if status != Z_OK && status != Z_BUF_ERROR {
                    throw ZipError.zlibFailed(status, name)
                }
            }
        }
        return output
    }
}

public final class ZipWriter {
    private struct WrittenRecord {
        let nameData: Data
        let method: UInt16
        let modTime: UInt16
        let modDate: UInt16
        let crc32: UInt32
        let compSize: UInt32
        let uncompSize: UInt32
        let localOffset: UInt32
        let externalAttr: UInt32
        let internalAttr: UInt16
        let versionMadeBy: UInt16
        let flags: UInt16
        let comment: Data
    }

    private var body = Data()
    private var records: [WrittenRecord] = []

    public init() {}

    public func add(
        name: String,
        data: Data,
        compress: Bool = true,
        template: ZipEntry? = nil
    ) throws {
        let nameData = Data(name.utf8)
        let crc = ZipReader.computeCRC32(data)
        let method: UInt16 = compress ? 8 : 0
        let payload: Data = compress ? try ZipReader.rawDeflate(data, name: name) : data

        let (dosTime, dosDate) = Self.dosDateTime(template: template)
        let flags: UInt16 = ((template?.flags ?? 0) & ~UInt16(0x0008)) | UInt16(0x0800)
        let localOffset = UInt32(body.count)

        Self.appendU32(&body, 0x04034b50)
        Self.appendU16(&body, 20)
        Self.appendU16(&body, flags)
        Self.appendU16(&body, method)
        Self.appendU16(&body, dosTime)
        Self.appendU16(&body, dosDate)
        Self.appendU32(&body, crc)
        Self.appendU32(&body, UInt32(payload.count))
        Self.appendU32(&body, UInt32(data.count))
        Self.appendU16(&body, UInt16(nameData.count))
        Self.appendU16(&body, 0)
        body.append(nameData)
        body.append(payload)

        records.append(WrittenRecord(
            nameData: nameData,
            method: method,
            modTime: dosTime,
            modDate: dosDate,
            crc32: crc,
            compSize: UInt32(payload.count),
            uncompSize: UInt32(data.count),
            localOffset: localOffset,
            externalAttr: template?.externalAttr ?? 0,
            internalAttr: template?.internalAttr ?? 0,
            versionMadeBy: template?.versionMadeBy ?? 20,
            flags: flags,
            comment: template?.comment ?? Data()
        ))
    }

    public func finalize() -> Data {
        let cdOffset = UInt32(body.count)
        var cd = Data()
        for r in records {
            Self.appendU32(&cd, 0x02014b50)
            Self.appendU16(&cd, r.versionMadeBy)
            Self.appendU16(&cd, 20)
            Self.appendU16(&cd, r.flags)
            Self.appendU16(&cd, r.method)
            Self.appendU16(&cd, r.modTime)
            Self.appendU16(&cd, r.modDate)
            Self.appendU32(&cd, r.crc32)
            Self.appendU32(&cd, r.compSize)
            Self.appendU32(&cd, r.uncompSize)
            Self.appendU16(&cd, UInt16(r.nameData.count))
            Self.appendU16(&cd, 0)
            Self.appendU16(&cd, UInt16(r.comment.count))
            Self.appendU16(&cd, 0)
            Self.appendU16(&cd, r.internalAttr)
            Self.appendU32(&cd, r.externalAttr)
            Self.appendU32(&cd, r.localOffset)
            cd.append(r.nameData)
            cd.append(r.comment)
        }
        var out = body
        out.append(cd)
        Self.appendU32(&out, 0x06054b50)
        Self.appendU16(&out, 0)
        Self.appendU16(&out, 0)
        Self.appendU16(&out, UInt16(records.count))
        Self.appendU16(&out, UInt16(records.count))
        Self.appendU32(&out, UInt32(cd.count))
        Self.appendU32(&out, cdOffset)
        Self.appendU16(&out, 0)
        return out
    }

    private static func dosDateTime(template: ZipEntry?) -> (UInt16, UInt16) {
        if let t = template {
            return (t.modTime, t.modDate)
        }
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: Date())
        let year = max(1980, comps.year ?? 2026) - 1980
        let month = comps.month ?? 1
        let day = comps.day ?? 1
        let hour = comps.hour ?? 0
        let minute = comps.minute ?? 0
        let second = (comps.second ?? 0) / 2
        let dosTime = UInt16((hour << 11) | (minute << 5) | second)
        let dosDate = UInt16((year << 9) | (month << 5) | day)
        return (dosTime, dosDate)
    }

    private static func appendU16(_ d: inout Data, _ v: UInt16) {
        d.append(UInt8(v & 0xFF))
        d.append(UInt8((v >> 8) & 0xFF))
    }

    private static func appendU32(_ d: inout Data, _ v: UInt32) {
        d.append(UInt8(v & 0xFF))
        d.append(UInt8((v >> 8) & 0xFF))
        d.append(UInt8((v >> 16) & 0xFF))
        d.append(UInt8((v >> 24) & 0xFF))
    }
}
