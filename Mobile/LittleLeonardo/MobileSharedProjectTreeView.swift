import SwiftUI
import LeonardoSync
import LeonardoCore
import LeonardoSyncUI

enum MobileSharedFileStatus: Equatable {
    case downloading, failed, availableOffline, offlinePending, cached, remote

    static func resolve(isDownloading: Bool, hasFailed: Bool, isAvailableOffline: Bool,
                        isRetained: Bool, isDownloaded: Bool) -> Self {
        if isDownloading { return .downloading }
        if hasFailed { return .failed }
        if isAvailableOffline { return .availableOffline }
        if isRetained { return .offlinePending }
        return isDownloaded ? .cached : .remote
    }
}
struct MobileSharedHostDisclosureRow: View {
    @Bindable var library: MobileLibrary
    let connection: MobileDirectConnection
    let descriptors: [SharedProjectDescriptor]
    let openFile: (SharedProjectDescriptor, RemoteFileEntry) -> Void
    @State private var presentedSheet: MobileHostSheet?
    @State private var pendingDisconnect: MobileDirectConnection?
    private var spanish: Bool { MobileErrorNotice.isSpanishLanguage(Locale.preferredLanguages.first) }
    private var disconnectTitle: String { spanish ? "Desvincular Mac" : "Disconnect Mac" }

    var body: some View {
        DisclosureGroup {
            if descriptors.isEmpty {
                Text("No hay proyectos compartidos visibles en este dispositivo.")
                    .font(.subheadline).foregroundStyle(MobileClassic.secondary)
            }
            ForEach(descriptors) { descriptor in
                projectRow(descriptor)
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "laptopcomputer")
                    .font(.title3).foregroundStyle(MobileClassic.heading)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(connection.visibleDisplayName)
                        .font(.headline).foregroundStyle(MobileClassic.heading)
                    if connection.showsEndpointAddressInHostRow {
                        Text(connection.endpointAddress)
                            .font(.caption2.monospaced()).foregroundStyle(MobileClassic.secondary)
                    }
                    let visibleProjectIDs = connection.projectIDs.subtracting(library.projectLifecycle.deletedProjectIDs)
                    let pendingCount = visibleProjectIDs.subtracting(connection.ignoredProjectIDs)
                        .subtracting(connection.acceptedProjectIDs).count
                    let totalCount = visibleProjectIDs.count
                    Text(totalCount == 0 ? (spanish ? "Sin proyectos visibles" : "No visible projects") :
                         "\(totalCount) \(totalCount == 1 ? "proyecto" : "proyectos") · \(pendingCount) por revisar")
                        .font(.caption).foregroundStyle(MobileClassic.secondary)
                }
                Menu {
                    Button("Cambiar nombre", systemImage: "pencil") {
                        presentedSheet = .rename
                    }
                    Button("Detalles de conexión", systemImage: "network") {
                        presentedSheet = .details
                    }
                    Button(disconnectTitle, systemImage: "link.badge.minus", role: .destructive) {
                        pendingDisconnect = connection
                    }
                    .disabled(library.connecting)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(MobileClassic.secondary)
                        .frame(width: 36, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Acciones de \(connection.visibleDisplayName)")
                .accessibilityIdentifier("shared-host-menu-\(connection.connectionID)")
            }
        }
        .alert(disconnectTitle, isPresented: Binding(
            get: { pendingDisconnect != nil },
            set: { if !$0 { pendingDisconnect = nil } }
        ), presenting: pendingDisconnect) { selected in
            Button(spanish ? "Cancelar" : "Cancel", role: .cancel) {}
            Button(disconnectTitle, role: .destructive) {
                Task { await library.forgetMac(selected) }
            }
        } message: { selected in
            Text(spanish
                ? "Se quitarán el vínculo con \(selected.visibleDisplayName) (\(selected.endpointAddress)) y sus descargas exclusivas. Las rúbricas pendientes quedarán bloqueadas. El Mac conservará sus archivos y permisos. Para volver a conectar, solicita otro enlace."
                : "This removes the link to \(selected.visibleDisplayName) (\(selected.endpointAddress)) and downloads unique to it. Pending rubric drafts will be blocked. Files and permissions on the Mac stay unchanged. Pair again to reconnect.")
        }
        .sheet(item: $presentedSheet) { sheet in
            switch sheet {
            case .rename:
                MobileHostRenameSheet(initialName: connection.visibleDisplayName,
                                      endpointAddress: connection.endpointAddress) { newName in
                    library.renameConnection(connectionID: connection.connectionID, displayName: newName)
                }
            case .details:
                MobileHostConnectionDetailsSheet(connection: connection)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("shared-host-\(connection.connectionID)")
        .listRowBackground(MobileClassic.paper)
    }

    @ViewBuilder private func projectRow(_ descriptor: SharedProjectDescriptor) -> some View {
        if connection.acceptedProjectIDs.contains(descriptor.id) {
            MobileSharedProjectTreeRow(library: library, connection: connection,
                descriptor: descriptor, newFilePaths: connection.newFilePaths[descriptor.id] ?? []) { entry in
                    openFile(descriptor, entry)
                }
        } else {
            MobileIncomingSharedProjectRow(library: library, connection: connection,
                                           descriptor: descriptor,
                                           ignored: connection.ignoredProjectIDs.contains(descriptor.id))
        }
    }

}

private enum MobileHostSheet: String, Identifiable {
    case rename, details
    var id: String { rawValue }
}

private struct MobileHostRenameSheet: View {
    @Environment(\.dismiss) private var dismiss
    let initialName: String
    let endpointAddress: String
    let save: (String) -> Bool
    @State private var draft: String

    init(initialName: String, endpointAddress: String, save: @escaping (String) -> Bool) {
        self.initialName = initialName
        self.endpointAddress = endpointAddress
        self.save = save
        _draft = State(initialValue: initialName)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Nombre visible") {
                    TextField("Nombre del Mac", text: $draft)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .onChange(of: draft) { _, value in
                            if value.count > 80 { draft = String(value.prefix(80)) }
                        }
                    Text("Este nombre solo se guarda en Little Leonardo.")
                        .font(.footnote).foregroundStyle(MobileClassic.secondary)
                }
                Section("Dirección de conexión") {
                    Text(endpointAddress).font(.caption.monospaced())
                    Button("Restablecer nombre sugerido") { draft = "" }
                }
            }
            .classicSurface()
            .navigationTitle("Cambiar nombre del Mac")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        if save(draft) { dismiss() }
                    }
                    .disabled(draft == initialName)
                }
            }
        }
    }
}

private struct MobileHostConnectionDetailsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let connection: MobileDirectConnection

    var body: some View {
        NavigationStack {
            Form {
                LabeledContent("Nombre", value: connection.visibleDisplayName)
                Section("Dirección de conexión") {
                    Text(connection.endpointAddress).font(.body.monospaced())
                        .textSelection(.enabled)
                }
                Text("El nombre visible no cambia el Mac ni sus permisos.")
                    .font(.footnote).foregroundStyle(MobileClassic.secondary)
            }
            .classicSurface()
            .navigationTitle("Detalles del Mac")
            .toolbar { Button("Cerrar") { dismiss() } }
        }
    }
}

private struct MobileIncomingSharedProjectRow: View {
    @Bindable var library: MobileLibrary
    let connection: MobileDirectConnection
    let descriptor: SharedProjectDescriptor
    let ignored: Bool

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(descriptor.name).font(.headline).foregroundStyle(MobileClassic.heading)
                Label(ignored ? "Ignorado" : "Proyecto nuevo",
                      systemImage: ignored ? "minus.circle" : "sparkle")
                    .font(.caption).foregroundStyle(MobileClassic.secondary)
            }
            Spacer(minLength: 4)
            if !ignored {
                Button("Añadir") { addProject() }
                    .buttonStyle(.borderedProminent).tint(MobileClassic.heading)
                    .foregroundStyle(MobileClassic.paper).disabled(library.connecting)
                    .accessibilityIdentifier("incoming-project-add-\(descriptor.id)")
                Button("Ignorar") {
                    library.ignoreSharedProject(connectionID: connection.connectionID, projectID: descriptor.id)
                }
                .buttonStyle(.bordered).disabled(library.connecting)
                .accessibilityIdentifier("incoming-project-ignore-\(descriptor.id)")
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("incoming-project-\(descriptor.id)")
    }

    private func addProject() {
        Task { await library.acceptSharedProject(connectionID: connection.connectionID, projectID: descriptor.id) }
    }
}

private struct MobileSharedProjectTreeRow: View {
    @Bindable var library: MobileLibrary
    @AppStorage(LeonardoProjectFileVisibility.showNonDocumentFilesPreferenceKey) private var showNonDocumentFiles = false
    @State private var currentFolder = ""
    @State private var confirmingRemoval = false
    let connection: MobileDirectConnection
    let descriptor: SharedProjectDescriptor
    let newFilePaths: Set<String>
    let open: (RemoteFileEntry) -> Void

    private var cached: CachedRemoteProject? {
        library.downloads.projects.first { $0.id == descriptor.id }
    }
    private var isKeepingProjectOffline: Bool { cached?.keepsFolder("") == true }
    private var spanish: Bool { MobileErrorNotice.isSpanishLanguage(Locale.preferredLanguages.first) }

    private func actionsLabel(for name: String) -> String {
        spanish ? "Acciones de \(name)" : "Actions for \(name)"
    }

    private func offlineActionTitle(retained: Bool) -> String {
        if retained { return spanish ? "Dejar de mantener sin conexión" : "Stop keeping offline" }
        return spanish ? "Mantener sin conexión" : "Keep offline"
    }
    private func visibleCatalogue(_ catalogue: RemoteProjectCatalogue) -> RemoteProjectCatalogue {
        RemoteProjectCatalogue(files: catalogue.files.filter {
            LeonardoProjectFileVisibility.shouldShowFile(at: $0.path,
                                                         showNonDocumentFiles: showNonDocumentFiles,
                                                         on: .littleLeonardo)
        }, directories: catalogue.folders)
    }

    var body: some View {
        DisclosureGroup {
            if let cached {
                folderContents(project: cached)
            } else {
                Text("Sincroniza para cargar los ficheros compartidos.")
                    .font(.subheadline).foregroundStyle(MobileClassic.secondary)
            }
        } label: {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: "folder")
                    .foregroundStyle(MobileClassic.heading).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(descriptor.name).font(.headline).foregroundStyle(MobileClassic.heading)
                    Text(projectStatus)
                        .font(.caption).foregroundStyle(MobileClassic.secondary)
                    if isKeepingProjectOffline {
                        Text(MobileErrorNotice.isSpanishLanguage(Locale.preferredLanguages.first)
                             ? "Incluye los ficheros nuevos"
                             : "Includes new files")
                            .font(.caption2).foregroundStyle(MobileClassic.secondary)
                    }
                }
                Spacer(minLength: 4)
                if let cached { folderMenu("", name: descriptor.name, project: cached) }
            }
            .contentShape(Rectangle())
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("shared-project-\(descriptor.id)")
        }
        .listRowBackground(MobileClassic.paper)
        .onChange(of: cached?.catalogue) { _, catalogue in
            guard let catalogue else { return }
            let folders = Set(catalogue.folders)
            while !currentFolder.isEmpty && !folders.contains(currentFolder) {
                currentFolder = parentPath(currentFolder) ?? ""
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button {
                confirmingRemoval = true
            } label: {
                Image(systemName: "trash")
            }
            .accessibilityLabel(removalTitle)
            .tint(.red)
            .disabled(library.connecting)
            .accessibilityIdentifier("delete-shared-project-\(descriptor.id)")
        }
        .alert(removalTitle, isPresented: $confirmingRemoval) {
            Button(spanish ? "Cancelar" : "Cancel", role: .cancel) {}
            Button(spanish ? "Eliminar" : "Remove", role: .destructive) {
                Task { await library.deleteProject(descriptor.id) }
            }
        } message: {
            Text(spanish
                 ? "¿Quieres quitar «\(descriptor.name)» de la biblioteca de este dispositivo?"
                 : "Remove “\(descriptor.name)” from this device’s library?")
        }
    }

    private var removalTitle: String {
        spanish ? "Eliminar de este dispositivo" : "Remove from this device"
    }

    private var projectStatus: String {
        guard let cached else { return (spanish ? "Solo remoto" : "Remote only") }
        let entries = cached.catalogue.files
        guard !entries.isEmpty else { return (spanish ? "Sin ficheros" : "No files") }
        let downloaded = entries.filter { cached.isDownloaded($0) }.count
        let active = entries.filter {
            library.downloads.downloading.contains(DownloadLibrary.key(id: descriptor.id, path: $0.path))
        }.count
        if active > 0 { return spanish ? "Descargando archivos…" : "Downloading files…" }
        let failed = entries.contains {
            library.downloads.failures[DownloadLibrary.key(id: descriptor.id, path: $0.path)] != nil
        }
        if failed {
            return MobileErrorNotice.sharedFileDownloadFailure(
                spanish: MobileErrorNotice.isSpanishLanguage(Locale.preferredLanguages.first))
        }
        if isKeepingProjectOffline {
            let retained = entries.filter { cached.keeps($0.path) }
            let availableCount = retained.filter { cached.isAvailableOffline($0) }.count
            if availableCount < retained.count {
                return spanish
                    ? "Sin conexión pendiente · \(availableCount)/\(retained.count) ficheros seleccionados"
                    : "Offline pending · \(availableCount)/\(retained.count) selected files"
            }
            if retained.count < entries.count {
                return spanish
                    ? "Sin conexión parcial · \(availableCount)/\(entries.count) ficheros"
                    : "Partly available offline · \(availableCount)/\(entries.count) files"
            }
            return spanish
                ? "Disponible sin conexión · \(availableCount)/\(entries.count) ficheros"
                : "Available offline · \(availableCount)/\(entries.count) files"
        }
        if downloaded == 0 { return spanish ? "Solo remoto" : "Remote only" }
        return spanish ? "En caché · \(downloaded)/\(entries.count) ficheros" : "Cached · \(downloaded)/\(entries.count) files"
    }

    @ViewBuilder
    private func folderContents(project: CachedRemoteProject) -> some View {
        let catalogue = visibleCatalogue(project.catalogue)
        let folders = catalogue.immediateFolders(at: currentFolder)
        let files = catalogue.immediateFiles(at: currentFolder)
        if !currentFolder.isEmpty {
            Button {
                currentFolder = parentPath(currentFolder) ?? ""
            } label: {
                Label(currentFolder, systemImage: "chevron.backward")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("shared-folder-back-\(descriptor.id)")
        }
        if folders.isEmpty && files.isEmpty {
            if project.catalogue.immediateFiles(at: currentFolder).isEmpty {
                Text(spanish ? "Esta carpeta no tiene ficheros compartidos." : "This folder has no shared files.")
                    .font(.subheadline).foregroundStyle(MobileClassic.secondary)
            } else {
                Text(spanish
                     ? "No se muestran documentos compatibles. Activa Mostrar archivos que no sean documentos en Ajustes de sincronización para ver el resto."
                     : "No supported documents are shown. Enable Show non-document files in Sync settings to see the rest.")
                    .font(.subheadline).foregroundStyle(MobileClassic.secondary)
                    .accessibilityIdentifier("shared-project-hidden-non-document-files")
            }
        }
        ForEach(folders, id: \.self) { path in
            let name = (path as NSString).lastPathComponent
            HStack {
                Button {
                    currentFolder = path
                } label: {
                    Label(name, systemImage: "folder")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("shared-folder-\(descriptor.id)-\(path)")
                if project.keepsFolder(path) {
                    Image(systemName: "pin.fill")
                        .foregroundStyle(MobileClassic.secondary)
                        .accessibilityLabel(spanish ? "Guardada sin conexión" : "Kept offline")
                }
                folderMenu(path, name: name, project: project)
            }
        }
        ForEach(files.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }) { entry in
            fileRow(entry, project: project)
        }
    }

    private func folderMenu(_ path: String, name: String, project: CachedRemoteProject) -> some View {
        let retained = project.keepsFolder(path)
        let entries = project.catalogue.files.filter { path.isEmpty || $0.path.hasPrefix(path + "/") }
        let hasRetainedFiles = entries.contains { project.keeps($0.path) }
        let canRelease = entries.contains { !project.keeps($0.path) && project.isDownloaded($0) }
        return Menu {
            Button(offlineActionTitle(retained: retained),
                   systemImage: retained ? "pin.slash" : "pin") {
                if path.isEmpty && !retained {
                    library.dismissNewFiles(connectionID: connection.connectionID, projectID: descriptor.id)
                }
                Task {
                    await library.setSharedContentOffline(id: descriptor.id, path: path, isFolder: true,
                                                          keep: !retained)
                }
            }
            .disabled(library.connecting)
            Button((spanish ? "Liberar espacio local" : "Release local space"), systemImage: "externaldrive.badge.minus") {
                Task { await library.releaseSharedContent(id: descriptor.id, path: path, isFolder: true) }
            }
            .disabled(!canRelease || library.connecting)
            if hasRetainedFiles {
                Text((spanish ? "Los ficheros fijados se conservan. Deja de mantenerlos sin conexión para liberarlos." : "Files kept offline are protected. Stop keeping them offline before releasing local space."))
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.body.weight(.semibold))
                .foregroundStyle(MobileClassic.heading)
                .frame(width: 36, height: 36)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(actionsLabel(for: name))
        .accessibilityIdentifier(path.isEmpty ? "shared-project-actions-\(descriptor.id)"
                                 : "shared-folder-actions-\(descriptor.id)-\(path)")
    }

    private func fileRow(_ entry: RemoteFileEntry, project: CachedRemoteProject) -> some View {
        let isNew = newFilePaths.contains(entry.path)
        let retained = project.keeps(entry.path)
        let downloaded = project.isDownloaded(entry)
        return HStack(spacing: 10) {
            Button {
                if isNew {
                    library.dismissNewFile(connectionID: connection.connectionID,
                                           projectID: descriptor.id, path: entry.path)
                }
                open(entry)
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Label((entry.path as NSString).lastPathComponent,
                          systemImage: LeonardoProjectFileVisibility.symbol(
                            forFileExtension: (entry.path as NSString).pathExtension))
                        .foregroundStyle(MobileClassic.heading)
                        .lineLimit(1)
                    if isNew {
                        Label((spanish ? "Archivo nuevo" : "New file"), systemImage: "sparkle")
                            .font(.caption2).foregroundStyle(MobileClassic.accent)
                    }
                    switch sharedFileStatus(project: project, entry: entry) {
                    case .downloading:
                        if let progress = SyncTransfers.shared.progress(for: DownloadLibrary.key(id: descriptor.id, path: entry.path)) {
                            SyncTransferProgressView(spanish: spanish, remoteProgress: progress)
                                .tint(MobileClassic.heading)
                                .accessibilityIdentifier("remote-file-downloading-\(descriptor.id)-\(entry.path)")
                        } else {
                            ProgressView(spanish ? "Descargando…" : "Downloading…")
                                .font(.caption2).tint(MobileClassic.heading)
                                .accessibilityIdentifier("remote-file-downloading-\(descriptor.id)-\(entry.path)")
                        }
                    case .failed:
                        Label(entry.isOversizedPackage
                              ? (spanish ? "Supera el límite de 20 MiB" : "Exceeds the 20 MiB limit")
                              : MobileErrorNotice.sharedFileDownloadFailure(spanish: spanish),
                              systemImage: "exclamationmark.triangle.fill")
                            .font(.caption2).foregroundStyle(.orange)
                            .accessibilityLabel(entry.isOversizedPackage
                                ? (spanish ? "Supera el límite de 20 MiB" : "Exceeds the 20 MiB limit")
                                : MobileErrorNotice.sharedFileDownloadFailureAccessibility(spanish: spanish))
                            .accessibilityIdentifier("remote-file-download-failure-\(descriptor.id)-\(entry.path)")
                    case .availableOffline, .offlinePending, .cached, .remote:
                        Text(fileStatus(sharedFileStatus(project: project, entry: entry)))
                            .font(.caption2).foregroundStyle(MobileClassic.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("shared-file-\(descriptor.id)-\(entry.path)")
            Menu {
                Button((spanish ? "Abrir" : "Open"), systemImage: "doc.text") {
                    if isNew {
                        library.dismissNewFile(connectionID: connection.connectionID,
                                               projectID: descriptor.id, path: entry.path)
                    }
                    open(entry)
                }
                Button(offlineActionTitle(retained: retained),
                       systemImage: retained ? "pin.slash" : "pin") {
                    if isNew {
                        library.dismissNewFile(connectionID: connection.connectionID,
                                               projectID: descriptor.id, path: entry.path)
                    }
                    Task { await library.setSharedContentOffline(id: descriptor.id, path: entry.path,
                                                                 isFolder: false, keep: !retained) }
                }
                Button((spanish ? "Liberar espacio local" : "Release local space"), systemImage: "externaldrive.badge.minus") {
                    Task { await library.releaseSharedContent(id: descriptor.id, path: entry.path, isFolder: false) }
                }
                .disabled(!downloaded || retained || library.connecting)
                if isNew {
                    Button((spanish ? "Ignorar novedad" : "Ignore new item"), systemImage: "xmark.circle") {
                        library.dismissNewFile(connectionID: connection.connectionID,
                                               projectID: descriptor.id, path: entry.path)
                    }
                    Text((spanish ? "No se descarga. Puedes abrirlo más adelante." : "The file stays remote and you can open it later."))
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(MobileClassic.heading)
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(actionsLabel(for: (entry.path as NSString).lastPathComponent))
            .accessibilityIdentifier("shared-file-actions-\(descriptor.id)-\(entry.path)")
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .contain)
        .listRowBackground(MobileClassic.paper)
    }

    private func sharedFileStatus(project: CachedRemoteProject, entry: RemoteFileEntry) -> MobileSharedFileStatus {
        let key = DownloadLibrary.key(id: descriptor.id, path: entry.path)
        return MobileSharedFileStatus.resolve(
            isDownloading: library.downloads.downloading.contains(key),
            hasFailed: library.downloads.failures[key] != nil,
            isAvailableOffline: project.isAvailableOffline(entry),
            isRetained: project.keeps(entry.path),
            isDownloaded: project.isDownloaded(entry))
    }

    private func fileStatus(_ status: MobileSharedFileStatus) -> String {
        switch status {
        case .availableOffline: (spanish ? "Disponible sin conexión" : "Available offline")
        case .offlinePending: (spanish ? "Sin conexión pendiente" : "Offline pending")
        case .cached: (spanish ? "En caché" : "Cached")
        case .remote: (spanish ? "Solo remoto" : "Remote only")
        case .downloading: (spanish ? "Descargando" : "Downloading")
        case .failed: (spanish ? "Error de descarga · se reintentará" : "Download failed · will retry")
        }
    }

    private func parentPath(_ path: String) -> String? {
        let parent = (path as NSString).deletingLastPathComponent
        return parent.isEmpty || parent == "." ? nil : parent
    }
}
