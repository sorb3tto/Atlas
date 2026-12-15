//
//  ProfileView.swift
//  Atlas
//
//  Created by Francesco on 10/05/26.
//

import SwiftUI

struct ProfileView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @EnvironmentObject var client: ArgoClient
    @State private var dettagli: DettagliProfilo?
    @State private var isLoading = false
    @State private var showLogoutAlert = false
    @State private var errorMessage: String?
    @State private var logoutFeedback = 0

    var body: some View {
        NavigationStack {
            List {
                if let profile = client.profile {
                    Section {
                        let layout = typeSize.isAccessibilitySize
                            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                            : AnyLayout(HStackLayout(spacing: 14))
                        layout {
                            StudentMonogram(name: profile.alunno.nominativo)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(profile.alunno.nominativo)
                                    .font(.headline)
                                Text(profile.genitore.nominativo)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                if !profile.genitore.desEMail.isEmpty {
                                    Text(profile.genitore.desEMail)
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .padding(.vertical, 6)
                    }
                    schoolSection(profile)
                }
                if let data = client.dashboard {
                    Section {
                        NavigationLink {
                            ClassDirectory(data: data)
                        } label: {
                            Label("La mia classe", systemImage: "person.3.fill")
                        }
                    }
                }
                detailsSection
                Section {
                    Button("Esci dall'account", role: .destructive) {
                        logoutFeedback += 1
                        showLogoutAlert = true
                    }
                } footer: {
                    Text("Atlas non è affiliato con Argo Software S.r.l.")
                }
            }
            .listStyle(.insetGrouped)
            .refreshable { await reload() }
            .navigationTitle("Profilo")
            .task {
                if dettagli == nil {
                    await loadDetails(reportErrors: false)
                }
            }
            .sensoryFeedback(.warning, trigger: logoutFeedback)
            .alert("Esci dall'account?", isPresented: $showLogoutAlert) {
                Button("Esci", role: .destructive) {
                    Task {
                        do {
                            try await client.logOut()
                        } catch {
                            errorMessage = error.localizedDescription
                        }
                    }
                }
                Button("Annulla", role: .cancel) {}
            } message: {
                Text("Dovrai effettuare di nuovo il login.")
            }
            .errorAlert($errorMessage)
        }
    }

    private func schoolSection(_ profile: Profilo) -> some View {
        Section("Scuola") {
            LabeledContent("Istituto", value: profile.scheda.scuola.descrizione)
            LabeledContent("Classe", value: "\(profile.scheda.classe.desDenominazione)\(profile.scheda.classe.desSezione)")
            LabeledContent("Corso", value: profile.scheda.corso.descrizione)
            LabeledContent("Sede", value: profile.scheda.sede.descrizione)
            LabeledContent("Anno", value: profile.anno.anno)
        }
    }

    private var detailsSection: some View {
        Section("Dettagli") {
            if let d = dettagli {
                LabeledContent("Email genitore", value: d.genitore?.desEMail ?? "—")
                LabeledContent("Email alunno", value: d.alunno.desEmail ?? "—")
                LabeledContent("Telefono", value: d.alunno.desTelefono.isEmpty ? "—" : d.alunno.desTelefono)
                LabeledContent("Nascita", value: d.alunno.datNascita.isEmpty ? "—" : String(d.alunno.datNascita.prefix(10)))
                LabeledContent("Codice fiscale", value: d.alunno.desCf.isEmpty ? "—" : d.alunno.desCf)
                LabeledContent("Residenza", value: residenceText(for: d.alunno))
                LabeledContent("Cittadinanza", value: d.alunno.cittadinanza.isEmpty ? "—" : d.alunno.cittadinanza)
            } else if isLoading {
                ProgressView("Caricamento dettagli…")
            } else {
                Button("Carica dati dettagliati") {
                    Task { await loadDetails() }
                }
            }
        }
    }

    private func residenceText(for alunno: DettagliAlunno) -> String {
        let address = alunno.desVia.isEmpty ? alunno.desComuneResidenza : "\(alunno.desVia), \(alunno.desComuneResidenza)"
        return address.isEmpty ? "—" : address
    }

    private func reload() async {
        do {
            try await client.refreshDashboard()
            if dettagli != nil {
                dettagli = try await client.getDettagliProfilo()
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func loadDetails(reportErrors: Bool = true) async {
        guard !isLoading else { return }

        isLoading = true
        defer { isLoading = false }

        do {
            dettagli = try await client.getDettagliProfilo()
        } catch {
            if reportErrors {
                errorMessage = error.localizedDescription
            }
        }
    }
}
