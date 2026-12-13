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
        let isUnread: Bool
        let accentColor: Color
        let attachments: [Allegato]

        var dateText: String { AtlasDate.shortDate(from: rawDate) }
        var sortDate: Date { AtlasDate.parseSchoolDate(rawDate) ?? .distantPast }
    }

    private var items: [CommunicationDisplayItem] {
        let schoolItems = (client.dashboard?.bacheca ?? []).map { item in
            CommunicationDisplayItem(
                id: "bacheca-\(item.pk)",
                title: item.autore.isEmpty ? "Comunicazione" : item.autore,
                subtitle: item.categoria.isEmpty ? "Bacheca scuola" : item.categoria,
                message: item.messaggio,
                rawDate: item.data,
                isUnread: !item.isPresaVisione,
                accentColor: .teal,
                attachments: item.listaAllegati
            )
        }
        let studentItems = (client.dashboard?.bachecaAlunno ?? []).map { item in
            CommunicationDisplayItem(
                id: "bacheca-alunno-\(item.pk)",
                title: item.nomeFile.isEmpty ? "Comunicazione" : item.nomeFile,
                subtitle: "Bacheca alunno",
                message: item.messaggio,
                rawDate: item.data,
                isUnread: !item.isPresaVisione,
                accentColor: .green,
                attachments: []
            )
        }
        return (schoolItems + studentItems).sorted {
            if $0.sortDate == $1.sortDate { return $0.id > $1.id }
            return $0.sortDate > $1.sortDate
        }
    }

    private var unreadCount: Int {
        items.filter(\.isUnread).count
    }

    private var filteredItems: [CommunicationDisplayItem] {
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

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 16) {
                    if items.isEmpty {
                        ContentUnavailableView(
                            "Nessuna comunicazione",
                            systemImage: "tray",
                            description: Text("Quando la scuola pubblica avvisi o materiali, appariranno qui.")
                        )
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                    } else if filteredItems.isEmpty {
                        filteredEmptyState
                    } else {
                        summaryHeader

                        ForEach(filteredItems) { item in
                            Button(action: { selectedItem = item }) {
                                CommunicationCard(
                                    title: item.title,
                                    subtitle: item.subtitle,
                                    message: item.message,
                                    dateText: item.dateText,
                                    unread: item.isUnread,
                                    accentColor: item.accentColor,
                                    attachmentCount: item.attachments.count,
                                    showsChevron: true
                                )
                            }
                            .buttonStyle(.pressableCard)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 20)
            }
            .scrollIndicators(.hidden)
            .background(Color(.systemGroupedBackground))
            .refreshable { await reload() }
            .navigationTitle("Bacheca")
            .searchable(
                text: $searchText,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Cerca per titolo o messaggio"
            )
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Toggle(isOn: $onlyUnread) {
                            Label("Solo non lette", systemImage: "circle.fill")
                        }
                    } label: {
                        Image(systemName: onlyUnread ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                            .foregroundStyle(onlyUnread ? Color.teal : Color.secondary)
                    }
                    .accessibilityLabel("Filtra comunicazioni")
                    .accessibilityValue(onlyUnread ? "Solo non lette" : "Tutte")
                }
            }
            .sensoryFeedback(.selection, trigger: selectedItem?.id)
            .errorAlert($errorMessage, title: "Aggiornamento non riuscito")
            .sheet(item: $selectedItem) { item in
                CommunicationDetailView(
                    title: item.title,
                    subtitle: item.subtitle,
                    dateText: item.dateText,
                    message: item.message,
                    attachments: item.attachments
                )
                .environmentObject(client)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
        }
    }

    private var summaryHeader: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(filteredItems.count == 1 ? "1 comunicazione" : "\(filteredItems.count) comunicazioni")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)

            if unreadCount > 0 {
                Label("\(unreadCount) non lette", systemImage: "circle.fill")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.teal)
                    .labelStyle(.titleAndIcon)
                    .accessibilityLabel("\(unreadCount) comunicazioni non lette")
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 2)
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
                onlyUnread = false
                searchText = ""
            }
            .buttonStyle(.borderedProminent)
            .tint(.teal)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 40)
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

    @EnvironmentObject var client: ArgoClient
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var loadingAttachmentID: String?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .top) {
                            Text(title)
                                .font(.headline)
                                .lineLimit(2)

                            Spacer(minLength: 12)

                            Text(dateText)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                                .fixedSize()
                        }

                        Text(subtitle)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.teal)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(.teal.opacity(0.12), in: Capsule())
                    }

                    Text(message)
                        .font(.body)
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                        .textSelection(.enabled)

                    if !attachments.isEmpty {
                        Divider()

                        Text("Allegati")
                            .font(.subheadline.bold())

                        VStack(spacing: 12) {
                            ForEach(attachments, id: \.pk) { allegato in
                                Button {
                                    openAttachment(allegato)
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: "doc.fill")
                                            .foregroundStyle(.teal)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(allegato.nomeFile)
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                            if let descr = allegato.descrizioneFile, !descr.isEmpty {
                                                Text(descr)
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(2)
                                            }
                                        }
                                        Spacer(minLength: 0)
                                        if loadingAttachmentID == allegato.pk {
                                            ProgressView()
                                                .scaleEffect(0.8)
                                        } else {
                                            Image(systemName: "arrow.down.circle")
                                                .foregroundStyle(.teal)
                                        }
                                    }
                                    .padding(12)
                                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                                }
                                .buttonStyle(.pressableCard)
                                .disabled(loadingAttachmentID != nil)
                                .accessibilityHint("Apre o scarica l'allegato")
                            }
                        }
                    }
                }
                .padding()
            }
            .scrollIndicators(.hidden)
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
