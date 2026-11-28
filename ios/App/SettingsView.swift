import DPTCore
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var addressText = ""
    @State private var showPairing = false
    @State private var showImport = false
    @State private var confirmForget = false

    var body: some View {
        Form {
            Section {
                TextField("IP address, e.g. 192.168.1.20", text: $addressText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.numbersAndPunctuation)
                    .onSubmit { model.saveAddress(addressText) }
                if model.isPaired {
                    Button("Connect") {
                        model.saveAddress(addressText)
                        Task { await model.connect() }
                    }
                    .disabled(model.connection == .connecting)
                }
                LabeledContent("Status") { statusText }
            } header: {
                Text("Device Address")
            } footer: {
                Text("If the address changes, the app searches the local network automatically.")
            }

            DiscoverySection(discovery: model.discovery) { address in
                addressText = address
                model.saveAddress(address)
                if model.isPaired { Task { await model.connect() } }
            }

            Section {
                Button("Pair with Digital Paper", systemImage: "link") {
                    model.saveAddress(addressText)
                    showPairing = true
                }
                .disabled(addressText.trimmingCharacters(in: .whitespaces).isEmpty)
                Button("Import Credentials from Mac", systemImage: "key") { showImport = true }
                if model.isPaired {
                    Button("Forget This Device", systemImage: "trash", role: .destructive) { confirmForget = true }
                }
            } header: {
                Text("Pairing")
            } footer: {
                Text("To import, copy deviceid.dat and privatekey.dat from ~/.dptrp1 on your Mac to the Files app, then select both files.")
            }

            Section("Privacy") {
                Text("Files, device addresses, and credentials stay on this iPhone. The app talks only to your Digital Paper on the local network and contains no analytics or tracking.")
                    .font(.footnote)
            }

            Section {
                LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "-")
            } footer: {
                Text("Independent community project. Not affiliated with or endorsed by Sony.")
            }
        }
        .navigationTitle("Settings")
        .onAppear { addressText = model.address }
        .onChange(of: model.address) { _, new in addressText = new }
        .sheet(isPresented: $showPairing) { PairingView(address: addressText) }
        .fileImporter(isPresented: $showImport, allowedContentTypes: [.data, .item], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { model.importCredentials(from: urls) }
        }
        .confirmationDialog("Forget this Digital Paper?", isPresented: $confirmForget, titleVisibility: .visible) {
            Button("Forget", role: .destructive) { model.forgetDevice() }
        } message: {
            Text("The saved credentials will be deleted from this iPhone. You will need to pair again.")
        }
    }

    @ViewBuilder private var statusText: some View {
        switch model.connection {
        case .unpaired: Text("Not paired").foregroundStyle(.secondary)
        case .disconnected: Text("Not connected").foregroundStyle(.orange)
        case .connecting: Text("Connecting…").foregroundStyle(.secondary)
        case .connected: Text("Connected").foregroundStyle(.green)
        }
    }
}

private struct DiscoverySection: View {
    @ObservedObject var discovery: DeviceDiscovery
    let select: (String) -> Void

    var body: some View {
        Section {
            Button(discovery.isSearching ? "Stop Searching" : "Search Local Network",
                   systemImage: discovery.isSearching ? "stop.circle" : "antenna.radiowaves.left.and.right") {
                discovery.isSearching ? discovery.stop() : discovery.start()
            }
            ForEach(discovery.devices) { device in
                Button { if let a = device.address { select(a) } } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(device.name).foregroundStyle(.primary)
                            Text(device.address ?? String(localized: "Resolving…")).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if device.address == nil { ProgressView() }
                    }
                }
                .disabled(device.address == nil)
            }
            if let error = discovery.errorMessage {
                Text(error).font(.caption).foregroundStyle(.red)
            }
        } header: {
            Text("Discovery")
        }
    }
}

/// Bridges the async pairing flow (which waits for a PIN) with SwiftUI input.
@MainActor
final class PairingSession: ObservableObject {
    enum Phase: Equatable { case instructions, working, needsPIN, success, failed(String) }
    @Published var phase: Phase = .instructions
    @Published var status = ""
    private var pinContinuation: CheckedContinuation<String, Error>?

    func requestPIN() async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            pinContinuation = continuation
            phase = .needsPIN
        }
    }

    func submit(pin: String) {
        phase = .working
        pinContinuation?.resume(returning: pin)
        pinContinuation = nil
    }

    func cancel() {
        pinContinuation?.resume(throwing: DPTError.cancelled)
        pinContinuation = nil
    }
}

struct PairingView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let address: String
    @StateObject private var session = PairingSession()
    @State private var pin = ""
    @State private var task: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            Form {
                switch session.phase {
                case .instructions:
                    Section {
                        Label("Connect this iPhone and the Digital Paper to the same Wi-Fi network.", systemImage: "wifi")
                        Label("On the Digital Paper, turn Wi-Fi off and on again, then start pairing within a few minutes.", systemImage: "arrow.clockwise")
                        Label("A PIN will appear on the Digital Paper screen.", systemImage: "number")
                    } header: {
                        Text("Before you start")
                    } footer: {
                        Text("Device: \(address)")
                    }
                    Button("Start Pairing") { start() }
                case .working:
                    HStack { ProgressView(); Text(session.status).padding(.leading, 8) }
                case .needsPIN:
                    Section {
                        TextField("PIN", text: $pin)
                            .keyboardType(.numberPad)
                            .font(.title2.monospacedDigit())
                        Button("Continue") { session.submit(pin: pin) }
                            .disabled(pin.trimmingCharacters(in: .whitespaces).isEmpty)
                    } header: {
                        Text("Enter the PIN shown on the Digital Paper")
                    }
                case .success:
                    Label("Paired successfully.", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    Button("Done") { dismiss() }
                case .failed(let message):
                    Label(message, systemImage: "xmark.octagon.fill").foregroundStyle(.red)
                    Button("Try Again") { pin = ""; session.phase = .instructions }
                }
            }
            .navigationTitle("Pair Digital Paper")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { session.cancel(); task?.cancel(); dismiss() }
                }
            }
            .interactiveDismissDisabled(session.phase == .working || session.phase == .needsPIN)
        }
    }

    private func start() {
        session.phase = .working
        session.status = String(localized: "Connecting…")
        let session = self.session
        task = Task {
            do {
                try await model.pair(
                    address: address,
                    progress: { text in Task { @MainActor in session.status = String(localized: String.LocalizationValue(text)) } },
                    pin: { try await session.requestPIN() })
                session.phase = .success
            } catch {
                session.phase = .failed(error.localizedDescription)
            }
        }
    }
}
