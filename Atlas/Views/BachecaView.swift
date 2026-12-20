//
//  BachecaView.swift
//  Atlas
//
//  Created by Francesco on 13/05/26.
//

import QuickLook
import SwiftUI

enum NoticeAttachment: Identifiable {
    case school(Allegato)
    case student(BachecaAlunnoItem)
    
    var id: String {
        switch self {
        case .school(let file): file.pk
        case .student(let notice): notice.pk
        }
    }
    
    var name: String {
        switch self {
        case .school(let file): file.nomeFile
        case .student(let notice): notice.nomeFile
        }
    }
    
    var description: String? {
        if case .school(let file) = self { return file.descrizioneFile }
        return nil
    }
    
    @MainActor
    func downloadURL(using client: ArgoClient) async throws -> URL {
        func webURL(_ link: String) -> URL? {
            guard let url = URL(string: link.trimmingCharacters(in: .whitespacesAndNewlines)),
                  let scheme = url.scheme?.lowercased(), ["https", "http"].contains(scheme),
                  let host = url.host, !host.isEmpty else { return nil }
            return url
        }
        
        switch self {
        case .school(let file):
            do {
                if let url = webURL(try await client.getLinkAllegato(uid: file.pk)) { return url }
            } catch ArgoError.httpError(404), ArgoError.httpError(405), ArgoError.invalidResponse {
                if let url = webURL(file.url) { return url }
                throw ArgoError.invalidResponse("Link all’allegato non disponibile.")
            }
            if let url = webURL(file.url) { return url }
        case .student(let notice):
            if let url = webURL(try await client.getLinkAllegatoStudente(uid: notice.pk)) { return url }
        }
        throw ArgoError.invalidResponse("Link all’allegato non valido.")
    }
}

struct BachecaView: View {
    @EnvironmentObject var client: ArgoClient
    
    struct CommunicationDisplayItem: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let message: String
        let rawDate: String
        let sortDate: Date
        let isUnread: Bool
        let accentColor: Color
        let attachments: [NoticeAttachment]
        let schoolNotice: BachecaItem?
        
        var dateText: String { AtlasDate.shortDate(from: rawDate) }
    }
    
    private func makeItems() -> [CommunicationDisplayItem] {
        let schoolItems = (client.dashboard?.bacheca ?? []).map { item in
            CommunicationDisplayItem(
                id: "bacheca-\(item.pk)",
                title: item.autore.isEmpty ? "Comunicazione" : item.autore,
                subtitle: item.categoria.isEmpty ? "Bacheca scuola" : item.categoria,
                message: item.messaggio,
                rawDate: item.data,
                sortDate: AtlasDate.parseSchoolDate(item.data) ?? .distantPast,
                isUnread: !item.isPresaVisione && !client.openedNotices.contains("bacheca-\(item.pk)"),
                accentColor: AtlasTheme.accent,
                attachments: item.listaAllegati.map(NoticeAttachment.school),
                schoolNotice: item
            )
        }
        let studentItems = (client.dashboard?.bachecaAlunno ?? []).map { item in
            CommunicationDisplayItem(
                id: "bacheca-alunno-\(item.pk)",
                title: item.nomeFile.isEmpty ? "Comunicazione" : item.nomeFile,
                subtitle: "Bacheca alunno",
                message: item.messaggio,
                rawDate: item.data,
                sortDate: AtlasDate.parseSchoolDate(item.data) ?? .distantPast,
                isUnread: !item.isPresaVisione && !client.openedNotices.contains("bacheca-alunno-\(item.pk)"),
                accentColor: .green,
                attachments: item.nomeFile.isEmpty ? [] : [.student(item)],
                schoolNotice: nil
            )
        }
        return (schoolItems + studentItems).sorted {
            if $0.sortDate == $1.sortDate { return $0.id > $1.id }
            return $0.sortDate > $1.sortDate
        }
    }
    
    private func countUnread(in items: [CommunicationDisplayItem]) -> Int {
        items.reduce(into: 0) { count, item in
            if item.isUnread { count += 1 }
        }
    }
    
    private func countAttachments(in items: [CommunicationDisplayItem]) -> Int {
        items.reduce(into: 0) { $0 += $1.attachments.count }
    }
    
    private func filterItems(from items: [CommunicationDisplayItem]) -> [CommunicationDisplayItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        
        return items.filter { item in
            let matchesUnread = !onlyUnread || item.isUnread
            guard matchesUnread else { return false }
            
            guard !query.isEmpty else { return true }
            return item.title.localizedCaseInsensitiveContains(query)
            || item.subtitle.localizedCaseInsensitiveContains(query)
            || item.message.localizedCaseInsensitiveContains(query)
        }
    }
    
    @State private var selectedItem: CommunicationDisplayItem? = nil
    @State private var searchText = ""
    @State private var onlyUnread = false
    @State private var errorMessage: String?
    @State private var cachedItems: [CommunicationDisplayItem]?
    
    var body: some View {
        let items = cachedItems ?? makeItems()
        let unreadCount = countUnread(in: items)
        let attachmentsCount = countAttachments(in: items)
        let filteredItems = filterItems(from: items)
        
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if let files = client.dashboard?.sharedDocuments, !files.isEmpty, searchText.isEmpty {
                        NavigationLink {
                            SharedFilesView(documents: files)
                        } label: {
                            HStack {
                                Image(systemName: "folder.fill").foregroundStyle(.tint)
                                Text("File condivisi")
                                Spacer()
                                Text(files.count, format: .number).foregroundStyle(.secondary)
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(16)
                            .atlasCard()
                        }
                        .buttonStyle(.pressableCard)
                    }
                    if items.isEmpty {
                        ContentUnavailableView(
                            "Nessuna comunicazione",
                            systemImage: "tray",
                            description: Text("Quando la scuola pubblica avvisi o materiali, appariranno qui.")
                        )
                    } else if filteredItems.isEmpty {
                        filteredEmptyState
                    } else {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(onlyUnread ? "Da leggere" : "Comunicazioni")
                                    .font(.title2.bold())
                                Text(filteredItems.count, format: .number)
                                    .font(.headline)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(minHeight: 44)
                            .accessibilityElement(children: .combine)
                            .accessibilityAddTraits(.isHeader)
                            
                            AtlasRowGroup(items: filteredItems, id: \.id) { item in
                                Button { selectedItem = item } label: {
                                    CommunicationCard(
                                        title: item.title,
                                        subtitle: item.subtitle,
                                        message: item.message,
                                        rawDate: item.rawDate,
                                        unread: item.isUnread,
                                        accentColor: item.accentColor,
                                        attachmentCount: item.attachments.count
                                    )
                                }
                                .buttonStyle(.pressableCard)
                            }
                        }
                        Text("Allegati totali: \(attachmentsCount)")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, 20)
                .frame(maxWidth: 720)
                .padding(.top, 12)
                .padding(.bottom, 28)
            }
            .background(AtlasBackground())
            .refreshable { await reload() }
            .navigationTitle("Bacheca")
            .toolbar {
                if !items.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Picker("Comunicazioni", selection: $onlyUnread) {
                                Label("Tutte (\(items.count))", systemImage: "tray").tag(false)
                                Label("Da leggere (\(unreadCount))", systemImage: "envelope.badge").tag(true)
                            }
                        } label: {
                            Image(systemName: onlyUnread ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease")
                        }
                        .accessibilityLabel("Filtra comunicazioni")
                        .accessibilityValue(onlyUnread ? "Da leggere" : "Tutte")
                    }
                }
            }
            .sensoryFeedback(.selection, trigger: onlyUnread)
            .onAppear {
                cachedItems = items
            }
            .onChange(of: client.openedNotices) { _, _ in
                cachedItems = makeItems()
            }
            .onChange(of: client.dashboard?.dataAggiornamento) { _, _ in
                cachedItems = makeItems()
            }
            .searchable(
                text: $searchText,
                placement: .navigationBarDrawer(displayMode: .automatic),
                prompt: "Cerca per titolo o messaggio"
            )
            .sensoryFeedback(.selection, trigger: selectedItem?.id)
            .errorAlert($errorMessage, title: "Aggiornamento non riuscito")
            .sheet(item: $selectedItem) { item in
                CommunicationDetailView(
                    title: item.title,
                    subtitle: item.subtitle,
                    dateText: item.dateText,
                    message: item.message,
                    attachments: item.attachments,
                    accentColor: item.accentColor,
                    schoolNotice: item.schoolNotice
                )
                .onAppear { client.openedNotices.insert(item.id) }
                .environmentObject(client)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
        }
    }
    
    private var filteredEmptyState: some View {
        ContentUnavailableView {
            Label("Nessun risultato", systemImage: "magnifyingglass")
        } description: {
            Text(onlyUnread && searchText.isEmpty
                 ? "Non ci sono comunicazioni non lette."
                 : "Nessuna comunicazione corrisponde alla ricerca.")
        } actions: {
            Button("Azzera filtri") {
                withAnimation(.snappy) {
                    onlyUnread = false
                    searchText = ""
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(AtlasTheme.accent)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 30)
    }
    
    private func reload() async {
        do {
            try await client.refreshDashboard()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct CommunicationDetailView: View {
    let title: String
    let subtitle: String
    let dateText: String
    let message: String
    let attachments: [NoticeAttachment]
    var accentColor: Color = AtlasTheme.accent
    var schoolNotice: BachecaItem? = nil
    
    @EnvironmentObject var client: ArgoClient
    @Environment(\.dismiss) private var dismiss
    
    @State private var loadingAttachment: NoticeAttachment?
    @State private var previewURL: URL?
    @State private var sharedFile: URL?
    @State private var showingShareSheet = false
    @State private var errorMessage: String?
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        ViewThatFits(in: .horizontal) {
                            HStack {
                                category
                                Spacer(minLength: 12)
                                Text(dateText)
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                category
                                Text(dateText)
                            }
                        }
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        
                        Text(title)
                            .font(.title2.bold())
                            .accessibilityAddTraits(.isHeader)
                    }
                    
                    if !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(message)
                            .font(.body)
                            .lineSpacing(4)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    
                    if let notice = schoolNotice {
                        if notice.pvRichiesta && !notice.isPresaVisione {
                            Label("Presa visione richiesta. Conferma su Argo.", systemImage: "signature")
                                .font(.subheadline)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        if let address = notice.url, let url = URL(string: address),
                           ["http", "https"].contains(url.scheme?.lowercased() ?? ""), let host = url.host {
                            Link(destination: url) {
                                Label(host, systemImage: "arrow.up.right.square")
                            }
                        }
                    }
                    
                    if !attachments.isEmpty {
                        attachmentList
                    }
                }
                .frame(maxWidth: 680, alignment: .leading)
                .padding(.horizontal, 22)
                .padding(.top, 14)
                .padding(.bottom, 32)
                .frame(maxWidth: .infinity)
            }
            .background(Color(uiColor: .systemBackground).ignoresSafeArea())
            .navigationTitle("Dettaglio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Chiudi") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .quickLookPreview($previewURL)
            .sheet(isPresented: $showingShareSheet, onDismiss: {
                if let sharedFile {
                    try? FileManager.default.removeItem(at: sharedFile.deletingLastPathComponent())
                    self.sharedFile = nil
                }
            }) {
                if let sharedFile { AttachmentShareSheet(file: sharedFile) }
            }
            .onChange(of: previewURL) { previous, current in
                if let previous, current == nil {
                    try? FileManager.default.removeItem(at: previous.deletingLastPathComponent())
                }
            }
            .task(id: loadingAttachment?.id) {
                guard let attachment = loadingAttachment else { return }
                defer { loadingAttachment = nil }
                do {
                    try await openAttachment(attachment)
                } catch {
                    if !Task.isCancelled { errorMessage = error.localizedDescription }
                }
            }
            .errorAlert($errorMessage, title: "Allegato non disponibile")
        }
    }
    
    private var category: some View {
        Text(subtitle)
            .fontWeight(.semibold)
            .foregroundStyle(accentColor)
    }
    
    private var attachmentList: some View {
        VStack(alignment: .leading, spacing: 0) {
            Divider()            
            ForEach(attachments) { attachment in
                if attachment.id != attachments.first?.id {
                    Divider()
                }
                Button {
                    loadingAttachment = attachment
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "doc")
                            .font(.title3)
                            .foregroundStyle(accentColor)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(attachment.name)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                            if let description = attachment.description, !description.isEmpty {
                                Text(description)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        if loadingAttachment?.id == attachment.id {
                            ProgressView()
                        } else {
                            Image(systemName: "arrow.down.circle")
                                .font(.title3)
                                .foregroundStyle(accentColor)
                                .accessibilityHidden(true)
                        }
                    }
                    .padding(.vertical, 14)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.pressableCard)
                .disabled(loadingAttachment != nil)
                .accessibilityHint("Apre o scarica l’allegato")
            }
        }
    }
    
    private func openAttachment(_ attachment: NoticeAttachment) async throws {
        let url = try await attachment.downloadURL(using: client)
        try Task.checkCancellation()
        let (temporary, response) = try await URLSession.shared.download(from: url)
        defer { try? FileManager.default.removeItem(at: temporary) }
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              http.mimeType != "text/html", http.mimeType != "application/json" else {
            throw ArgoError.invalidResponse("Impossibile scaricare l’allegato. Riprova più tardi.")
        }
        
        let files = FileManager.default
        let folder = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let name = (attachment.name as NSString).lastPathComponent
        guard !["", ".", "..", "/"].contains(name) else {
            throw ArgoError.invalidResponse("Nome file non valido.")
        }
        let file = folder.appendingPathComponent(name)
        try files.createDirectory(at: folder, withIntermediateDirectories: false)
        do {
            try files.moveItem(at: temporary, to: file)
        } catch {
            try? files.removeItem(at: folder)
            throw error
        }
        if QLPreviewController.canPreview(file as NSURL) {
            previewURL = file
        } else {
            sharedFile = file
            showingShareSheet = true
        }
    }
}

private struct AttachmentShareSheet: UIViewControllerRepresentable {
    let file: URL
    
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [file], applicationActivities: nil)
    }
    
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
