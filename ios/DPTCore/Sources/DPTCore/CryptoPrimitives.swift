import CommonCrypto
import CryptoKit
import Foundation
import Security

enum CryptoPrimitives {
    static func randomBytes(_ count: Int) -> Data {
        var data = Data(count: count)
        let status = data.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, count, $0.baseAddress!) }
        precondition(status == errSecSuccess, "SecRandomCopyBytes failed")
        return data
    }

    static func hmacSHA256(key: Data, _ parts: Data...) -> Data {
        var h = HMAC<SHA256>(key: SymmetricKey(data: key))
        parts.forEach { h.update(data: $0) }
        return Data(h.finalize())
    }

    static func pbkdf2SHA256(password: Data, salt: Data, iterations: Int, length: Int) -> Data {
        var out = Data(count: length)
        let status = out.withUnsafeMutableBytes { outPtr in
            password.withUnsafeBytes { pwPtr in
                salt.withUnsafeBytes { saltPtr in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        pwPtr.baseAddress?.assumingMemoryBound(to: CChar.self), password.count,
                        saltPtr.baseAddress?.assumingMemoryBound(to: UInt8.self), salt.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), UInt32(iterations),
                        outPtr.baseAddress?.assumingMemoryBound(to: UInt8.self), length)
                }
            }
        }
        precondition(status == kCCSuccess, "PBKDF2 failed")
        return out
    }

    static func aesCBC(_ operation: Int, key: Data, iv: Data, data: Data) throws -> Data {
        var out = Data(count: data.count + kCCBlockSizeAES128)
        var moved = 0
        let outCount = out.count
        let status = out.withUnsafeMutableBytes { outPtr in
            data.withUnsafeBytes { dataPtr in
                key.withUnsafeBytes { keyPtr in
                    iv.withUnsafeBytes { ivPtr in
                        CCCrypt(CCOperation(operation), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionPKCS7Padding),
                                keyPtr.baseAddress, key.count, ivPtr.baseAddress,
                                dataPtr.baseAddress, data.count, outPtr.baseAddress, outCount, &moved)
                    }
                }
            }
        }
        guard status == kCCSuccess else { throw DPTError.pairingFailed("AES error \(status)") }
        return out.prefix(moved)
    }

    /// Key wrap compatible with dpt-rp1-py: AES-CBC(pad(data + HMAC[:8])) || IV.
    static func wrap(_ data: Data, authKey: Data, keyWrapKey: Data) throws -> Data {
        let kwa = hmacSHA256(key: authKey, data).prefix(8)
        let iv = randomBytes(16)
        return try aesCBC(kCCEncrypt, key: keyWrapKey, iv: iv, data: data + kwa) + iv
    }

    static func unwrap(_ data: Data, authKey: Data, keyWrapKey: Data) throws -> Data {
        guard data.count > 32 else { throw DPTError.pairingFailed("wrapped data too short") }
        let iv = data.suffix(16)
        let plain = try aesCBC(kCCDecrypt, key: keyWrapKey, iv: Data(iv), data: Data(data.prefix(data.count - 16)))
        guard plain.count >= 8 else { throw DPTError.pairingFailed("unwrapped data too short") }
        let body = Data(plain.prefix(plain.count - 8))
        let kwa = Data(plain.suffix(8))
        guard hmacSHA256(key: authKey, body).prefix(8) == kwa else { throw DPTError.pairingFailed("key wrap MAC mismatch") }
        return body
    }
}

/// RFC 3526 2048-bit MODP group (group 14), as used by dpt-rp1-py.
enum DiffieHellman {
    static let prime = BigUInt(hex: """
    FFFFFFFFFFFFFFFFC90FDAA22168C234C4C6628B80DC1CD129024E088A67CC74020BBEA63B139B22514A08798E3404DD\
    EF9519B3CD3A431B302B0A6DF25F14374FE1356D6D51C245E485B576625E7EC6F44C42E9A637ED6B0BFF5CB6F406B7ED\
    EE386BFB5A899FA5AE9F24117C4B1FE649286651ECE45B3DC2007CB8A163BF0598DA48361C55D39A69163FA8FD24CF5F\
    83655D23DCA3AD961C62F356208552BB9ED529077096966D670C354E4ABC9804F1746C08CA18217C32905E462E36CE3B\
    E39E772C180E86039B2783A2EC07A28FB5C55DF06F4C52C9DE2BCBF6955817183995497CEA956AE515D2261898FA0510\
    15728E5A8AACAA68FFFFFFFFFFFFFFFF
    """)!

    struct KeyPair {
        let privateKey: BigUInt
        let publicKey: BigUInt
    }

    static func generate() -> KeyPair {
        let priv = BigUInt(bigEndian: CryptoPrimitives.randomBytes(256))
        return KeyPair(privateKey: priv, publicKey: BigUInt.modPow(BigUInt(2), priv, prime))
    }

    static func sharedSecret(privateKey: BigUInt, peerPublicKey: BigUInt) throws -> BigUInt {
        guard BigUInt.compare(peerPublicKey.limbs, [1]) > 0,
              BigUInt.compare(peerPublicKey.limbs, prime.limbs) < 0 else {
            throw DPTError.pairingFailed("invalid device public key")
        }
        return BigUInt.modPow(peerPublicKey, privateKey, prime)
    }
}
