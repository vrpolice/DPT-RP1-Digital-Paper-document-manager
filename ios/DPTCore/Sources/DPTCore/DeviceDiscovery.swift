import Foundation
import Network

public struct DiscoveredDevice: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public var address: String?
}

/// Bonjour browser for Digital Paper devices that also resolves each service to an IPv4 address.
@MainActor
public final class DeviceDiscovery: ObservableObject {
    @Published public private(set) var devices: [DiscoveredDevice] = []
    @Published public private(set) var isSearching = false
    @Published public private(set) var errorMessage: String?

    private var browsers: [NWBrowser] = []
    private var resolvers: [String: NWConnection] = [:]
    private let serviceTypes = ["_digitalpaper._tcp", "_dp_fujitsu._tcp"]

    public init() {}

    public func start() {
        stop()
        devices = []
        isSearching = true
        errorMessage = nil
        for type in serviceTypes {
            let browser = NWBrowser(for: .bonjour(type: type, domain: "local."), using: .tcp)
            browser.stateUpdateHandler = { [weak self] state in
                if case .failed(let error) = state {
                    Task { @MainActor in self?.errorMessage = error.localizedDescription }
                }
            }
            browser.browseResultsChangedHandler = { [weak self] results, _ in
                let endpoints = results.map(\.endpoint)
                Task { @MainActor in endpoints.forEach { self?.found($0) } }
            }
            browser.start(queue: .main)
            browsers.append(browser)
        }
    }

    public func stop() {
        browsers.forEach { $0.cancel() }
        browsers.removeAll()
        resolvers.values.forEach { $0.cancel() }
        resolvers.removeAll()
        isSearching = false
    }

    /// Searches for up to `timeout` seconds and returns the first resolved address.
    public func firstAddress(timeout: TimeInterval = 6) async -> String? {
        start()
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let address = devices.compactMap(\.address).first { stop(); return address }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        stop()
        return nil
    }

    private func found(_ endpoint: NWEndpoint) {
        guard case let .service(name, type, _, _) = endpoint else { return }
        let id = "\(type):\(name)"
        guard !devices.contains(where: { $0.id == id }) else { return }
        devices.append(DiscoveredDevice(id: id, name: name, address: nil))

        let parameters = NWParameters.tcp
        if let ip = parameters.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options { ip.version = .v4 }
        let connection = NWConnection(to: endpoint, using: parameters)
        resolvers[id] = connection
        connection.stateUpdateHandler = { [weak self, weak connection] state in
            guard case .ready = state,
                  case let .hostPort(host, _)? = connection?.currentPath?.remoteEndpoint else { return }
            var address = "\(host)"
            if let percent = address.firstIndex(of: "%") { address = String(address[..<percent]) }
            Task { @MainActor in
                guard let self else { return }
                if let index = self.devices.firstIndex(where: { $0.id == id }) { self.devices[index].address = address }
                self.resolvers[id]?.cancel()
                self.resolvers[id] = nil
            }
        }
        connection.start(queue: .main)
    }
}
