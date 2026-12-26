import SwiftUI

struct AgendaRow: View {
    let item: SchoolAgenda.Item
    var openAgenda: (() -> Void)? = nil
    @EnvironmentObject private var client: ArgoClient

    private var done: Bool { client.completedHomework.contains(item.id) }

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            if item.isReminder {
                Image(systemName: "bell.fill")
                    .foregroundStyle(.purple)
                    .frame(width: 44, height: 44)
                    .accessibilityHidden(true)
            } else {
                Button {
                    if done {
                        client.completedHomework.remove(item.id)
                    } else {
                        client.completedHomework.insert(item.id)
                    }
                } label: {
                    Image(systemName: done ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(done ? Color.green : Color.orange)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(item.title), \(item.text)")
                .accessibilityValue(done ? "Completato" : "Da fare")
                .accessibilityHint(done ? "Segna come da fare" : "Segna come completato")
                .sensoryFeedback(.selection, trigger: done)
            }
            if let openAgenda {
                Button(action: openAgenda) { details }
                    .buttonStyle(.pressableCard)
                    .copyMenu(item.text)
            } else {
                details.textSelection(.enabled)
            }
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(item.title).font(.headline)
            if let time = item.time, !time.isEmpty {
                Text(time).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
            }
            Text(item.text).font(.subheadline).strikethrough(done).lineLimit(openAgenda == nil ? nil : 3)
            if openAgenda == nil && !item.teacher.isEmpty {
                Text(item.teacher).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct AgendaView: View {
    let agenda: SchoolAgenda
    let start: Date?
    @State private var past = false
    @State private var query = ""
    @State private var remindersOnly = false
    
    var body: some View {
        let today = Calendar.current.startOfDay(for: Date())
        let days = agenda.dates.filter { ($0 < today) == past }
        let groups = (past ? Array(days.reversed()) : days).compactMap { day -> (Date, [SchoolAgenda.Item])? in
            let rows = (agenda.days[day] ?? []).filter {
                (!remindersOnly || $0.isReminder) &&
                (query.isEmpty || [$0.title, $0.teacher, $0.text].joined(separator: " ").localizedCaseInsensitiveContains(query))
            }
            return rows.isEmpty ? nil : (day, rows)
        }
        ScrollViewReader { reader in
            List {
                Picker("Scadenze", selection: $past) {
                    Text("Da oggi").tag(false)
                    Text("Archivio").tag(true)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                
                if groups.isEmpty {
                    Group {
                        if !query.isEmpty {
                            ContentUnavailableView.search(text: query)
                        } else if remindersOnly {
                            ContentUnavailableView("Nessun promemoria", systemImage: "bell.slash",
                                                   description: Text("Tocca la campanella per vedere anche i compiti."))
                        } else {
                            ContentUnavailableView("Nessun impegno", systemImage: "calendar.badge.checkmark")
                        }
                    }
                    .listRowBackground(Color.clear)
                }
                ForEach(groups, id: \.0) { day, rows in
                    Section(AtlasDate.italianLongDay(from: AtlasDate.dayKey(from: day))) {
                        ForEach(rows) { item in
                            AgendaRow(item: item)
                        }
                    }
                    .id(day)
                }
            }
            .onAppear {
                if let start, start > today, agenda.days[start] != nil {
                    reader.scrollTo(start, anchor: .top)
                }
            }
        }
        .navigationTitle(remindersOnly ? "Promemoria" : "Agenda")
        .searchable(text: $query, prompt: "Materia, docente o testo")
        .toolbar {
            Button { remindersOnly.toggle() } label: {
                Image(systemName: remindersOnly ? "bell.fill" : "bell")
            }
            .accessibilityLabel(remindersOnly ? "Mostra tutto" : "Solo promemoria")
        }
        .sensoryFeedback(.selection, trigger: past)
        .sensoryFeedback(.selection, trigger: remindersOnly)
    }
}

struct AttendanceView: View {
    @State private var showAll = false
    let data: DashboardDati
    
    private func title(_ event: AppelloEntry) -> String {
        if let text = event.descrizione, !text.isEmpty { return text }
        switch event.codEvento {
        case "A": return "Assenza"
        case "R": return "Ritardo"
        case "U": return "Uscita anticipata"
        default: return "Evento \(event.codEvento)"
        }
    }
    
    var body: some View {
        let pending = data.appello.filter(\.needsJustification)
        let filtered = !pending.isEmpty && !showAll
        let entries = filtered ? pending : data.appello
        List {
            if !pending.isEmpty {
                Picker("Presenze", selection: $showAll) {
                    Text("Da giustificare").tag(false)
                    Text("Tutte").tag(true)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            Section("Appello · \(entries.count)") {
                ForEach(entries.sorted { $0.data > $1.data }) { event in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(title(event)).font(.headline)
                        Text(AtlasDate.italianLongDay(from: event.data))
                        if event.giustificata == "S" {
                            Label("Giustificata", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                            if !event.dataGiustificazione.isEmpty {
                                Text(AtlasDate.shortDate(from: event.dataGiustificazione))
                            }
                        } else if event.needsJustification {
                            Label("Da giustificare", systemImage: "clock.fill").foregroundStyle(.orange)
                        }
                        if !event.nota.isEmpty { Text(event.nota) }
                        if !event.commentoGiustificazione.isEmpty { Text(event.commentoGiustificazione) }
                        Text(event.docente).foregroundStyle(.secondary)
                    }
                    .font(.subheadline)
                    .padding(.vertical, 6)
                }
            }
            if !filtered && !data.fuoriClasse.isEmpty {
                Section("Fuori classe · \(data.fuoriClasse.count)") {
                    ForEach(data.fuoriClasse.sorted { $0.data > $1.data }, id: \.pk) { event in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(AtlasDate.italianLongDay(from: event.data)).font(.headline)
                            if !event.descrizione.isEmpty { Text(event.descrizione) }
                            if event.frequenzaOnLine { Label("Online", systemImage: "video") }
                            if !event.nota.isEmpty { Text(event.nota) }
                            Text(event.docente).foregroundStyle(.secondary)
                        }
                        .font(.subheadline)
                        .padding(.vertical, 6)
                    }
                }
            }
        }
        .overlay {
            if data.appello.isEmpty && data.fuoriClasse.isEmpty {
                ContentUnavailableView("Nessun evento", systemImage: "calendar")
            }
        }
        .navigationTitle("Presenze")
    }
}

struct ClassDirectory: View {
    let data: DashboardDati
    @State private var query = ""
    
    var body: some View {
        let teachers = data.listaDocentiClasse.filter {
            query.isEmpty || ([$0.desCognome, $0.desNome] + $0.materie).joined(separator: " ").localizedCaseInsensitiveContains(query)
        }.sorted { $0.desCognome.localizedStandardCompare($1.desCognome) == .orderedAscending }
        List {
            Section("Docenti · \(teachers.count)") {
                ForEach(teachers, id: \.pk) { teacher in
                    VStack(alignment: .leading, spacing: 5) {
                        Text("\(teacher.desNome) \(teacher.desCognome)").font(.headline)
                        Text(teacher.materie.joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary)
                        if !teacher.desEmail.isEmpty {
                            Text(teacher.desEmail).font(.footnote).textSelection(.enabled)
                        }
                    }
                    .padding(.vertical, 5)
                }
            }
            if query.isEmpty {
                Section("Materie · \(data.listaMaterie.count)") {
                    ForEach(data.listaMaterie.sorted { $0.materia < $1.materia }, id: \.pk) { subject in
                        Text(subject.materia)
                    }
                }
                if !data.prenotazioniAlunni.isEmpty {
                    Section("Colloqui") {
                        ForEach(data.prenotazioniAlunni, id: \.prenotazione.pk) { meeting in
                            VStack(alignment: .leading) {
                                Text("\(meeting.docente.desNome) \(meeting.docente.desCognome)").font(.headline)
                                Text("\(AtlasDate.shortDate(from: meeting.disponibilita.datDisponibilita)) · \(meeting.prenotazione.orarioPrenotazione)")
                                Text(meeting.disponibilita.desLuogoRicevimento)
                                if meeting.prenotazione.flgAnnullato == "S" { Text("Annullato").foregroundStyle(.secondary) }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("La mia classe")
        .searchable(text: $query, prompt: "Docente o materia")
    }
}

struct SharedFilesView: View {
    let documents: [SharedDocument]
    @State private var query = ""
    
    var body: some View {
        let results = documents.filter {
            query.isEmpty || [$0.file, $0.cartella, $0.messaggio, $0.docente?.desCognome, $0.docente?.desNome]
                .compactMap { $0 }.joined(separator: " ").localizedCaseInsensitiveContains(query)
        }.sorted { $0.data > $1.data }
        List(results, id: \.pk) { file in
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "doc.richtext.fill").font(.title2).foregroundStyle(.blue)
                VStack(alignment: .leading, spacing: 6) {
                    Text(file.file).font(.headline)
                    if let teacher = file.docente {
                        Text("\(teacher.desNome) \(teacher.desCognome)").font(.subheadline)
                    }
                    Text([AtlasDate.shortDate(from: file.data), file.cartella ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.footnote).foregroundStyle(.secondary)
                    if let message = file.messaggio, !message.isEmpty { Text(message).font(.subheadline) }
                    ForEach(file.listaAllegati ?? [], id: \.pk) { attachment in
                        Label(attachment.desNomeLogico, systemImage: "paperclip").font(.footnote)
                    }
                }
                .textSelection(.enabled)
            }
            .padding(.vertical, 8)
        }
        .overlay { if results.isEmpty { ContentUnavailableView.search(text: query) } }
        .navigationTitle("File condivisi")
        .searchable(text: $query, prompt: "File, docente o cartella")
    }
}

struct AgendaWeek: View {
    let agenda: SchoolAgenda
    let today: Date
    let openAgenda: (Date) -> Void
    @EnvironmentObject private var client: ArgoClient
    @State private var selectedOffset: Int?

    private var offset: Int {
        selectedOffset ?? (0..<7).first { agenda.days[day($0)] != nil } ?? 0
    }
    @Namespace private var daySelection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    
    private func day(_ index: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: index, to: today) ?? today
    }
    
    var body: some View {
        let date = day(offset)
        let items = agenda.days[date] ?? []
        let total = items.filter { !$0.isReminder }.count
        let remaining = agenda.remainingHomework(on: date, completed: client.completedHomework)
        let heading = offset == 0 ? "Oggi" : offset == 1 ? "Domani" :
            date.formatted(.dateTime.locale(Locale(identifier: "it_IT")).weekday(.wide).day().month(.abbreviated)).capitalized
        VStack(alignment: .leading, spacing: 6) {
            SectionLink(title: "La tua settimana") { openAgenda(day(offset)) }

            VStack(spacing: 10) {
                ViewThatFits(in: .horizontal) {
                    days
                    ScrollViewReader { reader in
                        ScrollView(.horizontal, showsIndicators: false) { days }
                            .onChange(of: offset, initial: true) { _, selected in
                                reader.scrollTo(selected, anchor: .center)
                            }
                    }
                }
                Divider()
                if items.isEmpty {
                    Label("Nessun impegno per questo giorno", systemImage: "calendar.badge.checkmark")
                        .foregroundStyle(.secondary)
                        .font(.subheadline)
                        .padding(.vertical, 12)
                } else {
                    let layout = typeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                        : AnyLayout(HStackLayout())
                    layout {
                        Text(heading).font(.headline)
                        if !typeSize.isAccessibilitySize { Spacer() }
                        if total > 0 {
                            Label("\(total - remaining) di \(total)", systemImage: remaining == 0 ? "checkmark.circle.fill" : "checklist")
                                .font(.subheadline.weight(.medium).monospacedDigit())
                                .foregroundStyle(remaining == 0 ? Color.green : .secondary)
                                .accessibilityLabel("\(total - remaining) compiti completati su \(total)")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 6)
                    if total > 0 {
                        ProgressView(value: Double(total - remaining), total: Double(total))
                            .tint(remaining == 0 ? Color.green : AtlasTheme.accent)
                            .padding(.horizontal, 6)
                            .accessibilityHidden(true)
                            .animation(reduceMotion ? nil : .snappy, value: remaining)
                    }
                    ForEach(items.prefix(3)) { item in
                        AgendaRow(item: item) { openAgenda(day(offset)) }
                        if item.id != items.prefix(3).last?.id { Divider().padding(.leading, 36) }
                    }
                    if items.count > 3 {
                        Button("Mostra tutti (\(items.count))", action: { openAgenda(day(offset)) })
                            .font(.subheadline)
                            .frame(minHeight: 44)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 14)
            .atlasCard()
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.26), value: offset)
        .sensoryFeedback(.selection, trigger: offset)
        .onChange(of: today) { _, _ in selectedOffset = nil }
    }
    
    private var days: some View {
        HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { index in
                let date = day(index)
                let events = agenda.days[date] ?? []
                let active = index == offset
                Button { selectedOffset = index } label: {
                    VStack(spacing: 6) {
                        Text(date.formatted(.dateTime.locale(Locale(identifier: "it_IT")).weekday(.abbreviated)))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(active ? Color.white : .secondary)
                        Text(date, format: .dateTime.day())
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(active ? Color.white : .primary)
                        HStack(spacing: 3) {
                            if events.contains(where: { !$0.isReminder }) {
                                let complete = agenda.remainingHomework(on: date, completed: client.completedHomework) == 0
                                Circle().fill(active ? Color.white : (complete ? .green : .orange)).frame(width: 5, height: 5)
                            }
                            if events.contains(where: { $0.isReminder }) {
                                Circle().fill(active ? Color.white : .purple).frame(width: 5, height: 5)
                            }
                        }
                        .frame(height: 5)
                    }
                    .fixedSize()
                    .frame(minWidth: typeSize.isAccessibilitySize ? 80 : 44, maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background {
                        if active {
                            Capsule().fill(AtlasTheme.accent.gradient)
                                .matchedGeometryEffect(id: "selectedDay", in: daySelection)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(AtlasDate.italianLongDay(from: AtlasDate.dayKey(from: date)))
                .accessibilityValue("\(events.count) impegni")
                .accessibilityAddTraits(active ? .isSelected : [])
                .id(index)
            }
        }
    }
}
