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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var webLogin: WebLoginRequest?
    @State private var isWebLoading = true
    @State private var isCompleting = false
    @State private var errorMsg: String?
    @State private var hasAppeared = false
    @State private var errorFeedback = 0
    
    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.07, green: 0.07, blue: 0.09)
                    .ignoresSafeArea()
                
                Circle()
                    .fill(Color.teal.opacity(0.18))
                    .frame(width: 320, height: 320)
                    .blur(radius: 80)
                    .offset(x: -80, y: -180)
                    .allowsHitTesting(false)
                
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Spacer().frame(height: 72)
                        
                        VStack(alignment: .leading, spacing: 6) {
                            Image(systemName: "graduationcap.fill")
                                .font(.system(size: 28, weight: .semibold))
                                .foregroundStyle(.teal)
                                .padding(.bottom, 20)
                            
                            Text("Benvenuto.")
                                .font(.system(size: 34, weight: .bold, design: .default))
                                .foregroundStyle(.white)
                            
                            Text("Accedi al tuo account Argo")
                                .font(.system(size: 15))
                                .foregroundStyle(Color.white.opacity(0.45))
                        }
                        .padding(.horizontal, 28)
                        .padding(.bottom, 40)
                        
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: "lock.shield.fill")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundStyle(.teal)
                                
                                Text("Ti apriremo la pagina di accesso ufficiale di Argo, dove potrai entrare con le tue credenziali o SPID.")
                                    .font(.system(size: 13))
                                    .foregroundStyle(Color.white.opacity(0.6))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: "checkmark.seal.fill")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundStyle(.teal)
                                
                                Text("Le credenziali vengono digitate solo su Argo e non sono mai visibili ad Atlas.")
                                    .font(.system(size: 13))
                                    .foregroundStyle(Color.white.opacity(0.6))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Color.white.opacity(0.05))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16)
                                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                                )
                        )
                        .padding(.horizontal, 28)
                        
                        if let err = errorMsg {
                            HStack(spacing: 6) {
                                Image(systemName: "exclamationmark.circle.fill")
                                    .font(.footnote)
                                Text(err)
                                    .font(.footnote)
                            }
                            .foregroundStyle(Color(red: 1, green: 0.4, blue: 0.4))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 28)
                            .padding(.top, 14)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                        
                        Button {
                            startWebLogin()
                        } label: {
                            ZStack {
                                HStack(spacing: 8) {
                                    Text("Accedi con Argo")
                                        .font(.system(size: 16, weight: .semibold))
                                    Image(systemName: "arrow.right")
                                        .font(.system(size: 13, weight: .bold))
                                }
                                .foregroundStyle(Color(red: 0.07, green: 0.07, blue: 0.09))
                                .opacity(isCompleting ? 0 : 1)
                                
                                if isCompleting {
                                    ProgressView()
                                        .tint(Color(red: 0.07, green: 0.07, blue: 0.09))
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .shadow(color: .black.opacity(0.18), radius: 16, y: 8)
                            .opacity(isCompleting ? 0.78 : 1)
                        }
                        .buttonStyle(.pressableCard)
                        .disabled(isCompleting)
                        .padding(.horizontal, 28)
                        .padding(.top, 24)
                        .animation(.snappy, value: isCompleting)
                        .accessibilityHint("Apre la pagina di accesso ufficiale di Argo")
                        
                        Spacer().frame(height: 48)
                    }
                    .opacity(hasAppeared ? 1 : 0)
                    .offset(y: hasAppeared ? 0 : 18)
                }
                .animation(.easeInOut(duration: 0.2), value: errorMsg)
            }
            .navigationBarHidden(true)
            .safeAreaInset(edge: .bottom) {
                Text("L'accesso avviene sulle pagine ufficiali di Argo.\nAtlas non è affiliato con Argo Software Srl.")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.white.opacity(0.25))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 12)
            }
            .sheet(item: $webLogin) { request in
                webLoginSheet(request)
            }
            .sensoryFeedback(.error, trigger: errorFeedback)
            .onAppear {
                guard !hasAppeared else { return }
                if reduceMotion {
                    hasAppeared = true
                } else {
                    withAnimation(.smooth(duration: 0.5)) {
                        hasAppeared = true
                    }
                }
            }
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
        isCompleting = true
        
        Task {
            defer { isCompleting = false }
            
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
