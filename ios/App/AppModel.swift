import DPTCore
import Foundation
import SwiftUI

struct TransferItem: Identifiable {
    enum Kind { case upload, download }
    enum State: Equatable { case running, done, failed(String) }
    let id = UUID()
    let kind: Kind
    let name: String
    var state: State = .running
}

@MainActor
final class AppModel: ObservableObject {
    enum Tab { case library, transfers, settings }
    enum ConnectionState: Equatable { case unpaired, disconnected, connecting, connected }

    @Published var selectedTab: Tab = .library
    @Published var address: String = UserDefaults.standard.string(forKey: "deviceAddress") ?? ""
    @Published private(set) var credentials: DeviceCredentials?
    @Published private(set) var connection: ConnectionState = .unpaired
    @Published private(set) var battery: Int?
    @Published var transfers: [TransferItem] = []
    @Published var alertMessage: String?
    @Published var incomingFiles: [URL] = []
    /// Bumped after mutations so folder views reload.
    @Published private(set) var revision = 0

    let discovery = DeviceDiscovery()
    private let store = CredentialStore()
    private var client: DigitalPaperClient?
    private var rootFolderID: String?

    var isPaired: Bool { credentials != nil }
    var activeTransferCount: Int { transfers.filter { $0.state == .running }.count }

    init() {
        credentials = try? store.load()
        connection = credentials == nil ? .unpaired : .disconnected
    }

    // MARK: - Connection

    func startup() async {
        guard isPaired else { return }
        await connect()
    }

    func saveAddress(_ value: String) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed != address || client == nil else { return }
        address = trimmed
        UserDefaults.standard.set(trimmed, forKey: "deviceAddress")
        client = nil
        rootFolderID = nil
    }

    /// Connects using the saved address, falling back to Bonjour discovery when it fails.
    @discardableResult
    func connect() async -> Bool {
        guard let credentials else { connection = .unpaired; return false }
        connection = .connecting
        if !address.isEmpty, await tryConnect(address: address, credentials: credentials) { return true }
        if let found = await discovery.firstAddress(), found != address {
            if await tryConnect(address: found, credentials: credentials) {
                saveAddress(found)
                return true
            }
        }
        connection = .disconnected
        return false
    }

    private func tryConnect(address: String, credentials: DeviceCredentials) async -> Bool {
        do {
            let candidate = try DigitalPaperClient(address: address, credentials: credentials)
            let root = try await candidate.resolveFolderID(path: RemoteEntry.rootPath)
            if credentials.pinnedCertificateDER == nil, let cert = await candidate.observedCertificateDER {
                var updated = credentials
                updated.pinnedCertificateDER = cert
                try? store.save(updated)
                self.credentials = updated
            }
            client = candidate
            rootFolderID = root
            connection = .connected
            battery = try? await candidate.batteryLevel()
            return true
        } catch DPTError.untrustedDevice {
            alertMessage = DPTError.untrustedDevice.localizedDescription
            return false
        } catch {
            return false
        }
    }

    private func requireClient() async throws -> DigitalPaperClient {
        if let client { return client }
        guard isPaired else { throw DPTError.missingCredentials }
        guard await connect(), let client else {
            throw NSError(domain: "DPT", code: 0, userInfo: [NSLocalizedDescriptionKey: String(localized: "Cannot reach Digital Paper. Make sure it is on the same Wi-Fi network and awake.")])
        }
        return client
    }

    /// Runs a device call, dropping the cached client on network failure so the next call reconnects.
    private func withClient<T>(_ body: (DigitalPaperClient) async throws -> T) async throws -> T {
        let c = try await requireClient()
        do {
            return try await body(c)
        } catch let error as URLError {
            client = nil
            connection = .disconnected
            throw error
        }
    }

    // MARK: - Pairing

    func pair(address: String, progress: @escaping @Sendable (String) -> Void, pin: @escaping @Sendable () async throws -> String) async throws {
        let registrar = DeviceRegistrar(address: address, progress: progress)
        let newCredentials = try await registrar.register(pin: pin)
        try store.save(newCredentials)
        credentials = newCredentials
        saveAddress(address)
        client = nil
        await connect()
    }

    func importCredentials(from urls: [URL]) {
        var clientID: String?
        var keyPEM: String?
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
            if text.contains("PRIVATE KEY") { keyPEM = text } else { clientID = text.trimmingCharacters(in: .whitespacesAndNewlines) }
        }
        guard let clientID, !clientID.isEmpty, let keyPEM else {
            alertMessage = String(localized: "Select both deviceid.dat and privatekey.dat.")
            return
        }
        do {
            let imported = DeviceCredentials(clientID: clientID, privateKeyPEM: keyPEM)
            _ = try KeyEncoding.validate(privateKeyPEM: imported.privateKeyPEM)
            try store.save(imported)
            credentials = imported
            client = nil
            Task { await connect() }
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func forgetDevice() {
        store.delete()
        credentials = nil
        client = nil
        rootFolderID = nil
        battery = nil
        connection = .unpaired
    }

    // MARK: - Library

    func list(folder: RemoteEntry?) async throws -> [RemoteEntry] {
        try await withClient { c in
            let id: String
            if let folder { id = folder.entryID } else if let rootFolderID { id = rootFolderID } else {
                id = try await c.resolveFolderID(path: RemoteEntry.rootPath)
                rootFolderID = id
            }
            return try await c.listFolder(id: id).sorted {
                if $0.isFolder != $1.isFolder { return $0.isFolder }
                return $0.entryName.localizedStandardCompare($1.entryName) == .orderedAscending
            }
        }
    }

    func listAllFolders() async throws -> [RemoteEntry] {
        try await withClient { c in
            try await c.listAllFolders()
                .filter { $0.isFolder && $0.entryPath != RemoteEntry.rootPath }
                .sorted { $0.entryPath.localizedStandardCompare($1.entryPath) == .orderedAscending }
        }
    }

    func folderID(_ folder: RemoteEntry?) async throws -> String {
        if let folder { return folder.entryID }
        if let rootFolderID { return rootFolderID }
        return try await withClient { try await $0.resolveFolderID(path: RemoteEntry.rootPath) }
    }

    func perform(_ action: (DigitalPaperClient) async throws -> Void) async {
        do {
            try await withClient(action)
            revision += 1
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func createFolder(named name: String, in parent: RemoteEntry?) async {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        await perform { c in try await c.createFolder(name: trimmed, parentFolderID: try await self.folderID(parent)) }
    }

    func rename(_ entry: RemoteEntry, to name: String) async {
        var trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != entry.entryName else { return }
        if !entry.isFolder, !trimmed.lowercased().hasSuffix(".pdf") { trimmed += ".pdf" }
        await perform { try await $0.rename(entry: entry, to: trimmed) }
    }

    func delete(_ entry: RemoteEntry) async {
        await perform { c in
            if entry.isFolder { try await c.deleteFolder(id: entry.entryID) } else { try await c.deleteDocument(id: entry.entryID) }
        }
    }

    // MARK: - Transfers

    private func track<T>(_ kind: TransferItem.Kind, _ name: String, _ work: () async throws -> T) async -> T? {
        let item = TransferItem(kind: kind, name: name)
        transfers.insert(item, at: 0)
        func update(_ state: TransferItem.State) {
            if let i = transfers.firstIndex(where: { $0.id == item.id }) { transfers[i].state = state }
        }
        do {
            let result = try await work()
            update(.done)
            return result
        } catch {
            update(.failed(error.localizedDescription))
            return nil
        }
    }

    /// Downloads a document into the temporary directory and returns the local file URL.
    func downloadToTemporaryFile(_ entry: RemoteEntry) async -> URL? {
        await track(.download, entry.entryName) {
            let data = try await withClient { try await $0.download(documentID: entry.entryID) }
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Downloads", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let url = dir.appendingPathComponent(entry.entryName)
            try data.write(to: url, options: .atomic)
            return url
        }
    }

    func upload(urls: [URL], to folder: RemoteEntry?) async {
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let name = url.lastPathComponent
            _ = await track(.upload, name) {
                let data = try Data(contentsOf: url)
                let parent = try await folderID(folder)
                try await withClient { _ = try await $0.upload(fileName: name, data: data, parentFolderID: parent) }
            }
        }
        revision += 1
    }

    func clearFinishedTransfers() {
        transfers.removeAll { $0.state != .running }
    }

    // MARK: - Incoming files ("Open in Digital Paper")

    func receiveIncoming(url: URL) {
        guard url.isFileURL, url.pathExtension.lowercased() == "pdf" else { return }
        if !incomingFiles.contains(url) { incomingFiles.append(url) }
    }

    func clearIncoming() {
        let files = incomingFiles
        incomingFiles = []
        cleanupInboxFiles(files)
    }

    func uploadIncoming(to folder: RemoteEntry?) {
        let files = incomingFiles
        incomingFiles = []
        selectedTab = .transfers
        Task {
            await upload(urls: files, to: folder)
            cleanupInboxFiles(files)
        }
    }

    private func cleanupInboxFiles(_ urls: [URL]) {
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let inboxPath = docs.appendingPathComponent("Inbox", isDirectory: true).standardizedFileURL.path
        for url in urls where url.standardizedFileURL.path.hasPrefix(inboxPath) {
            try? FileManager.default.removeItem(at: url)
        }
    }
}
