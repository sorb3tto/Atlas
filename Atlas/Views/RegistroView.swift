//
//  RegistroView.swift
//  Atlas
//
//  Created by Francesco on 10/05/26.
//

import SwiftUI

struct RegistroView: View {
    @EnvironmentObject var client: ArgoClient

    @State private var selectedSubject: String?
    @State private var selectedTeacher: String?
    @State private var selectedDate: Date?
    @State private var showFilters = false
    @State private var errorMessage: String?

    private var allEntries: [RegistroEntry] {
        (client.dashboard?.registro ?? []).sorted { lhs, rhs in
            let left = AtlasDate.parseSchoolDate(lhs.datGiorno) ?? .distantPast
            let right = AtlasDate.parseSchoolDate(rhs.datGiorno) ?? .distantPast
            if left == right { return lhs.pk > rhs.pk }
            return left > right
        }
    }

    private var filteredEntries: [RegistroEntry] {
        allEntries.filter { entry in
            let subjectMatch = selectedSubject.isNilOrEmpty || entry.materia == selectedSubject
            let teacherMatch = selectedTeacher.isNilOrEmpty || entry.docente == selectedTeacher
            let dateMatch: Bool = {
                guard let selectedDate else { return true }
                guard let entryDate = AtlasDate.parseSchoolDate(entry.datGiorno) else { return false }
                return Calendar.current.isDate(entryDate, inSameDayAs: selectedDate)
            }()
            return subjectMatch && teacherMatch && dateMatch
        }
    }

    private var groupedByDay: [(day: String, entries: [RegistroEntry])] {
        Dictionary(grouping: filteredEntries) { AtlasDate.dayKey(from: $0.datGiorno) }
            .sorted { $0.key > $1.key }
            .map { (
                day: $0.key,
                entries: $0.value.sorted { lhs, rhs in
                    if lhs.ora == rhs.ora {
                        return lhs.materia.localizedStandardCompare(rhs.materia) == .orderedAscending
                    }
                    return lhs.ora < rhs.ora
                }
            )}
    }

    private var uniqueSubjects: [String] {
        Array(Set(allEntries.map { $0.materia })).sorted()
    }

    private var uniqueTeachers: [String] {
        Array(Set(allEntries.map { $0.docente })).sorted()
    }

    private var hasActiveFilters: Bool {
        !selectedSubject.isNilOrEmpty || !selectedTeacher.isNilOrEmpty || selectedDate != nil
    }

    private var activeFilterCount: Int {
        (selectedSubject.isNilOrEmpty ? 0 : 1)
            + (selectedTeacher.isNilOrEmpty ? 0 : 1)
            + (selectedDate == nil ? 0 : 1)
    }

    var body: some View {
        NavigationStack {
            Group {
                if allEntries.isEmpty {
                    ScrollView {
                        ContentUnavailableView {
                            Label("Nessuna voce", systemImage: "book.closed")
                        } description: {
                            Text("Il registro è vuoto. Trascina verso il basso per aggiornare.")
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
                } else {
                    VStack(spacing: 0) {
                        filterChips

                        if filteredEntries.isEmpty {
                            ContentUnavailableView {
                                Label("Nessun risultato", systemImage: "line.3.horizontal.decrease.circle")
                            } description: {
                                Text("Nessuna voce corrisponde ai filtri selezionati.")
                            } actions: {
                                Button("Rimuovi filtri") {
                                    withAnimation(.snappy) { resetFilters() }
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.teal)
                            }
                            .frame(maxHeight: .infinity)
                        } else {
                            List {
                                ForEach(groupedByDay, id: \.day) { group in
                                    Section {
                                        ForEach(group.entries) { entry in
                                            RegistroRow(entry: entry)
                                        }
                                    } header: {
                                        HStack {
                                            Text(formatDate(group.day))
                                            Spacer()
                                            Text(group.entries.count == 1 ? "1 lezione" : "\(group.entries.count) lezioni")
                                                .textCase(nil)
                                                .font(.caption2.weight(.medium))
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                            .listStyle(.insetGrouped)
                        }
                    }
                    .refreshable { await reload() }
                }
            }
            .navigationTitle("Registro")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: { showFilters = true }) {
                        ZStack(alignment: .topTrailing) {
                            Image(systemName: hasActiveFilters ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                                .foregroundStyle(hasActiveFilters ? Color.teal : Color.secondary)
                            if activeFilterCount > 0 {
                                Text("\(activeFilterCount)")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 15, height: 15)
                                    .background(.teal, in: Circle())
                                    .offset(x: 6, y: -5)
                            }
                        }
                    }
                    .accessibilityLabel("Filtri")
                    .accessibilityValue(hasActiveFilters ? "\(activeFilterCount) attivi" : "Nessun filtro attivo")
                }
            }
            .errorAlert($errorMessage, title: "Aggiornamento non riuscito")
            .sheet(isPresented: $showFilters) {
                FiltersView(
                    selectedSubject: $selectedSubject,
                    selectedTeacher: $selectedTeacher,
                    selectedDate: $selectedDate,
                    subjects: uniqueSubjects,
                    teachers: uniqueTeachers,
                    onReset: resetFilters
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
        }
    }

    @ViewBuilder
    private var filterChips: some View {
        if hasActiveFilters {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if let subject = selectedSubject, !subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        FilterChip(title: subject, systemImage: "book.closed") {
                            withAnimation(.snappy) { selectedSubject = nil }
                        }
                    }
                    if let teacher = selectedTeacher, !teacher.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        FilterChip(title: teacher, systemImage: "person") {
                            withAnimation(.snappy) { selectedTeacher = nil }
                        }
                    }
                    if let selectedDate {
                        FilterChip(
                            title: selectedDate.formatted(date: .abbreviated, time: .omitted),
                            systemImage: "calendar"
                        ) {
                            withAnimation(.snappy) { self.selectedDate = nil }
                        }
                    }

                    Button("Azzera") {
                        withAnimation(.snappy) { resetFilters() }
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.teal)
                    .padding(.horizontal, 4)
                    .accessibilityHint("Rimuove tutti i filtri")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
            .background(Color(.systemGroupedBackground))
        }
    }

    private func reload() async {
        do {
            try await client.refreshDashboard()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func resetFilters() {
        selectedSubject = nil
        selectedTeacher = nil
        selectedDate = nil
    }

    private func formatDate(_ dateString: String) -> String {
        AtlasDate.italianLongDay(from: dateString)
    }
}

struct FilterChip: View {
    let title: String
    let systemImage: String
    let onRemove: () -> Void

    var body: some View {
        Button(action: onRemove) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.caption2)
                Text(title)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                Image(systemName: "xmark.circle.fill")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(.secondarySystemGroupedBackground), in: Capsule())
        }
        .buttonStyle(.pressableCard)
        .accessibilityLabel("\(title), rimuovi filtro")
    }
}

struct RegistroRow: View {
    let entry: RegistroEntry
    @State private var isExpanded = false
    @State private var copyFeedback = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            headerRow
            activityText
            homeworkSection
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 2)
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(.snappy(duration: 0.25)) { isExpanded.toggle() }
        }
        .contextMenu {
            Button(action: copyToClipboard) {
                Label("Copia", systemImage: "doc.on.doc")
            }
        }
        .sensoryFeedback(.selection, trigger: isExpanded)
        .sensoryFeedback(.success, trigger: copyFeedback)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(isExpanded ? "Tocca per comprimere" : "Tocca per espandere")
    }

    private var headerRow: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(entry.materia)
                        .font(.subheadline.bold())
                    if !entry.isFirmato {
                        Image(systemName: "pencil.slash")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                            .accessibilityLabel("Non firmato")
                    }
                }
                Text(entry.docente)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            HStack(spacing: 6) {
                Text("Ora \(entry.ora)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.tertiary)
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
            }
        }
    }

    @ViewBuilder
    private var activityText: some View {
        if let attivita = entry.attivita, !attivita.isEmpty {
            Text(attivita)
                .font(.caption)
                .foregroundStyle(.primary)
                .lineLimit(isExpanded ? nil : 2)
        }
    }

    @ViewBuilder
    private var homeworkSection: some View {
        if !entry.compiti.isEmpty {
            let headerDate: String? = {
                let dates = Set(entry.compiti.map { AtlasDate.shortDate(from: $0.dataConsegna) })
                return dates.count == 1 ? dates.first : nil
            }()

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center, spacing: 6) {
                    Image(systemName: "pencil.and.list.clipboard")
                        .font(.caption)
                        .foregroundStyle(Color(.systemTeal))
                    Text("Compiti")
                        .font(.caption.bold())
                        .foregroundStyle(Color(.systemTeal))
                    Spacer()
                    if let headerDate = headerDate {
                        Text(headerDate)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                ForEach(Array(entry.compiti.enumerated()), id: \.offset) { _, compito in
                    HStack(alignment: .top, spacing: 6) {
                        Text(compito.compito)
                            .font(.caption)
                        Spacer()
                    }
                }
            }
            .padding(10)
            .background(Color(.systemTeal).opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
        }
    }

    private func copyToClipboard() {
        var lines = [
            "\(entry.materia) - \(entry.docente)",
            "\(AtlasDate.shortDate(from: entry.datGiorno)) · Ora \(entry.ora)"
        ]
        if let attivita = entry.attivita, !attivita.isEmpty {
            lines += ["", "Attività:", attivita]
        }
        if !entry.compiti.isEmpty {
            lines += ["", "Compiti:"]
            lines += entry.compiti.map { "- \($0.compito) (Consegna: \(AtlasDate.shortDate(from: $0.dataConsegna)))" }
        }
        UIPasteboard.general.string = lines.joined(separator: "\n")
        copyFeedback += 1
    }
}

struct FiltersView: View {
    @Binding var selectedSubject: String?
    @Binding var selectedTeacher: String?
    @Binding var selectedDate: Date?
    let subjects: [String]
    let teachers: [String]
    let onReset: () -> Void

    @Environment(\.dismiss) private var dismiss

    private var activeCount: Int {
        (selectedSubject.isNilOrEmpty ? 0 : 1)
            + (selectedTeacher.isNilOrEmpty ? 0 : 1)
            + (selectedDate == nil ? 0 : 1)
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Materia") {
                    Picker("Seleziona materia", selection: $selectedSubject) {
                        Text("Tutte").tag(nil as String?)
                        Divider()
                        ForEach(subjects, id: \.self) { Text($0).tag($0 as String?) }
                    }
                    .pickerStyle(.navigationLink)
                }

                Section("Docente") {
                    Picker("Seleziona docente", selection: $selectedTeacher) {
                        Text("Tutti").tag(nil as String?)
                        Divider()
                        ForEach(teachers, id: \.self) { Text($0).tag($0 as String?) }
                    }
                    .pickerStyle(.navigationLink)
                }

                Section("Data") {
                    DatePicker(
                        "Seleziona data",
                        selection: Binding(
                            get: { selectedDate ?? Date() },
                            set: { selectedDate = $0 }
                        ),
                        displayedComponents: .date
                    )
                    if selectedDate != nil {
                        Button(action: { selectedDate = nil }) {
                            Label("Cancella data", systemImage: "xmark.circle.fill")
                                .foregroundStyle(.red)
                        }
                    }
                }

                Section {
                    Button(action: { onReset(); dismiss() }) {
                        HStack {
                            Spacer()
                            Label("Ripristina filtri", systemImage: "arrow.counterclockwise")
                            Spacer()
                        }
                    }
                    .foregroundStyle(activeCount > 0 ? .red : .secondary)
                    .disabled(activeCount == 0)
                } footer: {
                    Text(activeCount == 0 ? "Nessun filtro attivo" : "\(activeCount) filtri attivi")
                }
            }
            .navigationTitle("Filtri")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fatto") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }
}

extension Optional where Wrapped == String {
    var isNilOrEmpty: Bool {
        self?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true
    }
}
