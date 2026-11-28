import Foundation
import Security

/// HTTPS client for the Digital Paper REST API on port 8443.
public actor DigitalPaperClient {
    public let address: String
    private let baseURL: URL
    private let credentials: DeviceCredentials
    private let trust: CertificateTrust
    private let session: URLSession
    private var cookie: String?

    public init(address: String, credentials: DeviceCredentials) throws {
        let host = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty, let url = URL(string: "https://\(host):8443/") else { throw DPTError.invalidAddress }
        self.address = host
        baseURL = url
        self.credentials = credentials
        trust = CertificateTrust(pinned: credentials.pinnedCertificateDER)
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 600
        config.httpShouldSetCookies = false
        session = URLSession(configuration: config, delegate: trust, delegateQueue: nil)
    }

    /// The device certificate seen on this connection (to be pinned when nothing was pinned yet).
    public var observedCertificateDER: Data? { trust.observed }

    // MARK: - API

    public func resolveFolderID(path: String) async throws -> String {
        let encoded = path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path
        let json = try await jsonObject("resolve/entry/path/\(encoded)")
        guard let id = json["entry_id"] as? String else { throw DPTError.invalidResponse }
        return id
    }

    public func listFolder(id: String) async throws -> [RemoteEntry] {
        let data = try await send("folders/\(id)/entries")
        return try JSONDecoder().decode(EntryListResponse.self, from: data).entryList
    }

    public func listAllFolders() async throws -> [RemoteEntry] {
        let data = try await send("documents2?entry_type=all")
        return try JSONDecoder().decode(EntryListResponse.self, from: data).entryList.filter(\.isFolder)
    }

    public func download(documentID: String) async throws -> Data {
        try await send("documents/\(documentID)/file")
    }

    @discardableResult
    public func upload(fileName: String, data: Data, parentFolderID: String) async throws -> String {
        let created = try await jsonObject("documents2", method: "POST",
                                           json: ["file_name": fileName, "parent_folder_id": parentFolderID, "document_source": ""])
        guard let documentID = created["document_id"] as? String else { throw DPTError.invalidResponse }
        let boundary = "dpt-\(UUID().uuidString)"
        let quoted = fileName.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "document.pdf"
        var body = Data()
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(quoted)\"\r\nContent-Type: application/octet-stream\r\n\r\n".utf8))
        body.append(data)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        _ = try await send("documents/\(documentID)/file", method: "PUT", body: body,
                           contentType: "multipart/form-data; boundary=\(boundary)")
        return documentID
    }

    public func deleteDocument(id: String) async throws {
        _ = try await send("documents/\(id)", method: "DELETE")
    }

    public func deleteFolder(id: String) async throws {
        _ = try await send("folders/\(id)", method: "DELETE")
    }

    public func createFolder(name: String, parentFolderID: String) async throws {
        _ = try await jsonObject("folders2", method: "POST", json: ["folder_name": name, "parent_folder_id": parentFolderID])
    }

    public func rename(entry: RemoteEntry, to name: String) async throws {
        let (path, key) = entry.isFolder ? ("folders/\(entry.entryID)", "folder_name") : ("documents/\(entry.entryID)", "file_name")
        _ = try await jsonObject(path, method: "PUT", json: [key: name])
    }

    public func move(entry: RemoteEntry, toFolderID folderID: String) async throws {
        let path = entry.isFolder ? "folders/\(entry.entryID)" : "documents/\(entry.entryID)"
        _ = try await jsonObject(path, method: "PUT", json: ["parent_folder_id": folderID])
    }

    /// Battery percentage if the device reports it.
    public func batteryLevel() async throws -> Int? {
        let json = try await jsonObject("system/status/battery")
        if let n = json["level"] as? Int { return n }
        if let s = json["level"] as? String { return Int(s) }
        return nil
    }

    // MARK: - Transport

    private func authenticate() async throws {
        let (nonceData, _) = try await perform(path: "auth/nonce/\(credentials.clientID)", method: "GET", body: nil, contentType: nil, authenticated: false)
        guard let nonceJSON = try JSONSerialization.jsonObject(with: nonceData) as? [String: Any],
              let nonce = nonceJSON["nonce"] as? String else { throw DPTError.invalidResponse }
        let key = try KeyEncoding.privateKey(fromPEM: credentials.privateKeyPEM)
        var error: Unmanaged<CFError>?
        guard let signature = SecKeyCreateSignature(key, .rsaSignatureMessagePKCS1v15SHA256, Data(nonce.utf8) as CFData, &error) as Data? else {
            throw DPTError.invalidPrivateKey
        }
        let body = try JSONSerialization.data(withJSONObject: ["client_id": credentials.clientID, "nonce_signed": signature.base64EncodedString()])
        let (_, response) = try await perform(path: "auth", method: "PUT", body: body, contentType: "application/json", authenticated: false)
        guard let header = response.value(forHTTPHeaderField: "Set-Cookie"),
              let pair = header.split(separator: ";").first,
              pair.contains("=") else { throw DPTError.authenticationFailed }
        cookie = String(pair).trimmingCharacters(in: .whitespaces)
    }

    private func jsonObject(_ path: String, method: String = "GET", json: [String: String]? = nil) async throws -> [String: Any] {
        let body = try json.map { try JSONSerialization.data(withJSONObject: $0) }
        let data = try await send(path, method: method, body: body, contentType: json == nil ? nil : "application/json")
        if data.isEmpty { return [:] }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }

    private func send(_ path: String, method: String = "GET", body: Data? = nil, contentType: String? = nil) async throws -> Data {
        if cookie == nil { try await authenticate() }
        do {
            return try await perform(path: path, method: method, body: body, contentType: contentType, authenticated: true).0
        } catch DPTError.authenticationFailed {
            cookie = nil
            try await authenticate()
            return try await perform(path: path, method: method, body: body, contentType: contentType, authenticated: true).0
        }
    }

    private func perform(path: String, method: String, body: Data?, contentType: String?, authenticated: Bool) async throws -> (Data, HTTPURLResponse) {
        guard let url = URL(string: path, relativeTo: baseURL) else { throw DPTError.invalidAddress }
        var request = URLRequest(url: url)
        request.httpMethod = method
        if let contentType { request.setValue(contentType, forHTTPHeaderField: "Content-Type") }
        if authenticated, let cookie { request.setValue(cookie, forHTTPHeaderField: "Cookie") }
        let data: Data
        let response: URLResponse
        do {
            if let body {
                (data, response) = try await session.upload(for: request, from: body)
            } else {
                (data, response) = try await session.data(for: request)
            }
        } catch {
            if trust.mismatch { throw DPTError.untrustedDevice }
            throw error
        }
        guard let http = response as? HTTPURLResponse else { throw DPTError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            if http.statusCode == 401 { throw DPTError.authenticationFailed }
            let message = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["message"] as? String
            throw DPTError.deviceError(http.statusCode, message)
        }
        return (data, http)
    }
}

/// Trust-on-first-use pinning. The device serves a self-signed certificate, so system validation
/// cannot succeed; the leaf certificate is pinned after the first successful authenticated connection.
final class CertificateTrust: NSObject, URLSessionDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private let pinned: Data?
    private var _observed: Data?
    private var _mismatch = false

    init(pinned: Data?) { self.pinned = pinned }

    var observed: Data? { lock.withLock { _observed } }
    var mismatch: Bool { lock.withLock { _mismatch } }

    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let serverTrust = challenge.protectionSpace.serverTrust,
              let chain = SecTrustCopyCertificateChain(serverTrust) as? [SecCertificate],
              let leaf = chain.first else {
            completionHandler(.performDefaultHandling, nil)
            return
        }
        let der = SecCertificateCopyData(leaf) as Data
        lock.withLock { _observed = der }
        if let pinned, pinned != der {
            lock.withLock { _mismatch = true }
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }
        completionHandler(.useCredential, URLCredential(trust: serverTrust))
    }
}
