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
    @State private var showAgenda = false
    @State private var agendaStart: Date?
    @State private var showAttendance = false
    @State private var latestGrade: Voto?
    @State private var today = Calendar.current.startOfDay(for: Date())
    @State private var agenda = SchoolAgenda(entries: [], reminders: [])
    @State private var selectedCommunication: BachecaItem?
    @State private var errorMessage: String?
    @State private var refreshSuccessCount = 0

    var body: some View {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: today) ?? today
        let tomorrowCount = agenda.days[tomorrow]?.filter { !$0.isReminder }.count ?? 0

        NavigationStack {
            ZStack {
                AtlasBackground()

                ScrollView {
                    LazyVStack(spacing: 22) {
                        if client.dashboard != nil, let profile = client.profile {
                            StudentGreeting(profile: profile) { selectedTab = .profilo }
                        }

                        if let db = client.dashboard {
                            StatsRow(
                                dashboard: db,
                                tomorrowHomeworkCount: tomorrowCount,
                                onAverageTap: { selectedTab = .voti },
                                onHomeworkTap: {
                                    agendaStart = tomorrow
                                    showAgenda = true
                                },
                                onEventsTap: { showAttendance = true }
                            )

                            AgendaWeek(agenda: agenda, today: today) { date in
                                agendaStart = date
                                showAgenda = true
                            }

                            PreviewSection(
                                title: "Ultimi voti",
                                items: Array(db.voti.sorted { $0.datGiorno > $1.datGiorno }.prefix(3)),
                                id: \.pk,
                                action: { selectedTab = .voti }
                            ) { vote in
                                Button { latestGrade = vote } label: {
                                    HStack(spacing: 14) {
                                        Text(vote.codCodice)
                                            .font(.title2.bold())
                                            .foregroundStyle(averageColor(vote.valore))
                                            .frame(minWidth: 42)
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(vote.desMateria).font(.headline)
                                            Text(AtlasDate.shortDate(from: vote.datGiorno))
                                                .font(.subheadline).foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                                    }
                                    .padding(.vertical, 8)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.pressableCard)
                            }

                            PreviewSection(
                                title: "Bacheca",
                                items: Array(db.bacheca.sorted { $0.data > $1.data }.prefix(2)),
                                id: \.pk,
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
                                        unread: !item.isPresaVisione && !client.openedNotices.contains("bacheca-\(item.pk)"),
                                        accentColor: AtlasTheme.accent,
                                        attachmentCount: item.listaAllegati.count
                                    )
                                }
                                .buttonStyle(.pressableCard)
                            }

                            Text("Aggiornato \(db.dataAggiornamento.formatted(date: .abbreviated, time: .shortened))")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 4)
                        }
                    }
                    .padding(.horizontal, 20)
                    .frame(maxWidth: 720)
                    .padding(.top, 12)
                    .padding(.bottom, 28)
                }
                .scrollIndicators(.hidden)

                if client.dashboard == nil {
                    if isRefreshing || client.isLoading {
                        ProgressView("Caricamento in corso…")
                            .padding(20)
                            .atlasCard()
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
                            .tint(AtlasTheme.accent)
                        }
                    }
                }
            }
            .navigationTitle("Oggi")
            .navigationBarTitleDisplayMode(.inline)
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
            .sensoryFeedback(.success, trigger: refreshSuccessCount)
            .onChange(of: client.dashboard?.dataAggiornamento, initial: true) { _, _ in
                agenda = SchoolAgenda(entries: client.dashboard?.registro ?? [], reminders: client.dashboard?.promemoria ?? [])
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
                today = Calendar.current.startOfDay(for: Date())
            }
            .sensoryFeedback(.selection, trigger: showAgenda) { _, shown in shown }
            .navigationDestination(isPresented: $showAgenda) { AgendaView(agenda: agenda, start: agendaStart) }
            .sensoryFeedback(.selection, trigger: showAttendance) { _, shown in shown }
            .navigationDestination(isPresented: $showAttendance) {
                if let data = client.dashboard { AttendanceView(data: data) }
            }
            .sheet(item: $latestGrade) { grade in
                VoteDetailView(voto: grade)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
            .sheet(item: $selectedCommunication) { item in
                CommunicationDetailView(
                    title: item.autore.isEmpty ? "Comunicazione" : item.autore,
                    subtitle: item.categoria.isEmpty ? "Bacheca scuola" : item.categoria,
                    dateText: AtlasDate.shortDate(from: item.data),
                    message: item.messaggio,
                    attachments: item.listaAllegati,
                    schoolNotice: item
                )
                .onAppear { client.openedNotices.insert("bacheca-\(item.pk)") }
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

struct PreviewSection<Item, ID: Hashable, Content: View>: View {
    let title: String
    let items: [Item]
    let id: KeyPath<Item, ID>
    let action: () -> Void
    @ViewBuilder let content: (Item) -> Content

    var body: some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Button(action: action) {
                    HStack(spacing: 6) {
                        Text(title)
                            .font(.title2.bold())
                        Image(systemName: "chevron.right")
                            .font(.headline)
                            .foregroundStyle(.tertiary)
                    }
                    .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(.isHeader)
                .accessibilityHint("Mostra tutto")
                VStack(spacing: 0) {
                    ForEach(items, id: id) { item in
                        if item[keyPath: id] != items.first?[keyPath: id] {
                            Divider()
                        }
                        content(item)
                            .padding(.vertical, 6)
                    }
                }
                .padding(.horizontal, 16)
                .atlasCard()
            }
        }
    }
}

struct StudentGreeting: View {
    let profile: Profilo
    let openProfile: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12: return "Buongiorno"
        case 12..<18: return "Buon pomeriggio"
        default: return "Buonasera"
        }
    }

    private var todayText: String {
        let text = Date.now.formatted(
            .dateTime
                .locale(Locale(identifier: "it_IT"))
                .weekday(.wide)
                .day()
                .month(.wide)
        )
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(spacing: 16))
        layout {
            VStack(alignment: .leading, spacing: 5) {
                Text(todayText)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                Text("\(greeting), \(profile.alunno.nominativo)")
                    .font(.title.bold())
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            Button(action: openProfile) {
                StudentMonogram(name: profile.alunno.nominativo, interactive: true)
            }
            .buttonStyle(.pressableCard)
            .accessibilityLabel("Apri profilo")
        }
    }
}

struct StatsRow: View {
    let dashboard: DashboardDati
    let tomorrowHomeworkCount: Int
    let onAverageTap: () -> Void
    let onHomeworkTap: () -> Void
    let onEventsTap: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize >= .xLarge {
                metrics(stacked: true)
            } else {
                ViewThatFits(in: .horizontal) {
                    metrics(stacked: false)
                    metrics(stacked: true)
                }
            }
        }
        .buttonStyle(PressableCardStyle(scale: 0.96))
        .atlasGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func metrics(stacked: Bool) -> some View {
        let layout = stacked
            ? AnyLayout(VStackLayout(spacing: 0))
            : AnyLayout(HStackLayout(spacing: 0))
        return layout {
            Button(action: onAverageTap) {
                StatCard(
                    title: "Media", detail: "Generale",
                    value: dashboard.mediaGenerale.formatted(.number.precision(.fractionLength(2))),
                    icon: "chart.bar.fill", tint: .blue, stacked: stacked
                )
            }
            .accessibilityHint("Mostra i voti")
            separator(stacked: stacked)
            Button(action: onHomeworkTap) {
                StatCard(
                    title: "Compiti", detail: "Per domani",
                    value: "\(tomorrowHomeworkCount)",
                    icon: "backpack.fill", tint: .orange, stacked: stacked
                )
            }
            .accessibilityHint("Apri l’agenda")
            separator(stacked: stacked)
            Button(action: onEventsTap) {
                StatCard(
                    title: "Eventi", detail: "Appello",
                    value: "\(dashboard.appello.count)",
                    icon: "calendar", tint: .purple, stacked: stacked
                )
            }
            .accessibilityHint("Mostra le presenze")
        }
        .padding(.horizontal, stacked ? 16 : 8)
        .padding(.vertical, stacked ? 4 : 0)
    }

    private func separator(stacked: Bool) -> some View {
        Divider()
            .frame(height: stacked ? nil : 64)
            .accessibilityHidden(true)
    }
}
