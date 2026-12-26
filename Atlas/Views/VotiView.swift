//
//  VotiView.swift
//  Atlas
//
//  Created by Francesco on 10/05/26.
//

import Charts
import SwiftUI

func averageColor(_ avg: Double) -> Color {
    switch avg {
    case 6...: .green
    case 5..<6: .orange
    default: .red
    }
}

struct VotiView: View {
    @EnvironmentObject var client: ArgoClient

    private var voti: [Voto] { client.dashboard?.voti ?? [] }
    private var periodi: [Periodo] {
        let list = client.dashboard?.listaPeriodi ?? []
        return list.sorted { lhs, rhs in
            periodoOrder(lhs.codPeriodo) < periodoOrder(rhs.codPeriodo)
        }
    }

    @State private var selectedPeriodoID: String?
    @State private var searchText = ""
    @State private var errorMessage: String?

    private var defaultPeriodo: Periodo? {
        let today = Date()
        let calendar = Calendar.current
        let current = periodi.first { periodo in
            guard periodo.codPeriodo != "*" else { return false }
            guard let start = AtlasDate.parseSchoolDate(periodo.datInizio ?? periodo.dataInizio),
                  let end = AtlasDate.parseSchoolDate(periodo.datFine ?? periodo.dataFine) else {
                return false
            }
            let endOfPeriod = calendar.date(byAdding: .day, value: 1, to: end) ?? end
            return today >= start && today < endOfPeriod
        }

        return current
        ?? periodi.first(where: { $0.codPeriodo == "*" })
        ?? periodi.first
    }

    private var selectedPeriodo: Periodo? {
        if let selectedPeriodoID,
           let selected = periodi.first(where: { $0.pkPeriodo == selectedPeriodoID }) {
            return selected
        }
        return defaultPeriodo
    }

    private var published: MediaPeriodo? {
        guard let data = client.dashboard else { return nil }
        if let code = selectedPeriodo?.codPeriodo, code != "*" {
            return data.mediaPerPeriodo?[code]
        }
        return MediaPeriodo(mediaGenerale: data.mediaGenerale, listaMaterie: data.mediaMaterie, mediaMese: data.mediaPerMese ?? [:])
    }

    private var periodiFiltrati: [Voto] {
        guard let periodo = selectedPeriodo, periodo.codPeriodo != "*" else { return voti }
        guard let start = AtlasDate.parseSchoolDate(periodo.datInizio ?? periodo.dataInizio),
              let end = AtlasDate.parseSchoolDate(periodo.datFine ?? periodo.dataFine) else {
            return voti
        }
        let endOfPeriod = Calendar.current.date(byAdding: .day, value: 1, to: end) ?? end

        return voti.filter { voto in
            guard let votoDate = AtlasDate.parseSchoolDate(voto.datGiorno) else { return false }
            return votoDate >= start && votoDate < endOfPeriod
        }
    }

    private func periodoOrder(_ code: String) -> Int {
        switch code {
        case "1Q": return 0
        case "SF", "2Q": return 1
        case "*": return 2
        default: return 3
        }
    }

    private func periodoDisplayName(_ periodo: Periodo) -> String {
        switch periodo.codPeriodo {
        case "1Q":
            return "Primo Q"
        case "SF", "2Q":
            return "Secondo Q"
        case "*":
            return "Intero anno"
        default:
            return periodo.descrizione.capitalized
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AtlasBackground()

                Group {
                    if voti.isEmpty {
                        emptyState
                    } else {
                        VStack(spacing: 0) {
                            if !periodi.isEmpty {
                                periodPicker
                            }

                            SubjectsListView(
                                voti: periodiFiltrati,
                                published: published,
                                searchText: searchText
                            ) {
                                await reload()
                            }
                        }
                        .searchable(
                            text: $searchText,
                            placement: .navigationBarDrawer(displayMode: .automatic),
                            prompt: "Cerca una materia"
                        )
                        .sensoryFeedback(.selection, trigger: selectedPeriodoID)
                    }
                }
            }
            .navigationTitle("Voti")
            .onAppear {
                if selectedPeriodoID == nil {
                    selectedPeriodoID = defaultPeriodo?.pkPeriodo
                }
            }
            .errorAlert($errorMessage, title: "Aggiornamento non riuscito")
        }
    }

    private var periodPicker: some View {
        Picker("Periodo", selection: $selectedPeriodoID) {
            ForEach(periodi, id: \.pkPeriodo) { periodo in
                Text(periodoDisplayName(periodo))
                    .tag(Optional(periodo.pkPeriodo))
            }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, 18)
        .padding(.vertical, 8)
        .accessibilityLabel("Periodo dei voti")
        .onChange(of: periodi.map(\.pkPeriodo)) { _, ids in
            if let selectedPeriodoID, !ids.contains(selectedPeriodoID) {
                self.selectedPeriodoID = defaultPeriodo?.pkPeriodo
            }
        }
        .animation(.snappy, value: selectedPeriodoID)
    }

    private var emptyState: some View {
        ScrollView {
            ContentUnavailableView {
                Label("Nessun voto", systemImage: "star.slash")
            } description: {
                Text("Non ci sono voti disponibili. Trascina verso il basso o tocca Aggiorna.")
            } actions: {
                Button("Aggiorna") {
                    Task { await reload() }
                }
                .buttonStyle(.borderedProminent)
                .tint(AtlasTheme.accent)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 80)
        }
        .refreshable { await reload() }
    }

    private func reload() async {
        do {
            try await client.refreshDashboard()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct SubjectsListView: View {
    let voti: [Voto]
    let published: MediaPeriodo?
    let searchText: String
    var onRefresh: (() async -> Void)? = nil

    private var subjects: [(String, [Voto])] {
        Dictionary(grouping: voti, by: \.desMateria)
            .map { ($0.key, $0.value) }
            .sorted { $0.0.localizedStandardCompare($1.0) == .orderedAscending }
    }

    private var filteredSubjects: [(String, [Voto])] {
        guard !searchText.isEmpty else { return subjects }
        return subjects.filter { $0.0.localizedCaseInsensitiveContains(searchText) }
    }

    var body: some View {
        let stats = VoteStats(votes: voti, publishedAverage: published?.mediaGenerale)
        Group {
            if filteredSubjects.isEmpty {
                if searchText.isEmpty {
                    ContentUnavailableView("Nessun voto in questo periodo", systemImage: "chart.bar")
                } else {
                    ContentUnavailableView.search(text: searchText)
                }
            } else {
                List {
                    if searchText.isEmpty && stats.count > 0 {
                        Section(stats.count == 1 ? "Riepilogo · 1 voto" : "Riepilogo · \(stats.count) voti") {
                            VStack(spacing: 4) {
                                GradeSummaryCard(stats: stats)
                                MonthlyTrend(values: published?.mediaMese ?? [:])
                            }
                        }
                    }

                    Section {
                        ForEach(filteredSubjects, id: \.0) { materia, grades in
                            let summary = grades.first.flatMap { published?.listaMaterie[$0.pkMateria] }
                            NavigationLink {
                                SubjectDetailView(subject: materia, votes: grades, summary: summary)
                            } label: {
                                SubjectRow(materia: materia, grades: grades, summary: summary)
                            }
                        }
                    } header: {
                        Text(searchText.isEmpty ? "Materie" : "Risultati") + Text(" (\(filteredSubjects.count))")
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .refreshable { await onRefresh?() }
    }
}

struct SubjectRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let materia: String
    let grades: [Voto]
    let summary: MediaMateria?

    private var teacher: String {
        grades.first(where: {
            !$0.docente.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        })?.docente ?? ""
    }

    var body: some View {
        let stats = VoteStats(votes: grades, publishedAverage: summary?.mediaMateria)
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(materia)
                    .font(.body.weight(.medium))
                Text([teacher, grades.count == 1 ? "1 voto" : "\(grades.count) voti"]
                    .filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if stats.count >= 3 && typeSize <= .large {
                let recent = grades.filter { $0.faMenoMedia != "S" }.newestFirst.prefix(8).reversed()
                Chart(Array(recent.enumerated()), id: \.offset) { index, vote in
                    LineMark(x: .value("Ordine", index), y: .value("Voto", vote.numericGrade))
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                }
                .chartYScale(domain: 0...10)
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .frame(width: 50, height: 30)
                .foregroundStyle(AtlasTheme.accent)
                .accessibilityHidden(true)
            }
            Text(stats.averageText)
                .font(.headline.monospacedDigit())
                .foregroundStyle(stats.average.map(averageColor) ?? .secondary)
                .accessibilityLabel(stats.average == nil ? "Media non disponibile" : "Media \(stats.averageText)")
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

struct GradeSummaryCard: View {
    let stats: VoteStats
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize >= .xxLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 20))
        layout {
            VStack(alignment: .leading, spacing: 4) {
                Text("Media")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                Text(stats.averageText)
                    .font(.largeTitle.bold())
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            .accessibilityElement(children: .combine)
            if typeSize < .xxLarge { Spacer(minLength: 0) }
            VStack(spacing: 6) {
                bound("Massimo", stats.maxVote, "arrow.up.right")
                bound("Minimo", stats.minVote, "arrow.down.right")
            }
            .fixedSize(horizontal: typeSize < .xxLarge, vertical: false)
        }
        .padding(.vertical, 6)
    }

    private func bound(_ title: String, _ value: Double, _ icon: String) -> some View {
        LabeledContent {
            Text(value.formatted(.number.precision(.fractionLength(1...2))))
                .monospacedDigit()
                .fontWeight(.semibold)
        } label: {
            Label(title, systemImage: icon)
                .foregroundStyle(.secondary)
        }
        .font(.subheadline)
    }
}

struct SubjectDetailView: View {
    let subject: String
    let votes: [Voto]
    let summary: MediaMateria?
    @State private var selectedVote: Voto? = nil

    var body: some View {
        let sortedVotes = votes.newestFirst
        let stats = VoteStats(votes: votes, publishedAverage: summary?.mediaMateria)
        List {
            Section("Andamento") {
                GradeTrend(votes: sortedVotes, stats: stats)
                if let summary {
                    if summary.mediaScritta > 0 {
                        LabeledContent("Scritto", value: summary.mediaScritta.formatted(.number.precision(.fractionLength(2))))
                    }
                    if summary.mediaOrale > 0 {
                        LabeledContent("Orale", value: summary.mediaOrale.formatted(.number.precision(.fractionLength(2))))
                    }
                }
            }
            GradeSimulator(stats: stats)
            Section("Voti (\(votes.count))") {
                ForEach(sortedVotes) { voto in
                    Button { selectedVote = voto } label: {
                        VotoRow(voto: voto)
                    }
                    .buttonStyle(.pressableCard)
                    .copyMenu(voto.copyText)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(subject)
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: selectedVote?.pk)
        .sheet(item: $selectedVote) { voto in
            VoteDetailView(voto: voto)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

}

private struct GradeTrend: View {
    private struct Sample: Identifiable {
        let vote: Voto
        let date: Date
        var id: String { vote.pk }
    }

    let stats: VoteStats
    private let samples: [Sample]
    @State private var selectedDate: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(votes: [Voto], stats: VoteStats) {
        self.stats = stats
        samples = votes.reversed().compactMap { vote in
            guard let date = AtlasDate.parseSchoolDate(vote.datGiorno) else { return nil }
            return Sample(vote: vote, date: date)
        }
    }

    private var highlighted: Sample? {
        guard let selectedDate else { return nil }
        return samples.min {
            abs($0.date.timeIntervalSince(selectedDate)) < abs($1.date.timeIntervalSince(selectedDate))
        }
    }

    var body: some View {
        let selection = highlighted
        VStack(alignment: .leading, spacing: 12) {
            if stats.count > 0 {
                GradeSummaryCard(stats: stats)
            }
            if !samples.isEmpty {
                Chart {
                    if let average = stats.average {
                        RuleMark(y: .value("Media", average))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                            .foregroundStyle(.secondary)
                    }
                    ForEach(samples) { sample in
                        LineMark(x: .value("Data", sample.date), y: .value("Voto", sample.vote.numericGrade))
                            .foregroundStyle(AtlasTheme.accent)
                            .lineStyle(StrokeStyle(lineWidth: 2.5, lineJoin: .round))
                        PointMark(x: .value("Data", sample.date), y: .value("Voto", sample.vote.numericGrade))
                            .symbolSize(selection?.date == sample.date ? 90 : 36)
                            .foregroundStyle(AtlasTheme.accent)
                    }
                    if let selection {
                        RuleMark(x: .value("Data", selection.date))
                            .foregroundStyle(AtlasTheme.accent.opacity(0.5))
                            .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                                VStack(spacing: 2) {
                                    Text(AtlasDate.shortDate(from: selection.vote.datGiorno))
                                        .font(.caption)
                                    Text(samples.filter { $0.date == selection.date }.map { $0.vote.codCodice }.joined(separator: " · "))
                                        .font(.headline)
                                }
                                .padding(8)
                                .atlasGlass(in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                    }
                }
                .chartXSelection(value: $selectedDate)
                .chartXScale(range: .plotDimension(padding: 12))
                .chartYScale(range: .plotDimension(startPadding: 8, endPadding: 60))
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 3)) {
                        AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                    }
                }
                .frame(height: 220)
                .animation(reduceMotion ? nil : .snappy(duration: 0.18), value: selection?.date)
                .sensoryFeedback(.selection, trigger: selection?.date) { _, date in date != nil }
                .accessibilityLabel("Andamento dei voti")
            }
        }
        .padding(.vertical, 8)
    }
}

struct VoteDetailView: View {
    let voto: Voto
    @Environment(\.dismiss) private var dismiss

    private var gradeColor: Color { averageColor(voto.numericGrade) }

    var body: some View {
        NavigationStack {
            ZStack {
                AtlasBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        heroCard

                        if !voto.descrizioneProva.isEmpty {
                            textCard(title: "Prova", icon: "doc.text.fill", text: voto.descrizioneProva)
                        }

                        if !voto.desCommento.isEmpty {
                            textCard(title: "Commento", icon: "text.bubble.fill", text: voto.desCommento)
                        }

                        VStack(alignment: .leading, spacing: 14) {
                            VoteInfoRow(
                                title: "Data",
                                value: AtlasDate.shortDate(from: voto.datGiorno),
                                icon: "calendar"
                            )
                            Divider()
                            VoteInfoRow(
                                title: "Docente",
                                value: voto.docente,
                                icon: "person.fill"
                            )
                            if voto.faMenoMedia == "S" {
                                Divider()
                                HStack(alignment: .top, spacing: 10) {
                                    IconBadge(systemName: "info.circle.fill", color: .orange, size: 28)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Non conta nella media")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(.orange)
                                        Text("Questo voto è escluso dal calcolo della media.")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .atlasCard()
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 18)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("Dettaglio voto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Chiudi") { dismiss() }
                }
            }
        }
    }

    private var heroCard: some View {
        VStack(spacing: 6) {
            Text(voto.codCodice)
                .font(.largeTitle.bold())
                .foregroundStyle(gradeColor)
                .accessibilityLabel("Voto \(voto.codCodice)")
            Text(voto.desMateria)
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
    }

    private func textCard(title: String, icon: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.subheadline)
                    .foregroundStyle(AtlasTheme.accent)
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            Text(text)
                .font(.subheadline)
                .foregroundStyle(.primary)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .atlasCard()
    }
}

struct VoteInfoRow: View {
    let title: String
    let value: String
    var icon: String? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if let icon {
                IconBadge(systemName: icon, color: AtlasTheme.accent, size: 28)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

struct VotoRow: View {
    let voto: Voto
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 14))
        layout {
            GradeBadge(vote: voto)
            VStack(alignment: .leading, spacing: 3) {
                if !voto.descrizioneProva.isEmpty {
                    Text(voto.descrizioneProva)
                        .font(.body.weight(.medium))
                        .lineLimit(2)
                }
                Text(voto.docente)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if voto.faMenoMedia == "S" {
                    Text("Escluso dalla media")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            Text(AtlasDate.shortDate(from: voto.datGiorno))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

extension Voto {
    var copyText: String {
        "\(desMateria) · \(codCodice) · \(AtlasDate.shortDate(from: datGiorno))"
    }
}

struct GradeBadge: View {
    let vote: Voto

    var body: some View {
        let color = vote.faMenoMedia == "S" ? Color.secondary : averageColor(vote.numericGrade)
        Text(vote.codCodice)
            .font(.title3.bold().monospacedDigit())
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .frame(minWidth: 46, minHeight: 46)
            .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
            .accessibilityLabel("Voto \(vote.codCodice)")
    }
}
