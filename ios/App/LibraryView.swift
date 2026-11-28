import DPTCore
import QuickLook
import SwiftUI
import UniformTypeIdentifiers

struct FolderView: View {
    @EnvironmentObject private var model: AppModel
    let folder: RemoteEntry?

    @State private var entries: [RemoteEntry] = []
    @State private var loading = false
    @State private var loadError: String?
    @State private var showImporter = false
    @State private var newFolderName = ""
    @State private var showNewFolder = false
    @State private var renaming: RemoteEntry?
    @State private var renameText = ""
    @State private var deleting: RemoteEntry?
    @State private var previewURL: URL?
    @State private var opening: String?

    var body: some View {
        content
            .navigationTitle(folder?.entryName ?? String(localized: "Digital Paper"))
            .toolbar { toolbar }
            .task(id: TaskKey(revision: model.revision, connection: model.connection)) { await load() }
            .refreshable { await load() }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.pdf], allowsMultipleSelection: true) { result in
                if case .success(let urls) = result { Task { await model.upload(urls: urls, to: folder) } }
            }
            .alert("New Folder", isPresented: $showNewFolder) {
                TextField("Folder name", text: $newFolderName)
                Button("Create") { Task { await model.createFolder(named: newFolderName, in: folder) } }
                Button("Cancel", role: .cancel) {}
            }
            .alert("Rename", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField("Name", text: $renameText)
                Button("Rename") { if let r = renaming { Task { await model.rename(r, to: renameText) } } }
                Button("Cancel", role: .cancel) {}
            }
            .confirmationDialog(deleteTitle, isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
                Button("Delete", role: .destructive) { if let d = deleting { Task { await model.delete(d) } } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This removes it from the Digital Paper and cannot be undone.")
            }
            .quickLookPreview($previewURL)
    }

    private struct TaskKey: Equatable { let revision: Int; let connection: AppModel.ConnectionState }

    private var deleteTitle: String {
        guard let d = deleting else { return "" }
        return String(localized: "Delete “\(d.entryName)”?")
    }

    @ViewBuilder private var content: some View {
        if !model.isPaired {
            ContentUnavailableView {
                Label("No Digital Paper Paired", systemImage: "link.badge.plus")
            } description: {
                Text("Pair your Digital Paper in Settings, or import credentials from your Mac.")
            } actions: {
                Button("Open Settings") { model.selectedTab = .settings }.buttonStyle(.borderedProminent)
            }
        } else if let loadError, entries.isEmpty {
            ContentUnavailableView {
                Label("Not Connected", systemImage: "wifi.exclamationmark")
            } description: {
                Text(loadError)
            } actions: {
                Button("Retry") { Task { await load() } }.buttonStyle(.borderedProminent)
            }
        } else {
            List {
                ForEach(entries) { entry in row(entry) }
            }
            .overlay {
                if loading && entries.isEmpty { ProgressView("Connecting…") }
                else if !loading && entries.isEmpty { ContentUnavailableView("Empty Folder", systemImage: "folder") }
            }
        }
    }

    @ViewBuilder private func row(_ entry: RemoteEntry) -> some View {
        Group {
            if entry.isFolder {
                NavigationLink { FolderView(folder: entry) } label: { EntryRow(entry: entry, busy: false) }
            } else {
                Button { Task { await open(entry) } } label: { EntryRow(entry: entry, busy: opening == entry.id) }
                    .foregroundStyle(.primary)
            }
        }
        .swipeActions(edge: .trailing) {
            Button("Delete", systemImage: "trash", role: .destructive) { deleting = entry }
            Button("Rename", systemImage: "pencil") { startRename(entry) }.tint(.orange)
        }
        .contextMenu {
            if !entry.isFolder {
                Button("Open", systemImage: "doc.viewfinder") { Task { await open(entry) } }
            }
            Button("Rename", systemImage: "pencil") { startRename(entry) }
            Button("Delete", systemImage: "trash", role: .destructive) { deleting = entry }
        }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        if model.isPaired {
            ToolbarItem(placement: .topBarLeading) { ConnectionBadge() }
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("Upload PDFs", systemImage: "square.and.arrow.up") { showImporter = true }
                    Button("New Folder", systemImage: "folder.badge.plus") { newFolderName = ""; showNewFolder = true }
                } label: { Image(systemName: "plus") }
                .disabled(model.connection != .connected)
            }
        }
    }

    private func startRename(_ entry: RemoteEntry) {
        renameText = entry.isFolder ? entry.entryName : (entry.entryName as NSString).deletingPathExtension
        renaming = entry
    }

    private func load() async {
        guard model.isPaired, model.connection != .connecting else { return }
        loading = true
        defer { loading = false }
        do {
            entries = try await model.list(folder: folder)
            loadError = nil
        } catch {
            if (error as? URLError)?.code == .cancelled || error is CancellationError { return }
            loadError = error.localizedDescription
        }
    }

    private func open(_ entry: RemoteEntry) async {
        guard opening == nil else { return }
        opening = entry.id
        defer { opening = nil }
        previewURL = await model.downloadToTemporaryFile(entry)
    }
}

private struct EntryRow: View {
    let entry: RemoteEntry
    let busy: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: entry.isFolder ? "folder.fill" : "doc.richtext")
                .font(.title2)
                .foregroundStyle(entry.isFolder ? Color.accentColor : .red)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.entryName).lineLimit(2)
                if !entry.isFolder {
                    HStack(spacing: 8) {
                        if let size = entry.fileSize { Text(ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)) }
                        if let date = entry.modifiedDate { Text(date, style: .date) }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if busy { ProgressView() }
        }
        .contentShape(Rectangle())
    }
}

struct ConnectionBadge: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        switch model.connection {
        case .connected:
            HStack(spacing: 4) {
                Image(systemName: "circle.fill").foregroundStyle(.green).font(.system(size: 8))
                if let battery = model.battery { Text("\(battery)%").font(.caption).monospacedDigit() }
            }
        case .connecting:
            ProgressView()
        case .disconnected, .unpaired:
            Button { Task { await model.connect() } } label: {
                Image(systemName: "wifi.exclamationmark").foregroundStyle(.orange)
            }
        }
    }
}

struct TransfersView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        List(model.transfers) { item in
            HStack(spacing: 12) {
                Image(systemName: item.kind == .upload ? "arrow.up.doc" : "arrow.down.doc").font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name).lineLimit(2)
                    switch item.state {
                    case .running: Text(item.kind == .upload ? "Uploading…" : "Downloading…").font(.caption).foregroundStyle(.secondary)
                    case .done: Text("Completed").font(.caption).foregroundStyle(.green)
                    case .failed(let message): Text(message).font(.caption).foregroundStyle(.red)
                    }
                }
                Spacer()
                if item.state == .running { ProgressView() }
            }
        }
        .overlay {
            if model.transfers.isEmpty {
                ContentUnavailableView("No Transfers", systemImage: "arrow.up.arrow.down",
                                       description: Text("Upload PDFs from the library, or open a PDF in Digital Paper from another app."))
            }
        }
        .navigationTitle("Transfers")
        .toolbar {
            if model.transfers.contains(where: { $0.state != .running }) {
                Button("Clear") { model.clearFinishedTransfers() }
            }
        }
    }
}
