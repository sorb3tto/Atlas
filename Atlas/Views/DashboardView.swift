//
//  MainTabView.swift
//  Atlas
//
//  Created by Francesco on 10/05/26.
//

import SwiftUI

struct DashboardView: View {
    @EnvironmentObject var client: ArgoClient
    @Binding var selectedTab: AppTab

    @State private var isRefreshing = false
    @State private var showHomeworkSheet = false
    @State private var showPromemoriaSheet = false
    @State private var selectedCommunication: BachecaItem?
    @State private var errorMessage: String?
    @State private var refreshSuccessCount = 0

    var body: some View {
        let homework = tomorrowHomeworkItems

        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 20) {
                    if let profile = client.profile {
                        StudentHeaderCard(profile: profile)
                    }

                    if let db = client.dashboard {
                        StatsRow(
                            dashboard: db,
                            tomorrowHomeworkCount: homework.count,
                            onAverageTap: { selectedTab = .voti },
                            onHomeworkTap: { showHomeworkSheet = true },
                            onEventsTap: { selectedTab = .registro }
                        )

                        HorizontalSection(
                            title: "Bacheca",
                            icon: "megaphone.fill",
                            items: Array(db.bacheca.prefix(5)),
                            id: \.pk,
                            actionTitle: "Vedi tutte",
                            action: { selectedTab = .bacheca }
                        ) { item in
                            Button {
                                selectedCommunication = item
                            } label: {
                                CommunicationCard(
                                    title: item.autore.isEmpty ? "Comunicazione" : item.autore,
                                    subtitle: item.categoria.isEmpty ? "Comunicazione" : item.categoria,
                                    message: item.messaggio,
                                    dateText: AtlasDate.shortDate(from: item.data),
                                    unread: !item.isPresaVisione,
                                    accentColor: .teal,
                                    attachmentCount: item.listaAllegati.count,
                                    showsChevron: true
                                )
                            }
                            .buttonStyle(.pressableCard)
                            .frame(width: 300)
                        }

                        HorizontalSection(
                            title: "Promemoria",
                            icon: "bell.fill",
                            items: Array(upcomingPromemoria(from: db.promemoria).prefix(5)),
                            id: \.pk,
                            actionTitle: "Vedi tutti",
                            action: { showPromemoriaSheet = true }
                        ) { item in
                            CommunicationCard(
                                title: item.docente.isEmpty ? "Promemoria" : item.docente,
                                subtitle: "Promemoria",
                                message: item.desAnnotazioni,
                                dateText: reminderDateText(for: item),
                                unread: false,
                                accentColor: .orange
                            )
                            .frame(width: 300)
                        }

                        Text("Aggiornato \(db.dataAggiornamento.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 4)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 20)
            }
            .scrollIndicators(.hidden)
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Dashboard")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await refresh() }
                    } label: {
                        if isRefreshing {
                            ProgressView().scaleEffect(0.8)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .disabled(isRefreshing)
                    .accessibilityLabel("Aggiorna")
                    .accessibilityHint("Scarica i dati più recenti da Argo")
                }
            }
            .refreshable { await refresh() }
            .overlay {
                if client.dashboard == nil {
                    if isRefreshing || client.isLoading {
                        ProgressView("Caricamento in corso…")
                    } else {
                        ContentUnavailableView {
                            Label("Dati non disponibili", systemImage: "wifi.exclamationmark")
                        } description: {
                            Text("Aggiorna per provare a recuperare i dati da Argo.")
                        } actions: {
                            Button("Riprova") {
                                Task { await refresh() }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.teal)
                        }
                    }
                }
            }
            .sensoryFeedback(.success, trigger: refreshSuccessCount)
            .errorAlert($errorMessage, title: "Aggiornamento non riuscito")
            .sheet(isPresented: $showHomeworkSheet) {
                HomeworkSheetView(items: homework)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showPromemoriaSheet) {
                PromemoriaSheetView(items: allPromemoria)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
            .sheet(item: $selectedCommunication) { item in
                CommunicationDetailView(
                    title: item.autore.isEmpty ? "Comunicazione" : item.autore,
                    subtitle: item.categoria.isEmpty ? "Bacheca scuola" : item.categoria,
                    dateText: AtlasDate.shortDate(from: item.data),
                    message: item.messaggio,
                    attachments: item.listaAllegati
                )
                .environmentObject(client)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
        }
    }

    private func refresh() async {
        guard !isRefreshing else { return }

        isRefreshing = true
        defer { isRefreshing = false }

        do {
            try await client.refreshDashboard()
            refreshSuccessCount += 1
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct HorizontalSection<Item, ID: Hashable, Content: View>: View {
    let title: String
    let icon: String
    let items: [Item]
    let id: KeyPath<Item, ID>
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil
    @ViewBuilder let content: (Item) -> Content

    var body: some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(
                    title: title,
                    icon: icon,
                    actionTitle: actionTitle,
                    action: action
                )
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(items, id: id) { item in
                            content(item)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.viewAligned)
            }
        }
    }
}

struct StudentHeaderCard: View {
    let profile: Profilo

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12: return "Buongiorno"
        case 12..<18: return "Buon pomeriggio"
        default: return "Buonasera"
        }
    }

    private var classe: String {
        "\(profile.scheda.classe.desDenominazione)\(profile.scheda.classe.desSezione)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 14) {
                ZStack {
                    Circle()
                        .fill(LinearGradient(colors: [Color(.systemTeal), Color(.systemCyan)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 58, height: 58)
                    Text(profile.alunno.nominativo.nameInitials)
                        .font(.headline.bold())
                        .foregroundStyle(.white)
                }
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(greeting)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(profile.alunno.nominativo)
                        .font(.title2.bold())
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                }

                Spacer(minLength: 0)
            }

            Divider()
                .opacity(0.5)

            HStack(spacing: 14) {
                Label(classe, systemImage: "person.3.fill")
                Spacer(minLength: 0)
                Label(profile.anno.anno, systemImage: "calendar")
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)

            Text(profile.scheda.scuola.descrizione)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .padding(18)
        .applyLiquidGlassBackground(cornerRadius: 24)
        .accessibilityElement(children: .combine)
    }
}

struct StatsRow: View {
    let dashboard: DashboardDati
    let tomorrowHomeworkCount: Int
    let onAverageTap: () -> Void
    let onHomeworkTap: () -> Void
    let onEventsTap: () -> Void

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            Button(action: onAverageTap) {
                StatCard(
                    title: "Media",
                    value: String(format: "%.1f", dashboard.mediaGenerale),
                    icon: "chart.bar.fill",
                    color: .blue,
                    showsChevron: true
                )
            }
            .buttonStyle(.pressableCard)
            .accessibilityHint("Apre i voti")

            Button(action: onHomeworkTap) {
                StatCard(
                    title: "Compiti",
                    value: "\(tomorrowHomeworkCount)",
                    icon: "backpack",
                    color: .orange,
                    showsChevron: true
                )
            }
            .buttonStyle(.pressableCard)
            .accessibilityHint("Mostra i compiti di domani")

            Button(action: onEventsTap) {
                StatCard(
                    title: "Eventi",
                    value: "\(dashboard.appello.count)",
                    icon: "calendar.badge.clock",
                    color: .red,
                    showsChevron: true
                )
            }
            .buttonStyle(.pressableCard)
            .accessibilityHint("Apre il registro")
        }
    }
}

struct HomeworkSheetView: View {
    let items: [HomeworkItem]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if items.isEmpty {
                    ContentUnavailableView(
                        "Nessun compito",
                        systemImage: "backpack",
                        description: Text("Non risultano compiti in scadenza per domani.")
                    )
                } else {
                    List(items) { item in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .top, spacing: 10) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.subject)
                                        .font(.headline)
                                    Text(item.teacher)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                                Text(item.dueDate)
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.orange)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(.orange.opacity(0.12), in: Capsule())
                            }
                            Text(item.text)
                                .font(.body)
                        }
                        .padding(.vertical, 6)
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("Compiti di domani")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Chiudi") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }
}

struct PromemoriaSheetView: View {
    let items: [Promemoria]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if items.isEmpty {
                    ContentUnavailableView(
                        "Nessun promemoria",
                        systemImage: "bell.slash",
                        description: Text("Non ci sono promemoria da mostrare.")
                    )
                } else {
                    List(items, id: \.pk) { item in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .top, spacing: 10) {
                                Label(item.docente.isEmpty ? "Promemoria" : item.docente, systemImage: "person.fill")
                                    .font(.subheadline.bold())
                                Spacer(minLength: 0)
                                Text(reminderDateText(for: item))
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.orange)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(.orange.opacity(0.12), in: Capsule())
                            }
                            Text(item.desAnnotazioni)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 6)
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("Promemoria")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Chiudi") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    private func reminderDateText(for item: Promemoria) -> String {
        let day = AtlasDate.shortDate(from: item.datGiorno)
        let time = item.oraInizio.trimmingCharacters(in: .whitespacesAndNewlines)
        return time.isEmpty ? day : "\(day) · \(time)"
    }
}

struct HomeworkItem: Identifiable {
    let id: String
    let subject: String
    let teacher: String
    let dueDate: String
    let text: String
}

struct SectionHeader: View {
    let title: String
    let icon: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.teal)
                .frame(width: 30, height: 30)
                .background(.teal.opacity(0.12), in: Circle())
            Text(title)
                .font(.headline)
            Spacer(minLength: 8)
            if let actionTitle = actionTitle, let action = action {
                Button(action: action) {
                    HStack(spacing: 3) {
                        Text(actionTitle)
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.bold))
                    }
                    .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.teal)
                .accessibilityHint("Mostra tutti gli elementi")
            }
        }
    }
}

private extension DashboardView {
    var tomorrowHomeworkItems: [HomeworkItem] {
        guard let registro = client.dashboard?.registro else { return [] }
        let calendar = Calendar.current
        let today = Date()

        return registro.flatMap { entry in
            entry.compiti.enumerated().compactMap { index, compito in
                guard let dueDate = AtlasDate.parseSchoolDate(compito.dataConsegna),
                      calendar.isDate(dueDate, inSameDayAs: calendar.date(byAdding: .day, value: 1, to: today) ?? today) else {
                    return nil
                }
                return HomeworkItem(
                    id: "\(entry.pk)-\(index)-\(compito.dataConsegna)",
                    subject: entry.materia,
                    teacher: entry.docente,
                    dueDate: AtlasDate.shortDate(from: compito.dataConsegna),
                    text: compito.compito
                )
            }
        }
        .sorted {
            if $0.dueDate == $1.dueDate { return $0.id < $1.id }
            return $0.dueDate < $1.dueDate
        }
    }

    var allPromemoria: [Promemoria] {
        upcomingPromemoria(from: client.dashboard?.promemoria ?? [])
    }

    func reminderDate(for item: Promemoria) -> Date? {
        AtlasDate.parseSchoolDateTime(day: item.datGiorno, time: item.oraInizio)
    }

    func reminderDateText(for item: Promemoria) -> String {
        let day = AtlasDate.shortDate(from: item.datGiorno)
        let time = item.oraInizio.trimmingCharacters(in: .whitespacesAndNewlines)
        return time.isEmpty ? day : "\(day) · \(time)"
    }

    func upcomingPromemoria(from items: [Promemoria]) -> [Promemoria] {
        let now = Date()
        let dated = items.map { (item: $0, date: reminderDate(for: $0)) }
        let upcoming = dated.filter { ($0.date ?? .distantPast) >= now }
        let source = upcoming.isEmpty ? dated : upcoming

        return source
            .sorted {
                let leftDate = $0.date ?? .distantFuture
                let rightDate = $1.date ?? .distantFuture
                if leftDate == rightDate { return $0.item.pk < $1.item.pk }
                return leftDate < rightDate
            }
            .map(\.item)
    }
}
