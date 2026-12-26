//
//  DashboardView.swift
//  Atlas
//
//  Created by Francesco on 10/05/26.
//

import SwiftUI

struct DashboardView: View {
    @EnvironmentObject var client: ArgoClient
    @Binding var selectedTab: AppTab

    let notices: [CommunicationDisplayItem]
    @AppStorage("home.showGrades") private var showGrades = true
    @AppStorage("home.showNotices") private var showNotices = true
    @AppStorage("home.showAgenda") private var showWeek = true

    private var featuredNotices: [CommunicationDisplayItem] {
        let unread = notices.lazy.filter(\.isUnread).prefix(2)
        return Array(unread) + Array(notices.lazy.filter { !$0.isUnread }.prefix(2 - unread.count))
    }

    @State private var isRefreshing = false
    @State private var showAgenda = false
    @State private var agendaStart: Date?
    @State private var showAttendance = false
    @State private var latestGrade: Voto?
    @State private var today = Calendar.current.startOfDay(for: Date())
    @State private var agenda = SchoolAgenda(entries: [], reminders: [])
    @State private var selectedCommunication: CommunicationDisplayItem?
    @State private var errorMessage: String?
    @State private var refreshSuccessCount = 0

    var body: some View {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: today) ?? today
        let tomorrowCount = agenda.remainingHomework(on: tomorrow, completed: client.completedHomework)

        NavigationStack {
            ZStack {
                AtlasBackground()

                ScrollView {
                    LazyVStack(spacing: 16) {
                        if client.dashboard != nil, let profile = client.profile {
                            StudentGreeting(name: profile.alunno.nome, fullName: profile.alunno.nominativo) { selectedTab = .profilo }
                        }

                        if let db = client.dashboard {
                            if client.showingSavedData {
                                Label("Dati salvati · \(db.dataAggiornamento.formatted(date: .abbreviated, time: .shortened))", systemImage: "icloud.slash")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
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

                            if showWeek {
                                AgendaWeek(agenda: agenda, today: today) { date in
                                    agendaStart = date
                                    showAgenda = true
                                }
                            }

                            if showGrades {
                                PreviewSection(
                                    title: "Ultimi voti",
                                    change: MonthlyChange(values: db.mediaPerMese ?? [:], date: today),
                                    items: Array(db.voti.newestFirst.prefix(3)),
                                    id: \.pk,
                                    action: { selectedTab = .voti }
                                ) { vote in
                                    Button { latestGrade = vote } label: {
                                        HStack(spacing: 14) {
                                            GradeBadge(vote: vote)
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
                                    .copyMenu(vote.copyText)
                                }
                            }

                            if showNotices {
                                PreviewSection(
                                    title: "Bacheca",
                                    items: featuredNotices,
                                    id: \.id,
                                    action: { selectedTab = .bacheca }
                                ) { item in
                                    Button { selectedCommunication = item } label: { item.card }
                                        .buttonStyle(.pressableCard)
                                        .copyMenu(item.message.isEmpty ? item.title : item.message)
                                }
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
                    if client.dashboard == nil {
                        emptyDashboard
                            .containerRelativeFrame(.vertical)
                    }
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.always, axes: .vertical)
                .refreshable {
                    await Task { await refresh() }.value
                }
            }
            .navigationTitle("Oggi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Section("Mostra nella Home") {
                            Toggle("La tua settimana", isOn: $showWeek)
                            Toggle("Ultimi voti", isOn: $showGrades)
                            Toggle("Bacheca", isOn: $showNotices)
                        }
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                    .accessibilityLabel("Personalizza Home")
                }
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
            .errorAlert($errorMessage, title: "Aggiornamento non riuscito")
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
                item.detail(using: client)
            }
        }
    }

    @ViewBuilder
    private var emptyDashboard: some View {
        if isRefreshing || client.isLoading {
            VStack(spacing: 18) {
                ProgressView("Caricamento in corso…")
                HStack(spacing: 8) {
                    ForEach(0..<3, id: \.self) { _ in
                        VStack(spacing: 10) {
                            Circle().frame(width: 32, height: 32)
                            Capsule().frame(width: 52, height: 18)
                            Capsule().frame(width: 70, height: 10)
                        }
                        .foregroundStyle(.quaternary)
                        .padding(.vertical, 18)
                        .frame(maxWidth: .infinity)
                        .atlasCard()
                    }
                }
                .accessibilityHidden(true)
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: 720)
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
    var change: MonthlyChange? = nil
    let items: [Item]
    let id: KeyPath<Item, ID>
    let action: () -> Void
    @ViewBuilder let content: (Item) -> Content

    var body: some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                SectionLink(title: title, action: action)
                if let change {
                    let months = MonthlyTrend.labels
                    let delta = change.difference.formatted(.number.sign(strategy: .always(includingZero: false)).precision(.fractionLength(2)))
                    Text("Media mensile · \(months[change.current - 1]) \(delta) rispetto a \(months[change.previous - 1])")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                        .padding(.bottom, 6)
                }
                AtlasRowGroup(items: items, id: id, content: content)
            }
        }
    }
}

struct StudentGreeting: View {
    let name: String
    let fullName: String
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
                Text("\(greeting), \(name.isEmpty ? fullName : name)")
                    .font(.title.bold())
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            Button(action: openProfile) {
                StudentMonogram(name: fullName, interactive: true)
            }
            .buttonStyle(.pressableCard)
            .accessibilityLabel("Apri profilo")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
                metrics(stacked: false)
            }
        }
        .buttonStyle(PressableCardStyle(scale: 0.96))
    }

    private func metrics(stacked: Bool) -> some View {
        let layout = stacked
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Button(action: onAverageTap) {
                StatCard(
                    title: "Media", detail: "Generale",
                    value: VoteStats(votes: dashboard.voti, publishedAverage: dashboard.mediaGenerale).averageText,
                    icon: "chart.bar.fill", tint: .blue, stacked: stacked
                )
            }
            .accessibilityHint("Mostra i voti")
            Button(action: onHomeworkTap) {
                StatCard(
                    title: "Da fare", detail: "Per domani",
                    value: "\(tomorrowHomeworkCount)",
                    icon: "backpack.fill", tint: .orange, stacked: stacked
                )
            }
            .accessibilityHint("Apri l’agenda")
            Button(action: onEventsTap) {
                StatCard(
                    title: "Appello", detail: "Da giustificare",
                    value: "\(dashboard.appello.filter(\.needsJustification).count)",
                    icon: "calendar.badge.clock", tint: .purple, stacked: stacked
                )
            }
            .accessibilityHint("Mostra le presenze")
        }
    }
}
