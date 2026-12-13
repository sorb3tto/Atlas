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

private func countedGrades(_ grades: [Voto]) -> [Voto] {
    grades.filter { $0.faMenoMedia != "S" }
}

func calculateAverage(_ grades: [Voto]) -> Double {
    VoteStats(votes: grades).average
}

struct VoteStats {
    let votes: [Voto]

    private var countedVotes: [Voto] {
        countedGrades(votes)
    }

    var count: Int {
        countedVotes.count
    }

    var average: Double {
        guard !countedVotes.isEmpty else { return 0 }
        return countedVotes.reduce(into: 0) { $0 += $1.valore } / Double(countedVotes.count)
    }

    var minVote: Double {
        countedVotes.map(\.valore).min() ?? 0
    }

    var maxVote: Double {
        countedVotes.map(\.valore).max() ?? 0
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
                            searchText: searchText
                        ) {
                            await reload()
                        }
                    }
                    .searchable(
                        text: $searchText,
                        placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Cerca una materia"
                    )
                    .sensoryFeedback(.selection, trigger: selectedPeriodoID)
                }
            }
            .navigationTitle("Voti")
            .errorAlert($errorMessage, title: "Aggiornamento non riuscito")
        }
    }

    private var periodPicker: some View {
        Picker(
            "Periodo",
            selection: Binding(
                get: { selectedPeriodo?.pkPeriodo ?? "" },
                set: { selectedPeriodoID = $0 }
            )
        ) {
            ForEach(periodi, id: \.pkPeriodo) { periodo in
                Text(periodoDisplayName(periodo))
                    .tag(periodo.pkPeriodo)
            }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .onChange(of: periodi.map(\.pkPeriodo)) { _, ids in
            if let selectedPeriodoID, !ids.contains(selectedPeriodoID) {
                self.selectedPeriodoID = nil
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
                .tint(.teal)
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
    let searchText: String
    var onRefresh: (() async -> Void)? = nil

    private var stats: VoteStats {
        VoteStats(votes: voti)
    }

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
        Group {
            if filteredSubjects.isEmpty {
                ContentUnavailableView.search(text: searchText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    if searchText.isEmpty && stats.count > 0 {
                        Section {
                            GradeSummaryCard(stats: stats)
                                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                                .listRowBackground(Color.clear)
                        } header: {
                            Text("Riepilogo periodo")
                        }
                    }

                    Section {
                        ForEach(filteredSubjects, id: \.0) { materia, grades in
                            NavigationLink {
                                SubjectDetailView(subject: materia, votes: grades)
                            } label: {
                                SubjectRow(materia: materia, grades: grades)
                            }
                        }
                    } header: {
                        Text(searchText.isEmpty ? "Materie" : "Risultati")
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .refreshable { await onRefresh?() }
    }
}

struct SubjectRow: View {
    let materia: String
    let grades: [Voto]

    private var average: Double {
        calculateAverage(grades)
    }

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(averageColor(average).opacity(0.15))
                    .frame(width: 48, height: 48)

                Text(String(format: "%.1f", average))
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(averageColor(average))
            }

            VStack(alignment: .leading, spacing: 7) {
                Text(materia)
                    .font(.subheadline.bold())
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                HStack(spacing: 8) {
                    ProgressView(value: min(max(average, 0), 10), total: 10)
                        .tint(averageColor(average))
                    Text(grades.count == 1 ? "1 voto" : "\(grades.count) voti")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .fixedSize()
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(materia), media \(String(format: "%.1f", average)), \(grades.count) voti")
    }
}

struct GradeSummaryCard: View {
    let stats: VoteStats

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Media generale")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(String(format: "%.1f", stats.average))
                        .font(.system(size: 40, weight: .bold, design: .rounded))
                        .foregroundStyle(averageColor(stats.average))
                        .contentTransition(.numericText())
                        .monospacedDigit()
                }

                Spacer(minLength: 12)

                Text(stats.count == 1 ? "1 voto" : "\(stats.count) voti")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color(.secondarySystemGroupedBackground), in: Capsule())
            }

            HStack(spacing: 0) {
                SummaryMetric(title: "Massimo", value: String(format: "%.1f", stats.maxVote), color: .green)
                SummaryDivider()
                SummaryMetric(title: "Minimo", value: String(format: "%.1f", stats.minVote), color: .red)
            }
        }
        .padding(16)
        .applyLiquidGlassBackground(cornerRadius: 22)
        .accessibilityElement(children: .combine)
        .animation(.snappy, value: stats.average)
    }
}

struct SubjectDetailView: View {
    let subject: String
    let votes: [Voto]
    @State private var selectedVote: Voto? = nil

    private var sortedVotes: [Voto] {
        votes.sorted { lhs, rhs in
            let left = AtlasDate.parseSchoolDate(lhs.datGiorno) ?? .distantPast
            let right = AtlasDate.parseSchoolDate(rhs.datGiorno) ?? .distantPast
            if left == right { return lhs.pk > rhs.pk }
            return left > right
        }
    }

    private var chronologicalVotes: [Voto] {
        Array(sortedVotes.reversed())
    }

    private var stats: VoteStats {
        VoteStats(votes: sortedVotes)
    }

    private var minChartVoto: Double {
        max(stats.minVote - 0.15, 0)
    }

    private var maxChartVoto: Double {
        min(stats.maxVote + 0.15, 10)
    }

    private var chartDomain: ClosedRange<Double> {
        let minimum = minChartVoto
        let maximum = maxChartVoto

        guard minimum < maximum else {
            return max(0, minimum - 0.5)...min(10, maximum + 0.5)
        }

        return minimum...maximum
    }

    var body: some View {
        List {
            Section {
                if sortedVotes.isEmpty {
                    Text("Nessun voto disponibile")
                        .foregroundStyle(.secondary)
                } else {
                    Chart {
                        ForEach(chronologicalVotes, id: \.pk) { voto in
                            let date = AtlasDate.parseSchoolDate(voto.datGiorno) ?? Date()

                            LineMark(
                                x: .value("Data", date),
                                y: .value("Voto", voto.valore)
                            )
                            .lineStyle(StrokeStyle(lineWidth: 3))
                            .foregroundStyle(.teal.opacity(0.5))
                            .interpolationMethod(.monotone)

                            PointMark(
                                x: .value("Data", date),
                                y: .value("Voto", voto.valore)
                            )
                            .symbolSize(38)
                            .foregroundStyle(averageColor(voto.valore))
                        }

                        RuleMark(y: .value("Media", stats.average))
                            .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                            .foregroundStyle(averageColor(stats.average).opacity(0.8))
                            .annotation(position: .trailing, alignment: .center) {
                                Text(String(format: "%.1f", stats.average))
                                    .font(.caption2.bold())
                                    .foregroundStyle(averageColor(stats.average))
                            }
                    }
                    .frame(height: 250)
                    .chartYScale(domain: chartDomain)
                    .padding(.vertical)
                    .accessibilityLabel("Andamento dei voti")
                }
            } header: {
                Text("Andamento")
            }

            Section {
                SummaryRow(title: "Media", value: String(format: "%.1f", stats.average), icon: "chart.line.uptrend.xyaxis", color: averageColor(stats.average))
                SummaryRow(title: "Massimo", value: String(format: "%.1f", stats.maxVote), icon: "arrow.up", color: .green)
                SummaryRow(title: "Minimo", value: String(format: "%.1f", stats.minVote), icon: "arrow.down", color: .red)
            } header: {
                Text("Statistiche")
            }

            Section {
                ForEach(sortedVotes) { voto in
                    Button {
                        selectedVote = voto
                    } label: {
                        VotoRow(voto: voto, hideSubject: true)
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                Text("Voti")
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

struct SummaryRow: View {
    let title: String
    let value: String
    let icon: String
    let color: Color

    var body: some View {
        HStack {
            Label(title, systemImage: icon)
                .foregroundStyle(.primary)
            Spacer()
            Text(value)
                .font(.headline)
                .foregroundStyle(color)
                .monospacedDigit()
                .contentTransition(.numericText())
        }
        .accessibilityElement(children: .combine)
    }
}

struct VoteDetailView: View {
    let voto: Voto
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(voto.desMateria)
                                    .font(.headline)
                                Text(voto.docente)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            Text(voto.codCodice)
                                .font(.system(size: 18, weight: .bold, design: .rounded))
                                .foregroundStyle(averageColor(voto.valore))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(averageColor(voto.valore).opacity(0.15), in: Capsule())
                                .accessibilityLabel("Voto \(voto.codCodice)")
                        }

                        if !voto.descrizioneProva.isEmpty {
                            Text(voto.descrizioneProva)
                                .font(.body)
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.leading)
                        }

                        VoteInfoRow(title: "Data", value: AtlasDate.shortDate(from: voto.datGiorno))

                        if !voto.desCommento.isEmpty {
                            VoteInfoRow(title: "Commento", value: voto.desCommento)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 20)
            }
            .scrollIndicators(.hidden)
            .navigationTitle("Dettaglio voto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Chiudi") { dismiss() }
                }
            }
        }
    }
}

struct VoteInfoRow: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(value)
                .font(.subheadline)
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
        }
    }
}

struct VotoRow: View {
    let voto: Voto
    var hideSubject: Bool = false

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(gradeColor.opacity(0.15))
                    .frame(width: 44, height: 44)
                Text(voto.codCodice)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(gradeColor)
            }

            VStack(alignment: .leading, spacing: 2) {
                if !hideSubject {
                    Text(voto.desMateria)
                        .font(.caption.bold())
                        .lineLimit(1)
                }
                Text(voto.docente)
                    .font(.caption)

                if !voto.descrizioneProva.isEmpty {
                    Text(voto.descrizioneProva)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }

            Spacer()

            Text(AtlasDate.shortDate(from: voto.datGiorno))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(voto.desMateria), \(voto.codCodice), \(AtlasDate.shortDate(from: voto.datGiorno))")
    }

    private var gradeColor: Color { averageColor(voto.valore) }
}
