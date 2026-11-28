import Foundation
import Security

public enum KeyEncoding {
    /// Throws if the PEM cannot be parsed as an RSA private key.
    @discardableResult
    public static func validate(privateKeyPEM: String) throws -> Bool {
        _ = try privateKey(fromPEM: privateKeyPEM)
        return true
    }

    static func pemBody(_ pem: String) -> Data? {
        let base64 = pem
            .components(separatedBy: .newlines)
            .filter { !$0.hasPrefix("-----") }
            .joined()
            .trimmingCharacters(in: .whitespaces)
        return Data(base64Encoded: base64)
    }

    static func pem(_ der: Data, label: String) -> String {
        let b64 = der.base64EncodedString()
        var lines: [String] = []
        var idx = b64.startIndex
        while idx < b64.endIndex {
            let end = b64.index(idx, offsetBy: 64, limitedBy: b64.endIndex) ?? b64.endIndex
            lines.append(String(b64[idx..<end]))
            idx = end
        }
        return "-----BEGIN \(label)-----\n" + lines.joined(separator: "\n") + "\n-----END \(label)-----"
    }

    /// Accepts PKCS#1 ("RSA PRIVATE KEY") or PKCS#8 ("PRIVATE KEY") PEM and returns a SecKey.
    static func privateKey(fromPEM pem: String) throws -> SecKey {
        guard var der = pemBody(pem) else { throw DPTError.invalidPrivateKey }
        if pem.contains("BEGIN PRIVATE KEY") {
            guard let inner = pkcs8InnerKey(der) else { throw DPTError.invalidPrivateKey }
            der = inner
        }
        let attributes: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass as String: kSecAttrKeyClassPrivate
        ]
        var error: Unmanaged<CFError>?
        guard let key = SecKeyCreateWithData(der as CFData, attributes as CFDictionary, &error) else {
            throw DPTError.invalidPrivateKey
        }
        return key
    }

    /// Wraps a PKCS#1 RSAPublicKey in a SubjectPublicKeyInfo structure.
    static func subjectPublicKeyInfo(pkcs1 key: Data) -> Data {
        let algorithm = Data([0x30, 0x0D, 0x06, 0x09, 0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x01, 0x01, 0x05, 0x00])
        let bitString = Data([0x03]) + derLength(key.count + 1) + Data([0x00]) + key
        let body = algorithm + bitString
        return Data([0x30]) + derLength(body.count) + body
    }

    private static func derLength(_ length: Int) -> Data {
        if length < 0x80 { return Data([UInt8(length)]) }
        var bytes: [UInt8] = []
        var l = length
        while l > 0 { bytes.insert(UInt8(l & 0xFF), at: 0); l >>= 8 }
        return Data([0x80 | UInt8(bytes.count)] + bytes)
    }

    // Minimal DER reader: PrivateKeyInfo ::= SEQUENCE { INTEGER, SEQUENCE, OCTET STRING }
    private static func pkcs8InnerKey(_ der: Data) -> Data? {
        let bytes = [UInt8](der)
        var i = 0
        func readTLV() -> (tag: UInt8, start: Int, length: Int)? {
            guard i + 2 <= bytes.count else { return nil }
            let tag = bytes[i]; i += 1
            var length = Int(bytes[i]); i += 1
            if length & 0x80 != 0 {
                let count = length & 0x7F
                guard count <= 4, i + count <= bytes.count else { return nil }
                length = 0
                for _ in 0..<count { length = (length << 8) | Int(bytes[i]); i += 1 }
            }
            guard i + length <= bytes.count else { return nil }
            return (tag, i, length)
        }
        guard let outer = readTLV(), outer.tag == 0x30 else { return nil }
        guard let version = readTLV(), version.tag == 0x02 else { return nil }
        i = version.start + version.length
        guard let alg = readTLV(), alg.tag == 0x30 else { return nil }
        i = alg.start + alg.length
        guard let octet = readTLV(), octet.tag == 0x04 else { return nil }
        return Data(bytes[octet.start..<(octet.start + octet.length)])
    }
}
