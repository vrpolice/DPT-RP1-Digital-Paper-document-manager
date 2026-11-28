import Foundation
import Security

/// Implements the Digital Paper Wi-Fi pairing handshake (port 8080), compatible with dpt-rp1-py `register`.
public struct DeviceRegistrar: Sendable {
    public let address: String
    public var progress: (@Sendable (String) -> Void)?

    public init(address: String, progress: (@Sendable (String) -> Void)? = nil) {
        self.address = address.trimmingCharacters(in: .whitespacesAndNewlines)
        self.progress = progress
    }

    /// - Parameter pin: called once the device displays its PIN; return the PIN typed by the user.
    public func register(pin: @Sendable () async throws -> String) async throws -> DeviceCredentials {
        guard !address.isEmpty, URL(string: "http://\(address):8080/") != nil else { throw DPTError.invalidAddress }
        let b64 = { (d: Data) in d.base64EncodedString() }
        let hmac = { (key: Data, parts: [Data]) in CryptoPrimitives.hmacSHA256(key: key, parts.reduce(Data(), +)) }

        progress?("Preparing device…")
        _ = try? await call("PUT", "/register/cleanup")

        progress?("Requesting PIN…")
        let m1 = try await call("POST", "/register/pin")
        let n1 = try field(m1, "a"), mac = try field(m1, "b")
        // Keep the exact raw bytes of yb (Java BigInteger may include a leading 0x00 sign byte).
        let yb = try field(m1, "c")
        let ybInt = BigUInt(bigEndian: yb)

        progress?("Exchanging keys…")
        let dh = DiffieHellman.generate()
        let n2 = CryptoPrimitives.randomBytes(16)
        let ya = Data([0]) + dh.publicKey.bigEndianBytes(count: 256)
        let zz = try DiffieHellman.sharedSecret(privateKey: dh.privateKey, peerPublicKey: ybInt).bigEndianBytes(count: 256)

        let derived = CryptoPrimitives.pbkdf2SHA256(password: zz, salt: n1 + mac + n2, iterations: 10_000, length: 48)
        let authKey = Data(derived.prefix(32))
        let keyWrapKey = Data(derived.suffix(16))

        let m2hmac = hmac(authKey, [n1, mac, yb, n1, n2, mac, ya])
        let m3 = try await call("POST", "/register/hash", body: ["a": b64(n1), "b": b64(n2), "c": b64(mac), "d": b64(ya), "e": b64(m2hmac)])
        guard try field(m3, "a") == n2 else { throw DPTError.pairingFailed("nonce mismatch") }
        let eHash = try field(m3, "b"), m3hmac = try field(m3, "e")
        guard hmac(authKey, [n1, n2, mac, ya, m2hmac, n2, eHash]) == m3hmac else {
            throw DPTError.pairingFailed("device signature mismatch")
        }

        let pinValue = try await pin().trimmingCharacters(in: .whitespacesAndNewlines)
        progress?("Verifying PIN…")
        let psk = hmac(authKey, [Data(pinValue.utf8)])
        let rs = CryptoPrimitives.randomBytes(16)
        let rHash = hmac(authKey, [rs, psk, yb, ya])
        let wrappedRs = try CryptoPrimitives.wrap(rs, authKey: authKey, keyWrapKey: keyWrapKey)
        let m4hmac = hmac(authKey, [n2, eHash, m3hmac, n1, rHash, wrappedRs])
        let m5 = try await call("POST", "/register/ca", body: ["a": b64(n1), "b": b64(rHash), "d": b64(wrappedRs), "e": b64(m4hmac)])
        guard try field(m5, "a") == n2 else { throw DPTError.pairingFailed("nonce mismatch") }
        let wrappedEsCert = try field(m5, "d"), m5hmac = try field(m5, "e")
        guard hmac(authKey, [n1, rHash, wrappedRs, m4hmac, n2, wrappedEsCert]) == m5hmac else {
            throw DPTError.pairingFailed("wrong PIN or device signature mismatch")
        }
        let esCert = try CryptoPrimitives.unwrap(wrappedEsCert, authKey: authKey, keyWrapKey: keyWrapKey)
        guard hmac(authKey, [esCert.prefix(16), psk, yb, ya]) == eHash else {
            throw DPTError.pairingFailed("wrong PIN")
        }

        progress?("Generating keys…")
        let (privatePEM, publicPEM) = try generateRSAKeyPair()
        let clientID = UUID().uuidString.lowercased()
        let wrappedID = try CryptoPrimitives.wrap(Data(clientID.utf8) + Data(publicPEM.utf8), authKey: authKey, keyWrapKey: keyWrapKey)
        let m6hmac = hmac(authKey, [n2, wrappedEsCert, m5hmac, n1, wrappedID])

        progress?("Registering…")
        _ = try await call("POST", "/register", body: ["a": b64(n1), "d": b64(wrappedID), "e": b64(m6hmac)])
        _ = try? await call("PUT", "/register/cleanup")
        return DeviceCredentials(clientID: clientID, privateKeyPEM: privatePEM)
    }

    private func generateRSAKeyPair() throws -> (privatePEM: String, publicPEM: String) {
        let attributes: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeySizeInBits as String: 2048,
            kSecAttrIsPermanent as String: false
        ]
        var error: Unmanaged<CFError>?
        guard let privateKey = SecKeyCreateRandomKey(attributes as CFDictionary, &error),
              let publicKey = SecKeyCopyPublicKey(privateKey),
              let privDER = SecKeyCopyExternalRepresentation(privateKey, &error) as Data?,
              let pubDER = SecKeyCopyExternalRepresentation(publicKey, &error) as Data? else {
            throw DPTError.pairingFailed("RSA key generation failed")
        }
        return (KeyEncoding.pem(privDER, label: "RSA PRIVATE KEY"),
                KeyEncoding.pem(KeyEncoding.subjectPublicKeyInfo(pkcs1: pubDER), label: "PUBLIC KEY"))
    }

    private func field(_ json: [String: Any], _ key: String) throws -> Data {
        guard let s = json[key] as? String, let d = Data(base64Encoded: s) else {
            throw DPTError.pairingFailed("missing field \(key)")
        }
        return d
    }

    private func call(_ method: String, _ path: String, body: [String: String]? = nil) async throws -> [String: Any] {
        var request = URLRequest(url: URL(string: "http://\(address):8080\(path)")!, timeoutInterval: 30)
        request.httpMethod = method
        if let body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw DPTError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            let text = String(data: data, encoding: .utf8) ?? ""
            throw DPTError.deviceError(http.statusCode, "\(path) \(text)".trimmingCharacters(in: .whitespaces))
        }
        if data.isEmpty { return [:] }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }
}
