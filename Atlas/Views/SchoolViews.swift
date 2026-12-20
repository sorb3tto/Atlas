import SwiftUI

struct AgendaRow: View {
    let item: SchoolAgenda.Item
    var preview = false
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: item.isReminder ? "bell.fill" : "backpack.fill")
                .foregroundStyle(item.isReminder ? Color.purple : Color.orange)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(item.title).font(.headline)
                if let time = item.time, !time.isEmpty {
                    Text(time).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                }
                Text(item.text).font(.subheadline).lineLimit(preview ? 3 : nil)
                if !preview && !item.teacher.isEmpty {
                    Text(item.teacher).font(.footnote).foregroundStyle(.secondary)
                }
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
                    ContentUnavailableView("Nessun impegno", systemImage: "calendar.badge.checkmark")
                        .listRowBackground(Color.clear)
                }
                ForEach(groups, id: \.0) { day, rows in
                    Section(AtlasDate.italianLongDay(from: AtlasDate.dayKey(from: day))) {
                        ForEach(rows) { item in
                            AgendaRow(item: item).textSelection(.enabled)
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
        List {
            Section("Appello · \(data.appello.count)") {
                ForEach(data.appello.sorted { $0.data > $1.data }) { event in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(title(event)).font(.headline)
                        Text(AtlasDate.italianLongDay(from: event.data))
                        if event.giustificata == "S" {
                            Label("Giustificata", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                            if !event.dataGiustificazione.isEmpty {
                                Text(AtlasDate.shortDate(from: event.dataGiustificazione))
                            }
                        } else if event.daGiustificare {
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
            if !data.fuoriClasse.isEmpty {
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
    @State private var offset = 0
    @Namespace private var daySelection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    
    private func day(_ index: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: index, to: today) ?? today
    }
    
    var body: some View {
        let items = agenda.days[day(offset)] ?? []
        VStack(alignment: .leading, spacing: 6) {
            Button(action: { openAgenda(day(offset)) }) {
                HStack(spacing: 6) {
                    Text("Agenda").font(.title2.bold())
                    Image(systemName: "chevron.right").font(.headline).foregroundStyle(.tertiary)
                }
                .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isHeader)
            .accessibilityHint("Mostra tutti gli impegni e l’archivio")
            
            VStack(spacing: 10) {
                ViewThatFits(in: .horizontal) {
                    days
                    ScrollView(.horizontal, showsIndicators: false) { days }
                }
                Divider()
                if items.isEmpty {
                    Label("Nessun impegno per questo giorno", systemImage: "calendar.badge.checkmark")
                        .foregroundStyle(.secondary)
                        .font(.subheadline)
                        .padding(.vertical, 12)
                } else {
                    ForEach(items.prefix(3)) { item in
                        Button(action: { openAgenda(day(offset)) }) {
                            AgendaRow(item: item, preview: true)
                        }
                        .buttonStyle(.pressableCard)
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
        .onChange(of: today) { _, _ in offset = 0 }
    }
    
    private var days: some View {
        HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { index in
                let date = day(index)
                let events = agenda.days[date] ?? []
                let active = index == offset
                Button { offset = index } label: {
                    VStack(spacing: 5) {
                        Text(date.formatted(.dateTime.locale(Locale(identifier: "it_IT")).weekday(.abbreviated)))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(active ? Color.accentColor : .secondary)
                        Text(date, format: .dateTime.day())
                            .font(.headline.monospacedDigit())
                            .padding(7)
                            .frame(minWidth: 36, minHeight: 36)
                            .foregroundStyle(active ? Color.white : .primary)
                            .background {
                                if active {
                                    Color.clear
                                        .aspectRatio(1, contentMode: .fit)
                                        .atlasGlass(in: Circle(), tint: AtlasTheme.accent,
                                                    interactive: true, fallback: AtlasTheme.accent)
                                        .matchedGeometryEffect(id: "selectedDay", in: daySelection)
                                }
                            }
                        HStack(spacing: 3) {
                            if events.contains(where: { !$0.isReminder }) {
                                Circle().fill(.orange).frame(width: 5, height: 5)
                            }
                            if events.contains(where: { $0.isReminder }) {
                                Circle().fill(.purple).frame(width: 5, height: 5)
                            }
                        }
                        .frame(height: 5)
                    }
                    .fixedSize()
                    .frame(minWidth: typeSize.isAccessibilitySize ? 80 : 44, maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(AtlasDate.italianLongDay(from: AtlasDate.dayKey(from: date)))
                .accessibilityValue("\(events.count) impegni")
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
    }
}
