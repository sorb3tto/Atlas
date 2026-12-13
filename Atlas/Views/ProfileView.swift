//
//  ProfileView.swift
//  Atlas
//
//  Created by Francesco on 10/05/26.
//

import SwiftUI

struct ProfileView: View {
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
                        ProfileHeaderRow(profile: profile)
                    }

                    Section("Scuola") {
                        LabeledRow(label: "Istituto", value: profile.scheda.scuola.descrizione, icon: "building.columns.fill")
                        LabeledRow(label: "Classe", value: "\(profile.scheda.classe.desDenominazione)\(profile.scheda.classe.desSezione)", icon: "person.3.fill")
                        LabeledRow(label: "Corso", value: profile.scheda.corso.descrizione, icon: "book.fill")
                        LabeledRow(label: "Sede", value: profile.scheda.sede.descrizione, icon: "mappin.and.ellipse")
                        LabeledRow(label: "Anno", value: profile.anno.anno, icon: "calendar")
                    }
                }

                Section {
                    if let d = dettagli {
                        LabeledRow(label: "Email genitore", value: d.genitore?.desEMail ?? "—", icon: "envelope.fill")
                        LabeledRow(label: "Email alunno", value: d.alunno.desEmail ?? "—", icon: "envelope")
                        LabeledRow(label: "Telefono", value: d.alunno.desTelefono.isEmpty ? "—" : d.alunno.desTelefono, icon: "phone.fill")
                        LabeledRow(label: "Nascita", value: d.alunno.datNascita.prefix(10).description, icon: "birthday.cake.fill")
                        LabeledRow(label: "Codice fiscale", value: d.alunno.desCf, icon: "person.text.rectangle")
                        LabeledRow(label: "Residenza", value: residenceText(for: d.alunno), icon: "house.fill")
                        LabeledRow(label: "Cittadinanza", value: d.alunno.cittadinanza, icon: "globe.europe.africa.fill")
                    } else if isLoading {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("Caricamento dettagli…")
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        Button {
                            Task { await loadDetails() }
                        } label: {
                            Label("Carica dati dettagliati", systemImage: "arrow.down.circle")
                                .foregroundStyle(.teal)
                        }
                        .accessibilityHint("Scarica i dati personali dal profilo Argo")
                    }
                } header: {
                    Text("Dettagli")
                }

                Section {
                    Button(role: .destructive) {
                        logoutFeedback += 1
                        showLogoutAlert = true
                    } label: {
                        HStack {
                            Label("Esci dall'account", systemImage: "rectangle.portrait.and.arrow.right")
                            Spacer()
                        }
                    }
                } footer: {
                    Text("Atlas non è affiliato con Argo Software Srl.")
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 8)
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Color(.systemGroupedBackground))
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

struct ProfileHeaderRow: View {
    let profile: Profilo

    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [Color(.systemTeal), Color(.systemCyan)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 60, height: 60)
                Text(profile.alunno.nominativo.nameInitials)
                    .font(.title3.bold())
                    .foregroundStyle(.white)
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(profile.alunno.nominativo)
                    .font(.headline)
                Text(profile.genitore.nominativo)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(profile.genitore.desEMail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

struct LabeledRow: View {
    let label: String
    let value: String
    var icon: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            if let icon {
                Image(systemName: icon)
                    .font(.caption)
                    .foregroundStyle(.teal)
                    .frame(width: 20)
            }

            Text(label)
                .foregroundStyle(.secondary)
            Spacer(minLength: 16)
            Text(value)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.subheadline)
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}
