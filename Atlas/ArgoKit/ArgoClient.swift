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
    @Published public var isReady = false
    @Published public var isLoading = false
    
    public let version: String
    public let cookieStorage: HTTPCookieStorage
    public var manualCookieJar: [String: [String: String]] = [:]
    public let session: URLSession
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
        
        let configuration = URLSessionConfiguration.ephemeral
        let cookieStorage = HTTPCookieStorage()
        configuration.httpCookieStorage = cookieStorage
        configuration.httpShouldSetCookies = true
        configuration.httpCookieAcceptPolicy = .always
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 60
        configuration.waitsForConnectivity = false
        
        self.cookieStorage = cookieStorage
        self.session = URLSession(
            configuration: configuration,
            delegate: NoRedirectDelegate(),
            delegateQueue: nil
        )
        
        restorePersistedState()
        
        if token != nil, loginData != nil {
            isReady = true
            Task { [weak self] in
                guard let self else { return }
                try? await self.login()
            }
        }
    }
    
    private func requireReady() throws {
        guard isReady else { throw ArgoError.notLoggedIn }
    }
    
    public func login() async throws {
        isLoading = true
        defer { isLoading = false }
        
        do {
            let hadToken = token != nil
            try await refreshToken()
            try await loadSession(hadToken: hadToken)
        } catch {
            if let argoError = error as? ArgoError, argoError.isAuthenticationFailure {
                resetSession()
            }
            throw error
        }
    }
    
    func loadSession(hadToken: Bool) async throws {
        if loginData == nil {
            try await fetchLoginData()
        }
        
        if hadToken, let profile {
            let lastUpdate = dashboard.map { argoFormatDate($0.dataAggiornamento) } ?? profile.anno.dataInizio
            let whatData = try await fetchWhat(lastUpdate: lastUpdate)
            if whatData.forceLogin {
                throw ArgoError.sessionExpired
            }
            if whatData.isModificato || whatData.differenzaSchede {
                try await fetchProfilo()
            }
            isReady = true
            if whatData.mostraPallino || dashboard?.sharedDocuments == nil {
                do {
                    try await fetchDashboard()
                } catch let error as ArgoError where error.isAuthenticationFailure {
                    throw error
                } catch { }
            }
            Task { try? await aggiornaData() }
            return
        }
        
        if profile == nil {
            try await fetchProfilo()
        }
        
        isReady = true
        
        do {
            try await fetchDashboard()
        } catch let error as ArgoError where error.isAuthenticationFailure {
            throw error
        } catch { }
    }
    
    public func refreshDashboard() async throws {
        do {
            try requireReady()
            try await refreshToken()
            if loginData == nil {
                try await fetchLoginData()
            }
            try await fetchDashboard()
        } catch {
            if let argoError = error as? ArgoError, argoError.isAuthenticationFailure {
                resetSession()
            }
            throw error
        }
    }
    
    public func logOut() async throws {
        guard token != nil || loginData != nil else {
            throw ArgoError.notLoggedIn
        }
        
        var remoteError: Error?
        do {
            try await rimuoviProfilo()
        } catch {
            remoteError = error
        }
        
        resetSession()
        
        if let remoteError {
            throw remoteError
        }
    }
    
    func resetSession() {
        clearPersistedState()
        token = nil
        loginData = nil
        profile = nil
        dashboard = nil
        openedNotices.removeAll()
        isReady = false
        pendingWebLogin = nil
        cookieStorage.removeCookies(since: .distantPast)
        manualCookieJar.removeAll()
        refreshTask = nil
    }
    
    public func getDettagliProfilo() async throws -> DettagliProfilo {
        try requireReady()
        let response: DettagliProfiloResponse = try await apiRequest("dettaglioprofilo", method: "POST")
        guard response.success else { throw ArgoError.apiError(response.msg ?? "Errore") }
        return response.data
    }
    
    public func getOrarioGiornaliero(date: Date = Date()) async throws -> [OraLezione] {
        try requireReady()
        let response: OrarioGiornalieroResponse = try await apiRequest(
            "famiglia/orario-giorno",
            jsonBody: ["datGiorno": argoFormatDate(date)]
        )
        guard response.success else { throw ArgoError.apiError(response.msg ?? "Errore") }
        return response.data.dati.values.flatMap { $0 }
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

    public func getVotiScrutinio() async throws -> [PeriodoScrutinio]? {
        try requireReady()
        let response: VotiScrutinioResponse = try await apiRequest(
            "famiglia/votiscrutinio",
            jsonBody: [:] as [String: String]
        )
        guard response.success else { throw ArgoError.apiError(response.msg ?? "Errore") }
        return response.data.votiScrutinio.first?.periodi
    }
    
    public func getRicevimenti() async throws -> RicevimentiData {
        try requireReady()
        let response: RicevimentiResponse = try await apiRequest(
            "ricevimento/load",
            jsonBody: [:] as [String: String]
        )
        guard response.success else { throw ArgoError.apiError(response.msg ?? "Errore") }
        return response.data
    }
    
    public func getTasse(pkScheda: String? = nil) async throws -> [Tassa] {
        try requireReady()
        let pk = pkScheda ?? profile?.scheda.pk ?? ""
        let response: TasseResponse = try await apiRequest(
            "pagamenti/listatassealunni",
            jsonBody: ["pkScheda": pk]
        )
        guard response.success else { throw ArgoError.apiError(response.msg ?? "Errore") }
        return response.data
    }
    
    public func getCurriculum(pkScheda: String? = nil) async throws -> [CurriculumEntry] {
        try requireReady()
        let response: CurriculumResponse = try await apiRequest(
            "famiglia/curriculum-alunno",
            method: "GET"
        )
        guard response.success else { throw ArgoError.apiError(response.msg ?? "Errore") }
        return response.data.curriculum
    }
}
