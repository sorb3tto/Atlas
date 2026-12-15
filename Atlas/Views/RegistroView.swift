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
    @State private var cachedEntries: [RegistroEntry]?

    private func sortedEntries() -> [RegistroEntry] {
        (client.dashboard?.registro ?? [])
            .map { ($0, AtlasDate.parseSchoolDate($0.datGiorno) ?? .distantPast) }
            .sorted { lhs, rhs in
                if lhs.1 == rhs.1 { return lhs.0.pk > rhs.0.pk }
                return lhs.1 > rhs.1
            }
            .map { $0.0 }
    }

    private func filterEntries(_ entries: [RegistroEntry]) -> [RegistroEntry] {
        entries.filter { entry in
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

    private func groupedEntries(byDay entries: [RegistroEntry]) -> [(day: String, entries: [RegistroEntry])] {
        Dictionary(grouping: entries) { AtlasDate.dayKey(from: $0.datGiorno) }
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

    private func uniqueSubjects(in entries: [RegistroEntry]) -> [String] {
        Array(Set(entries.map(\.materia))).sorted()
    }

    private func uniqueTeachers(in entries: [RegistroEntry]) -> [String] {
        Array(Set(entries.map(\.docente))).sorted()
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
        let allEntries = cachedEntries ?? sortedEntries()
        let filteredEntries = filterEntries(allEntries)
        let groupedByDay = groupedEntries(byDay: filteredEntries)
        let subjects = uniqueSubjects(in: allEntries)
        let teachers = uniqueTeachers(in: allEntries)

        NavigationStack {
            ZStack {
                AtlasBackground()

                Group {
                    if allEntries.isEmpty {
                        emptyState
                    } else {
                        VStack(spacing: 0) {
                            filterChips

                            if filteredEntries.isEmpty {
                                filteredEmptyState
                            } else {
                                entriesList(entries: filteredEntries, groups: groupedByDay)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Registro")
            .onAppear {
                cachedEntries = allEntries
            }
            .onChange(of: client.dashboard?.dataAggiornamento) { _, _ in
                cachedEntries = sortedEntries()
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if let data = client.dashboard {
                        NavigationLink {
                            AttendanceView(data: data)
                        } label: {
                            Label("Presenze", systemImage: "person.badge.clock")
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: { showFilters = true }) {
                        Image(systemName: hasActiveFilters ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease")
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(hasActiveFilters ? AtlasTheme.accent : Color.primary)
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
                    subjects: subjects,
                    teachers: teachers,
                    onReset: resetFilters
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
        }
    }

    private var emptyState: some View {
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
                .tint(AtlasTheme.accent)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 80)
        }
        .refreshable { await reload() }
    }

    private var filteredEmptyState: some View {
        ContentUnavailableView {
            Label("Nessun risultato", systemImage: "line.3.horizontal.decrease.circle")
        } description: {
            Text("Nessuna voce corrisponde ai filtri selezionati.")
        } actions: {
            Button("Rimuovi filtri") {
                withAnimation(.snappy) { resetFilters() }
            }
            .buttonStyle(.borderedProminent)
            .tint(AtlasTheme.accent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func entriesList(
        entries: [RegistroEntry],
        groups: [(day: String, entries: [RegistroEntry])]
    ) -> some View {
        let homeworkCount = entries.reduce(0) { $0 + $1.compiti.count }
        let lessons = entries.count == 1 ? "1 lezione" : "\(entries.count) lezioni"
        let homework = homeworkCount == 1 ? "1 compito" : "\(homeworkCount) compiti"

        return List {
            HStack(spacing: 20) {
                Label(lessons, systemImage: "book.closed.fill")
                Label(homework, systemImage: "backpack.fill")
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.secondary)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())

            ForEach(groups, id: \.day) { group in
                Section {
                    ForEach(group.entries) { entry in
                        RegistroRow(entry: entry)
                    }
                } header: {
                    HStack {
                        Text(formatDate(group.day))
                        Spacer()
                        Text(group.entries.count == 1 ? "1 lezione" : "\(group.entries.count) lezioni")
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .refreshable { await reload() }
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
                    .foregroundStyle(AtlasTheme.accent)
                    .padding(.horizontal, 6)
                    .accessibilityHint("Rimuove tutti i filtri")
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
            }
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
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AtlasTheme.accent)
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Image(systemName: "xmark.circle.fill")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .background(AtlasTheme.cardFill, in: Capsule())
            .frame(minHeight: 44)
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
        VStack(alignment: .leading, spacing: 10) {
            headerRow
            activityText
            homeworkSection
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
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
        .accessibilityAction { isExpanded.toggle() }
        .accessibilityAction(named: "Copia", copyToClipboard)
        .accessibilityHint(isExpanded ? "Tocca per comprimere" : "Tocca per espandere")
    }

    private var headerRow: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(entry.materia)
                    .font(.headline)
                Spacer(minLength: 4)
                Text("Ora \(entry.ora)")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                Image(systemName: "chevron.down")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    .accessibilityHidden(true)
            }
            Text(entry.docente)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if !entry.isFirmato {
                Label("Non firmato", systemImage: "pencil.slash")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.orange)
            }
        }
    }

    @ViewBuilder
    private var activityText: some View {
        if let attivita = entry.attivita, !attivita.isEmpty {
            Text(attivita)
                .font(.subheadline)
                .foregroundStyle(.primary.opacity(0.88))
                .lineSpacing(3)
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

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 6) {
                    Image(systemName: "pencil.and.list.clipboard")
                        .font(.caption)
                        .foregroundStyle(.orange)
                    Text("Compiti")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.orange)
                    Spacer()
                    if let headerDate = headerDate {
                        MetadataLabel(text: headerDate, systemImage: "calendar", color: .orange)
                    }
                }

                ForEach(Array(entry.compiti.enumerated()), id: \.offset) { _, compito in
                    HStack(alignment: .top, spacing: 8) {
                        Circle()
                            .fill(Color.orange.opacity(0.55))
                            .frame(width: 5, height: 5)
                            .padding(.top, 5)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(compito.compito)
                                .font(.subheadline)
                                .foregroundStyle(.primary)
                                .fixedSize(horizontal: false, vertical: true)
                            if headerDate == nil {
                                Text("Consegna \(AtlasDate.shortDate(from: compito.dataConsegna))")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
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
                Section {
                    Picker("Seleziona materia", selection: $selectedSubject) {
                        Text("Tutte").tag(nil as String?)
                        Divider()
                        ForEach(subjects, id: \.self) { Text($0).tag($0 as String?) }
                    }
                    .pickerStyle(.navigationLink)
                } header: {
                    Label("Materia", systemImage: "book.closed.fill")
                }

                Section {
                    Picker("Seleziona docente", selection: $selectedTeacher) {
                        Text("Tutti").tag(nil as String?)
                        Divider()
                        ForEach(teachers, id: \.self) { Text($0).tag($0 as String?) }
                    }
                    .pickerStyle(.navigationLink)
                } header: {
                    Label("Docente", systemImage: "person.fill")
                }

                Section {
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
                } header: {
                    Label("Data", systemImage: "calendar")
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
            .tint(AtlasTheme.accent)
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
