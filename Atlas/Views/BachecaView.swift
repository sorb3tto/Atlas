//
//  BachecaView.swift
//  Atlas
//
//  Created by Francesco on 13/05/26.
//

import SwiftUI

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
        let attachments: [Allegato]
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
                attachments: item.listaAllegati,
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
                attachments: [],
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
            List {
                if let files = client.dashboard?.sharedDocuments, !files.isEmpty, searchText.isEmpty {
                    Section {
                        NavigationLink {
                            SharedFilesView(documents: files)
                        } label: {
                            Label("File condivisi", systemImage: "folder.fill")
                                .badge(files.count)
                        }
                    }
                }
                if items.isEmpty {
                    ContentUnavailableView(
                        "Nessuna comunicazione",
                        systemImage: "tray",
                        description: Text("Quando la scuola pubblica avvisi o materiali, appariranno qui.")
                    )
                    .listRowBackground(Color.clear)
                } else {
                    Section {
                        if filteredItems.isEmpty {
                            filteredEmptyState
                        } else {
                            ForEach(filteredItems) { item in
                                Button { selectedItem = item } label: {
                                    CommunicationCard(
                                        title: item.title,
                                        subtitle: item.subtitle,
                                        message: item.message,
                                        dateText: item.dateText,
                                        unread: item.isUnread,
                                        accentColor: item.accentColor,
                                        attachmentCount: item.attachments.count
                                    )
                                }
                            }
                        }
                    } header: {
                        Text(onlyUnread ? "Da leggere (\(filteredItems.count))" : "Comunicazioni (\(filteredItems.count))")
                    } footer: {
                        Text("Allegati totali: \(attachmentsCount)")
                    }
                }
            }
            .listStyle(.insetGrouped)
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
    let attachments: [Allegato]
    var accentColor: Color = AtlasTheme.accent
    var schoolNotice: BachecaItem? = nil

    @EnvironmentObject var client: ArgoClient
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var loadingAttachmentID: String?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ZStack {
                AtlasBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(alignment: .center, spacing: 8) {
                                MetadataLabel(text: subtitle, systemImage: "tag.fill", color: accentColor)
                                Spacer(minLength: 8)
                                HStack(spacing: 4) {
                                    Image(systemName: "calendar")
                                        .font(.system(size: 9, weight: .bold))
                                    Text(dateText)
                                        .monospacedDigit()
                                }
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.secondary)
                            }

                            Text(title)
                                .font(.title2.weight(.bold))
                                .lineLimit(3)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .atlasCard()

                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 7) {
                                Image(systemName: "text.alignleft")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(accentColor)
                                Text("Messaggio")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }

                            Text(message)
                                .font(.body)
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.leading)
                                .lineSpacing(4)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .atlasCard()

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
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(alignment: .center) {
                                    Text("Allegati")
                                        .font(.title3.weight(.bold))
                                    Spacer()
                                    MetadataLabel(text: "\(attachments.count)", color: accentColor)
                                }
                                .padding(.horizontal, 2)

                                ForEach(attachments, id: \.pk) { allegato in
                                    Button {
                                        openAttachment(allegato)
                                    } label: {
                                        HStack(spacing: 12) {
                                            IconBadge(systemName: "doc.fill", color: accentColor, size: 38)

                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(allegato.nomeFile)
                                                    .font(.subheadline.weight(.semibold))
                                                    .foregroundStyle(.primary)
                                                    .lineLimit(1)
                                                if let descr = allegato.descrizioneFile, !descr.isEmpty {
                                                    Text(descr)
                                                        .font(.caption)
                                                        .foregroundStyle(.secondary)
                                                        .lineLimit(2)
                                                }
                                            }

                                            Spacer(minLength: 6)

                                            if loadingAttachmentID == allegato.pk {
                                                ProgressView()
                                                    .scaleEffect(0.8)
                                            } else {
                                                Image(systemName: "arrow.down.circle.fill")
                                                    .font(.title3)
                                                    .foregroundStyle(accentColor)
                                            }
                                        }
                                        .padding(13)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .atlasCard()
                                    }
                                    .buttonStyle(.pressableCard)
                                    .disabled(loadingAttachmentID != nil)
                                    .accessibilityHint("Apre o scarica l'allegato")
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 18)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("Dettaglio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Chiudi") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .errorAlert($errorMessage, title: "Allegato non disponibile")
        }
    }

    private func openAttachment(_ allegato: Allegato) {
        if let url = URL(string: allegato.url),
           let scheme = url.scheme?.lowercased(),
           scheme == "http" || scheme == "https" {
            openURL(url)
            return
        }

        guard loadingAttachmentID == nil else { return }
        loadingAttachmentID = allegato.pk

        Task {
            defer { loadingAttachmentID = nil }
            do {
                let link = try await client.getLinkAllegato(uid: allegato.pk)
                guard let url = URL(string: link) else {
                    throw ArgoError.invalidResponse("Link all'allegato non valido.")
                }
                openURL(url)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
