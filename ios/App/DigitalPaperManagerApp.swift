import DPTCore
import SwiftUI

@main
struct DigitalPaperManagerApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .onOpenURL { model.receiveIncoming(url: $0) }
                .task { await model.startup() }
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        TabView(selection: $model.selectedTab) {
            NavigationStack { FolderView(folder: nil) }
                .tabItem { Label("Library", systemImage: "doc.text") }
                .tag(AppModel.Tab.library)
            NavigationStack { TransfersView() }
                .tabItem { Label("Transfers", systemImage: "arrow.up.arrow.down") }
                .badge(model.activeTransferCount)
                .tag(AppModel.Tab.transfers)
            NavigationStack { SettingsView() }
                .tabItem { Label("Settings", systemImage: "gearshape") }
                .tag(AppModel.Tab.settings)
        }
        .alert("Error", isPresented: Binding(get: { model.alertMessage != nil }, set: { if !$0 { model.alertMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.alertMessage ?? "")
        }
        .sheet(isPresented: Binding(get: { !model.incomingFiles.isEmpty }, set: { if !$0 { model.clearIncoming() } })) {
            IncomingUploadSheet()
        }
    }
}

private struct IncomingUploadSheet: View {
    @EnvironmentObject private var model: AppModel
    @State private var folders: [RemoteEntry] = []
    @State private var selectedFolderID: String?
    @State private var loading = true
    @State private var loadError: String?

    private var selectedFolder: RemoteEntry? {
        folders.first { $0.entryID == selectedFolderID }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Files") {
                    ForEach(model.incomingFiles, id: \.self) { url in
                        Label(url.lastPathComponent, systemImage: "doc.richtext")
                            .lineLimit(2)
                    }
                }
                Section("Destination Folder") {
                    folderRow(title: RemoteEntry.rootPath, depth: 0, isSelected: selectedFolderID == nil) {
                        selectedFolderID = nil
                    }
                    if loading {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Loading folders…").foregroundStyle(.secondary)
                        }
                    } else if let loadError {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(loadError).font(.caption).foregroundStyle(.red)
                            Button("Retry") { Task { await loadFolders() } }
                        }
                    } else {
                        ForEach(folders) { folder in
                            let depth = max(0, folder.entryPath.split(separator: "/").count - 1)
                            folderRow(title: displayPath(folder.entryPath), depth: depth, isSelected: selectedFolderID == folder.entryID) {
                                selectedFolderID = folder.entryID
                            }
                        }
                    }
                }
            }
            .navigationTitle("Upload to Digital Paper")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { model.clearIncoming() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Upload") { model.uploadIncoming(to: selectedFolder) }
                        .disabled(!model.isPaired)
                }
            }
            .task { await loadFolders() }
        }
    }

    private func folderRow(title: String, depth: Int, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Label(title, systemImage: "folder")
                    .padding(.leading, CGFloat(min(depth, 4)) * 12)
                    .foregroundStyle(.primary)
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                }
            }
        }
    }

    private func displayPath(_ path: String) -> String {
        let prefix = RemoteEntry.rootPath + "/"
        return path.hasPrefix(prefix) ? String(path.dropFirst(prefix.count)) : path
    }

    private func loadFolders() async {
        loading = true
        loadError = nil
        defer { loading = false }
        do {
            folders = try await model.listAllFolders()
        } catch {
            loadError = error.localizedDescription
        }
    }
}
