//
//  ArgoClient.swift
//  Atlas
//
//  Created by Francesco on 11/05/26.
//

import Combine
import Foundation

@MainActor
public final class ArgoClient: ObservableObject {
    @Published public var token: Token? { didSet { persistState() } }
    @Published public var loginData: LoginData? { didSet { persistState() } }
    @Published public var profile: Profilo? { didSet { persistState() } }
    @Published public var dashboard: DashboardDati? { didSet { persistState() } }
    @Published var openedNotices: Set<String> = [] { didSet { persistState() } }
    @Published var completedHomework: Set<String> = [] { didSet { persistState() } }
    @Published public var isReady = false
    @Published public var isLoading = false
    
    @Published private(set) var showingSavedData = false
    @Published var sessionError: String?

    public let version: String
    public private(set) var cookieStorage: HTTPCookieStorage
    public var manualCookieJar: [String: [String: String]] = [:]
    public private(set) var session: URLSession
    public let stateFileURL: URL
    public var isRestoringState = false
    var pendingWebLogin: ArgoPendingLogin?
    var persistTask: Task<Void, Never>?
    var refreshTask: Task<Void, Error>?
    
    public init(
        version: String = argoDefaultVersion
    ) {
        self.version = version
        self.stateFileURL = ArgoClient.makeStateFileURL()
        
        (session, cookieStorage) = Self.makeSession()
        restorePersistedState()

        if token != nil {
            isLoading = true
            Task { [weak self, session] in
                guard let self, self.session === session else { return }
                do {
                    try await self.login()
                } catch {
                    if self.session === session {
                        self.sessionError = error.localizedDescription
                    }
                }
            }
        }
    }

    private static func makeSession() -> (URLSession, HTTPCookieStorage) {
        let configuration = URLSessionConfiguration.ephemeral
        let cookieStorage = HTTPCookieStorage()
        configuration.httpCookieStorage = cookieStorage
        configuration.httpShouldSetCookies = true
        configuration.httpCookieAcceptPolicy = .always
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 60
        configuration.waitsForConnectivity = false

        let session = URLSession(
            configuration: configuration,
            delegate: NoRedirectDelegate(),
            delegateQueue: nil
        )
        return (session, cookieStorage)
    }

    func checkSession(_ expected: URLSession) throws {
        guard session === expected else { throw CancellationError() }
    }

    private func requireReady() throws {
        guard isReady else { throw ArgoError.notLoggedIn }
    }
    
    public func login() async throws {
        let current = session
        isLoading = true
        defer { if session === current { isLoading = false } }
        
        do {
            try await refreshToken()
            try checkSession(current)
            try await loadSession(hadToken: true)
            showingSavedData = false
        } catch {
            if session === current, dashboard != nil, !(error is CancellationError) { showingSavedData = true }
            if session === current, let argoError = error as? ArgoError, argoError.isAuthenticationFailure {
                resetSession()
            }
            throw error
        }
    }
    
    private static func needsLaunchRefresh(lastUpdate: Date?, now: Date = Date()) -> Bool {
        guard let lastUpdate else { return true }
        let age = now.timeIntervalSince(lastUpdate)
        return age < 0 || age >= 3600
    }

    func loadSession(hadToken: Bool) async throws {
        let current = session
        if loginData == nil {
            try await fetchLoginData()
            try checkSession(current)
        }
        
        if hadToken, let profile {
            let lastUpdate = dashboard.map { argoFormatDate($0.dataAggiornamento) } ?? profile.anno.dataInizio
            let whatData = try await fetchWhat(lastUpdate: lastUpdate)
            try checkSession(current)
            if whatData.forceLogin {
                throw ArgoError.sessionExpired
            }
            if whatData.isModificato || whatData.differenzaSchede {
                try await fetchProfilo()
                try checkSession(current)
            }
            isReady = true
            guard dashboard?.sharedDocuments == nil ||
                    Self.needsLaunchRefresh(lastUpdate: dashboard?.dataAggiornamento) else { return }
            try await fetchDashboard()
            Task {
                guard session === current else { return }
                try? await aggiornaData()
            }
            return
        }

        try await fetchProfilo()
        try checkSession(current)
        isReady = true
        try await fetchDashboard()
    }

    public func refreshDashboard() async throws {
        let current = session
        do {
            try requireReady()
            try await refreshToken()
            try checkSession(current)
            if loginData == nil {
                try await fetchLoginData()
                try checkSession(current)
            }
            try await fetchDashboard()
            showingSavedData = false
        } catch {
            if session === current, dashboard != nil, !(error is CancellationError) { showingSavedData = true }
            if session === current, let argoError = error as? ArgoError, argoError.isAuthenticationFailure {
                resetSession()
            }
            throw error
        }
    }
    
    public func logOut() async throws {
        guard token != nil || loginData != nil else {
            throw ArgoError.notLoggedIn
        }
        
        let current = session
        var remoteError: Error?
        do {
            try await rimuoviProfilo()
        } catch {
            remoteError = error
        }
        
        if session === current { resetSession() }

        if let remoteError {
            throw remoteError
        }
    }
    
    func resetSession() {
        refreshTask?.cancel()
        session.invalidateAndCancel()
        (session, cookieStorage) = Self.makeSession()
        isLoading = false
        sessionError = nil
        showingSavedData = false
        clearPersistedState()
        token = nil
        loginData = nil
        profile = nil
        dashboard = nil
        openedNotices.removeAll()
        completedHomework.removeAll()
        isReady = false
        pendingWebLogin = nil
        manualCookieJar.removeAll()
        refreshTask = nil
    }
    
    public func getDettagliProfilo() async throws -> DettagliProfilo {
        try requireReady()
        let response: DettagliProfiloResponse = try await apiRequest("dettaglioprofilo", method: "POST")
        guard response.success else { throw ArgoError.apiError(response.msg ?? "Errore") }
        return response.data
    }
    
    public func getLinkAllegato(uid: String) async throws -> String {
        try requireReady()
        return try await attachmentLink("downloadallegatobacheca", body: ["uid": uid])
    }

    public func getLinkAllegatoStudente(uid: String, pkScheda: String? = nil) async throws -> String {
        try requireReady()
        guard let pk = pkScheda ?? profile?.scheda.pk, !pk.isEmpty else {
            throw ArgoError.invalidResponse("Scheda alunno non disponibile.")
        }
        return try await attachmentLink("downloadallegatobachecaalunno", body: ["uid": uid, "pkScheda": pk])
    }

    private func attachmentLink(_ path: String, body: [String: String]) async throws -> String {
        let response: DownloadAllegatoResponse
        do {
            response = try await apiRequest(path, jsonBody: body)
        } catch ArgoError.httpError(let status) where status == 404 || status == 405 {
            response = try await apiRequest("famiglia/\(path)", jsonBody: body)
        }
        guard response.success, let link = response.url, !link.isEmpty else {
            throw ArgoError.apiError(response.msg ?? "Link all’allegato non disponibile.")
        }
        return link
    }
}
