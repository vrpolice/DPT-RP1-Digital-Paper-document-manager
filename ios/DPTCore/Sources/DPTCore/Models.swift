import Foundation

/// Credentials produced by pairing (or imported from dpt-rp1-py's deviceid.dat / privatekey.dat).
public struct DeviceCredentials: Codable, Equatable, Sendable {
    public var clientID: String
    public var privateKeyPEM: String
    /// Leaf certificate of the device's HTTPS server, pinned on first successful connection.
    public var pinnedCertificateDER: Data?

    public init(clientID: String, privateKeyPEM: String, pinnedCertificateDER: Data? = nil) {
        self.clientID = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        self.privateKeyPEM = privateKeyPEM.trimmingCharacters(in: .whitespacesAndNewlines)
        self.pinnedCertificateDER = pinnedCertificateDER
    }
}

public struct RemoteEntry: Decodable, Identifiable, Hashable, Sendable {
    public let entryID: String
    public let entryName: String
    public let entryPath: String
    public let entryType: String
    public let fileSize: Int?
    public let modifiedDate: Date?

    public var id: String { entryID }
    public var isFolder: Bool { entryType == "folder" }
    public var isPDF: Bool { !isFolder && entryName.lowercased().hasSuffix(".pdf") }

    enum CodingKeys: String, CodingKey {
        case entryID = "entry_id"
        case entryName = "entry_name"
        case entryPath = "entry_path"
        case entryType = "entry_type"
        case fileSize = "file_size"
        case modifiedDate = "modified_date"
    }

    public init(entryID: String, entryName: String, entryPath: String, entryType: String, fileSize: Int? = nil, modifiedDate: Date? = nil) {
        self.entryID = entryID
        self.entryName = entryName
        self.entryPath = entryPath
        self.entryType = entryType
        self.fileSize = fileSize
        self.modifiedDate = modifiedDate
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        entryID = try c.decode(String.self, forKey: .entryID)
        entryName = try c.decode(String.self, forKey: .entryName)
        entryPath = try c.decodeIfPresent(String.self, forKey: .entryPath) ?? entryName
        entryType = try c.decode(String.self, forKey: .entryType)
        if let n = try? c.decodeIfPresent(Int.self, forKey: .fileSize) {
            fileSize = n
        } else if let s = try? c.decodeIfPresent(String.self, forKey: .fileSize) {
            fileSize = Int(s)
        } else {
            fileSize = nil
        }
        if let s = try? c.decodeIfPresent(String.self, forKey: .modifiedDate) {
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            modifiedDate = f.date(from: s) ?? ISO8601DateFormatter().date(from: s)
        } else {
            modifiedDate = nil
        }
    }

    public static let rootPath = "Document"
}

struct EntryListResponse: Decodable {
    let entryList: [RemoteEntry]
    enum CodingKeys: String, CodingKey { case entryList = "entry_list" }
}

public enum DPTError: LocalizedError, Equatable {
    case invalidAddress
    case missingCredentials
    case invalidPrivateKey
    case untrustedDevice
    case authenticationFailed
    case invalidResponse
    case deviceError(Int, String?)
    case pairingFailed(String)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .invalidAddress: return String(localized: "The device address is invalid.")
        case .missingCredentials: return String(localized: "Pair this Digital Paper before connecting.")
        case .invalidPrivateKey: return String(localized: "The saved private key is invalid.")
        case .untrustedDevice: return String(localized: "The Digital Paper certificate changed since pairing.")
        case .authenticationFailed: return String(localized: "Authentication failed. Pair the device again.")
        case .invalidResponse: return String(localized: "Digital Paper returned an invalid response.")
        case .deviceError(let status, let message): return "Digital Paper error \(status)\(message.map { ": \($0)" } ?? "")"
        case .pairingFailed(let reason): return String(localized: "Pairing failed:") + " " + reason
        case .cancelled: return String(localized: "Cancelled.")
        }
    }
}
