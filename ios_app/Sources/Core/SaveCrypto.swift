import Foundation
import CommonCrypto

public enum SaveCryptoError: LocalizedError {
    case cryptoFailed(CCCryptorStatus, String)
    case invalidBase64(String)
    case invalidUTF8(String)
    case invalidJSON(String)

    public var errorDescription: String? {
        switch self {
        case .cryptoFailed(let st, let ctx): return "加解密失败(\(st))：\(ctx)"
        case .invalidBase64(let ctx): return "Base64 解码失败：\(ctx)"
        case .invalidUTF8(let ctx): return "UTF-8 解码失败：\(ctx)"
        case .invalidJSON(let ctx): return "JSON 解析失败：\(ctx)"
        }
    }
}

/// 与 core/crypto.py 完全字节对齐的存档加解密器。
public enum SaveCrypto {
    // game.data 循环 XOR
    public static let xorKey: [UInt8] = [115, 108, 99, 122, 125, 103, 117, 99, 127, 87, 109, 108, 107, 74, 95]

    // DES-CBC
    public static let desKeyIambo = Data([0x69, 0x61, 0x6D, 0x62, 0x6F, 0x00, 0x00, 0x00])
    public static let desKeyCrst1 = Data([0x63, 0x72, 0x73, 0x74, 0x31, 0x00, 0x00, 0x00])
    public static let desIV = Data([0x41, 0x68, 0x62, 0x6F, 0x6F, 0x6C, 0x00, 0x00])

    // .data.new: AES-256-CBC + ZeroPadding + UTF-8 BOM
    public static let rijndaelKey = Data([
        0x4F, 0xF5, 0x64, 0xB5, 0xEF, 0xA5, 0x7E, 0xA7,
        0xD3, 0x20, 0xA7, 0x14, 0xB6, 0xBA, 0xAD, 0x8A,
        0x30, 0x7A, 0x42, 0x6C, 0x15, 0xAF, 0x0E, 0x9A,
        0x40, 0x70, 0x9E, 0xB0, 0x50, 0xAE, 0x3C, 0x40,
    ])
    public static let rijndaelIV = Data([
        0x19, 0x8A, 0x9E, 0xB7, 0xA7, 0xF8, 0xE7, 0x66,
        0xB3, 0x7F, 0xD1, 0x76, 0xFD, 0x8A, 0xAA, 0xA9,
    ])

    public static func xorBytes(_ data: Data) -> Data {
        var out = Data(count: data.count)
        let n = xorKey.count
        data.withUnsafeBytes { src in
            out.withUnsafeMutableBytes { dst in
                let s = src.bindMemory(to: UInt8.self)
                let d = dst.bindMemory(to: UInt8.self)
                for i in 0..<data.count {
                    d[i] = s[i] ^ xorKey[i % n]
                }
            }
        }
        return out
    }

    public static func decryptDES(_ base64Blob: Data, key: Data, label: String) throws -> String {
        guard let cipher = Data(base64Encoded: base64Blob, options: .ignoreUnknownCharacters) else {
            throw SaveCryptoError.invalidBase64(label)
        }
        let plain = try runCCCrypt(
            operation: CCOperation(kCCDecrypt),
            algorithm: CCAlgorithm(kCCAlgorithmDES),
            options: CCOptions(kCCOptionPKCS7Padding),
            key: key,
            iv: desIV,
            input: cipher,
            label: label
        )
        guard let text = String(data: plain, encoding: .utf8) else {
            throw SaveCryptoError.invalidUTF8(label)
        }
        return text
    }

    public static func encryptDES(_ text: String, key: Data, label: String) throws -> Data {
        let plain = Data(text.utf8)
        let cipher = try runCCCrypt(
            operation: CCOperation(kCCEncrypt),
            algorithm: CCAlgorithm(kCCAlgorithmDES),
            options: CCOptions(kCCOptionPKCS7Padding),
            key: key,
            iv: desIV,
            input: plain,
            label: label
        )
        return cipher.base64EncodedData()
    }

    public static func decryptRijndael(_ blob: Data, label: String) throws -> String {
        var plain = try runCCCrypt(
            operation: CCOperation(kCCDecrypt),
            algorithm: CCAlgorithm(kCCAlgorithmAES),
            options: 0, // ZeroPadding
            key: rijndaelKey,
            iv: rijndaelIV,
            input: blob,
            label: label
        )
        while plain.last == 0x00 {
            plain.removeLast()
        }
        // Strip UTF-8 BOM if present
        if plain.count >= 3 && plain[0] == 0xEF && plain[1] == 0xBB && plain[2] == 0xBF {
            plain.removeFirst(3)
        }
        guard let text = String(data: plain, encoding: .utf8) else {
            throw SaveCryptoError.invalidUTF8(label)
        }
        return text
    }

    public static func encryptRijndael(_ text: String, bom: Bool = true, label: String) throws -> Data {
        var raw = Data()
        if bom {
            raw.append(contentsOf: [0xEF, 0xBB, 0xBF])
        }
        raw.append(Data(text.utf8))
        let rem = raw.count % kCCBlockSizeAES128
        if rem != 0 {
            raw.append(Data(repeating: 0x00, count: kCCBlockSizeAES128 - rem))
        }
        return try runCCCrypt(
            operation: CCOperation(kCCEncrypt),
            algorithm: CCAlgorithm(kCCAlgorithmAES),
            options: 0,
            key: rijndaelKey,
            iv: rijndaelIV,
            input: raw,
            label: label
        )
    }

    private static func runCCCrypt(
        operation: CCOperation,
        algorithm: CCAlgorithm,
        options: CCOptions,
        key: Data,
        iv: Data,
        input: Data,
        label: String
    ) throws -> Data {
        let outCap = input.count + kCCBlockSizeAES128 * 2
        var out = Data(count: outCap)
        var outLen: size_t = 0
        let status: CCCryptorStatus = input.withUnsafeBytes { inPtr in
            key.withUnsafeBytes { keyPtr in
                iv.withUnsafeBytes { ivPtr in
                    out.withUnsafeMutableBytes { outPtr in
                        CCCrypt(
                            operation,
                            algorithm,
                            options,
                            keyPtr.baseAddress,
                            key.count,
                            ivPtr.baseAddress,
                            inPtr.baseAddress,
                            input.count,
                            outPtr.baseAddress,
                            outCap,
                            &outLen
                        )
                    }
                }
            }
        }
        guard status == kCCSuccess else {
            throw SaveCryptoError.cryptoFailed(status, label)
        }
        out.count = outLen
        return out
    }

    // MARK: - Lenient JSON (handles raw 0x00..0x1F control bytes in game strings)

    public static func parseJSON(_ text: String, label: String) throws -> [String: Any] {
        let sanitized = sanitizeControlCharsInJSONStrings(Data(text.utf8))
        do {
            let obj = try JSONSerialization.jsonObject(with: sanitized, options: [.fragmentsAllowed])
            guard let dict = obj as? [String: Any] else {
                throw SaveCryptoError.invalidJSON("\(label) 顶层不是对象")
            }
            return dict
        } catch {
            throw SaveCryptoError.invalidJSON("\(label): \(error.localizedDescription)")
        }
    }

    public static func serializeJSON(_ dict: [String: Any], ensureASCII: Bool, label: String) throws -> String {
        let data: Data
        do {
            data = try JSONSerialization.data(withJSONObject: dict, options: [.withoutEscapingSlashes])
        } catch {
            throw SaveCryptoError.invalidJSON("\(label): \(error.localizedDescription)")
        }
        guard var text = String(data: data, encoding: .utf8) else {
            throw SaveCryptoError.invalidUTF8(label)
        }
        if ensureASCII {
            text = escapeNonASCII(text)
        }
        return text
    }

    /// 区分 Objective-C NSNumber 里的真 Bool 与 Int（避免 true 变成 1 或 1 变成 true）。
    public static func isCFBool(_ value: Any) -> Bool {
        CFGetTypeID(value as CFTypeRef) == CFBooleanGetTypeID()
    }

    public static func intValue(_ value: Any?) -> Int? {
        guard let v = value else { return nil }
        if isCFBool(v) { return nil }
        if let i = v as? Int { return i }
        if let n = v as? NSNumber { return n.intValue }
        if let s = v as? String { return Int(s) }
        return nil
    }

    public static func boolValue(_ value: Any?) -> Bool? {
        guard let v = value else { return nil }
        if isCFBool(v), let b = v as? Bool { return b }
        if let s = v as? String {
            if s.lowercased() == "true" || s == "1" { return true }
            if s.lowercased() == "false" || s == "0" { return false }
        }
        if let i = v as? Int { return i != 0 }
        return nil
    }

    private static func sanitizeControlCharsInJSONStrings(_ input: Data) -> Data {
        var out = Data()
        out.reserveCapacity(input.count + 32)
        var inString = false
        var escaped = false
        for byte in input {
            if inString {
                if escaped {
                    out.append(byte)
                    escaped = false
                } else if byte == 0x5C { // '\'
                    out.append(byte)
                    escaped = true
                } else if byte == 0x22 { // '"'
                    out.append(byte)
                    inString = false
                } else if byte < 0x20 {
                    let hex = String(format: "\\u%04x", byte)
                    out.append(contentsOf: hex.utf8)
                } else {
                    out.append(byte)
                }
            } else {
                if byte == 0x22 {
                    inString = true
                }
                out.append(byte)
            }
        }
        return out
    }

    private static func escapeNonASCII(_ text: String) -> String {
        var out = ""
        out.reserveCapacity(text.count)
        for u in text.utf16 {
            if u < 0x80 {
                out.append(Character(UnicodeScalar(u)!))
            } else {
                out.append(String(format: "\\u%04x", u))
            }
        }
        return out
    }

    // MARK: - High-level file helpers

    public static func decryptGameData(_ blob: Data) throws -> [String: Any] {
        let plain = xorBytes(blob)
        guard let text = String(data: plain, encoding: .utf8) else {
            throw SaveCryptoError.invalidUTF8("game.data")
        }
        return try parseJSON(text, label: "game.data")
    }

    public static func encryptGameData(_ dict: [String: Any]) throws -> Data {
        let text = try serializeJSON(dict, ensureASCII: true, label: "game.data")
        return xorBytes(Data(text.utf8))
    }

    public static func decryptShard(_ blob: Data, filename: String) throws -> [String: Any] {
        if filename.hasSuffix(".data.new") {
            let text = try decryptRijndael(blob, label: filename)
            return try parseJSON(text, label: filename)
        }
        if filename == "game.data" {
            return try decryptGameData(blob)
        }
        let key = filename.hasPrefix("statistic") ? desKeyCrst1 : desKeyIambo
        let text = try decryptDES(blob, key: key, label: filename)
        return try parseJSON(text, label: filename)
    }

    public static func encryptShard(_ dict: [String: Any], filename: String) throws -> Data {
        if filename.hasSuffix(".data.new") {
            let text = try serializeJSON(dict, ensureASCII: false, label: filename)
            return try encryptRijndael(text, bom: true, label: filename)
        }
        if filename == "game.data" {
            return try encryptGameData(dict)
        }
        let key = filename.hasPrefix("statistic") ? desKeyCrst1 : desKeyIambo
        let text = try serializeJSON(dict, ensureASCII: true, label: filename)
        return try encryptDES(text, key: key, label: filename)
    }
}
