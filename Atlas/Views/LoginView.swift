//
//  LoginView.swift
//  Atlas
//
//  Created by Francesco on 10/05/26.
//

import SwiftUI
import UIKit

private struct WebLoginRequest: Identifiable {
    let id = UUID()
    let url: URL
}

struct LoginView: View {
    @EnvironmentObject var client: ArgoClient
    
    @State private var webLogin: WebLoginRequest?
    @State private var isWebLoading = true
    @State private var errorMsg: String?
    @State private var errorFeedback = 0
    
    var body: some View {
        NavigationStack {
            GeometryReader { bounds in
                ScrollView {
                    VStack(spacing: 18) {
                        Spacer()
                        
                        HStack {
                            Image(systemName: "graduationcap.fill")
                                .font(.system(size: 36))
                                .foregroundStyle(.tint)
                                .accessibilityHidden(true)
                            Text("Atlas")
                                .font(.largeTitle.bold())
                        }
                        Text("Accedi al registro elettronico con le tue credenziali Argo o con SPID.")
                            .foregroundStyle(.secondary)
                        
                        Button(action: startWebLogin) {
                            ZStack {
                                Text("Accedi con Argo")
                                    .font(.headline)
                                    .opacity(client.isLoading ? 0 : 1)
                                if client.isLoading { ProgressView().tint(.white) }
                            }
                            .padding(.horizontal, 22)
                        }
                        .atlasPrimaryAction()
                        .controlSize(.large)
                        .disabled(client.isLoading)
                        .accessibilityHint("Apre la pagina di accesso ufficiale di Argo")
                        
                        if let errorMsg {
                            Text(errorMsg)
                                .font(.footnote)
                                .foregroundStyle(.red)
                        }
                        
                        Spacer()
                        
                        Label("Le credenziali sono visibili solo ad Argo.", systemImage: "lock")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Text("Atlas non è affiliato con Argo Software Srl.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 400)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 48)
                    .frame(maxWidth: .infinity, minHeight: bounds.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .navigationBarHidden(true)
            .sheet(item: $webLogin) { request in
                webLoginSheet(request)
            }
            .sensoryFeedback(.error, trigger: errorFeedback)
        }
    }
    
    private func startWebLogin() {
        errorMsg = nil
        
        do {
            isWebLoading = true
            webLogin = WebLoginRequest(url: try client.beginWebLogin())
        } catch {
            errorMsg = error.localizedDescription
            errorFeedback += 1
        }
    }
    
    private func handleCallback(_ url: URL) {
        webLogin = nil
        
        Task {
            do {
                try await client.completeWebLogin(callbackURL: url)
            } catch {
                errorMsg = error.localizedDescription
                errorFeedback += 1
            }
        }
    }
    
    private func webLoginSheet(_ request: WebLoginRequest) -> some View {
        NavigationStack {
            ArgoWebAuthView(
                url: request.url,
                redirectURI: argoRedirectURI,
                isLoading: $isWebLoading,
                onCallback: handleCallback
            )
            .ignoresSafeArea(edges: .bottom)
            .navigationTitle("Accedi con Argo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") {
                        webLogin = nil
                    }
                }
            }
            .overlay {
                if isWebLoading {
                    ProgressView()
                        .tint(.secondary)
                        .allowsHitTesting(false)
                }
            }
            .onDisappear {
                isWebLoading = false
            }
        }
    }
}
