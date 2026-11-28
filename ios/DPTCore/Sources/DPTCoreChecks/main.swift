@testable import DPTCore
import Foundation
import Security

var failures = 0
func check(_ condition: @autoclosure () throws -> Bool, _ name: String) {
    let ok = (try? condition()) ?? false
    print(ok ? "PASS \(name)" : "FAIL \(name)")
    if !ok { failures += 1 }
}
func hex(_ d: Data) -> String { d.map { String(format: "%02x", $0) }.joined() }

// BigUInt
check(BigUInt.modPow(BigUInt(4), BigUInt(13), BigUInt(497)) == BigUInt(445), "modPow small")
check(BigUInt.modPow(BigUInt(2), BigUInt(10), BigUInt(1_000_001)) == BigUInt(1024), "modPow 2^10")
check(BigUInt(bigEndian: Data([1, 2, 3, 4, 5])).bigEndianBytes(count: 5) == Data([1, 2, 3, 4, 5]), "big-endian round trip")

let p = DiffieHellman.prime
check(p.bitWidth == 2048, "group 14 prime is 2048 bits")
var pMinus1 = p.limbs; BigUInt.subtract(&pMinus1, [1])
check(BigUInt.modPow(BigUInt(2), BigUInt(limbs: pMinus1), p) == BigUInt(1), "Fermat test on group 14 prime")

let start = Date()
let a = DiffieHellman.generate(), b = DiffieHellman.generate()
check(try DiffieHellman.sharedSecret(privateKey: a.privateKey, peerPublicKey: b.publicKey)
      == DiffieHellman.sharedSecret(privateKey: b.privateKey, peerPublicKey: a.publicKey),
      "DH agreement (\(String(format: "%.2f", Date().timeIntervalSince(start)))s)")

// Known-answer tests
check(hex(CryptoPrimitives.pbkdf2SHA256(password: Data("passwd".utf8), salt: Data("salt".utf8), iterations: 1, length: 16))
      == "55ac046e56e3089fec1691c22544b605", "PBKDF2-SHA256 vector")
check(hex(CryptoPrimitives.hmacSHA256(key: Data("Jefe".utf8), Data("what do ya want for nothing?".utf8)))
      .hasPrefix("5bdcc146bf60754e6a042426089575c7"), "HMAC-SHA256 vector")

// Key wrap
let authKey = CryptoPrimitives.randomBytes(32), wrapKey = CryptoPrimitives.randomBytes(16)
let secret = Data("certificate-payload".utf8)
let wrapped = try CryptoPrimitives.wrap(secret, authKey: authKey, keyWrapKey: wrapKey)
check(try CryptoPrimitives.unwrap(wrapped, authKey: authKey, keyWrapKey: wrapKey) == secret, "wrap/unwrap round trip")
check((try? CryptoPrimitives.unwrap(wrapped, authKey: CryptoPrimitives.randomBytes(32), keyWrapKey: wrapKey)) == nil, "unwrap rejects wrong key")

// RSA PEM handling
var err: Unmanaged<CFError>?
let rsaAttrs: [String: Any] = [
    kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
    kSecAttrKeySizeInBits as String: 2048,
    kSecAttrIsPermanent as String: false
]
if let rsa = SecKeyCreateRandomKey(rsaAttrs as CFDictionary, &err) {
    let pem = KeyEncoding.pem(SecKeyCopyExternalRepresentation(rsa, &err)! as Data, label: "RSA PRIVATE KEY")
    check(SecKeyCreateSignature(try KeyEncoding.privateKey(fromPEM: pem), .rsaSignatureMessagePKCS1v15SHA256, Data("n".utf8) as CFData, &err) != nil,
          "PKCS#1 PEM import + sign")
    let spki = KeyEncoding.subjectPublicKeyInfo(pkcs1: SecKeyCopyExternalRepresentation(SecKeyCopyPublicKey(rsa)!, &err)! as Data)
    check(spki.count == 294 && spki.prefix(4) == Data([0x30, 0x82, 0x01, 0x22]), "SPKI public key encoding")
} else {
    print("FAIL SecKeyCreateRandomKey: \(err?.takeRetainedValue().localizedDescription ?? "unknown")")
    failures += 1
}

// Entry decoding
let json = """
{"entry_list":[{"entry_id":"1","entry_name":"Notes","entry_path":"Document/Notes","entry_type":"folder"},
{"entry_id":"2","entry_name":"Paper.pdf","entry_path":"Document/Paper.pdf","entry_type":"document","file_size":"1024","modified_date":"2024-01-02T03:04:05Z"}]}
"""
let entries = try JSONDecoder().decode(EntryListResponse.self, from: Data(json.utf8)).entryList
check(entries.count == 2 && entries[0].isFolder && entries[1].isPDF && entries[1].fileSize == 1024 && entries[1].modifiedDate != nil, "entry decoding")

print(failures == 0 ? "All checks passed." : "\(failures) check(s) failed.")
exit(failures == 0 ? 0 : 1)
