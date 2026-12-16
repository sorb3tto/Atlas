//
//  ArgoClient+Auth.swift
//  Atlas
//
//  Created by Francesco on 11/05/26.
//

import Foundation

extension ArgoClient {
    func refreshToken(force: Bool = false) async throws {
        guard let token else { throw ArgoError.notLoggedIn }
        
        guard force || token.expireDate <= Date().addingTimeInterval(60) else { return }
        
        if let refreshTask {
            try await refreshTask.value
            return
        }
        
        let current = session
        let task = Task { @MainActor in
            try self.checkSession(current)
            defer { if self.session === current { self.refreshTask = nil } }
            try await self.performTokenRefresh()
        }
        refreshTask = task
        try await task.value
    }
    
    private func performTokenRefresh() async throws {
        guard let token else { throw ArgoError.notLoggedIn }
        let refreshToken = token.refresh_token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !refreshToken.isEmpty else { throw ArgoError.sessionExpired }
        
        guard let tokenURL = URL(string: "\(argoAuthURL)/oauth2/token") else {
            throw ArgoError.invalidLoginURL
        }
        
        var request = URLRequest(url: tokenURL)
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "content-type")
        applyAppHeaders(&request)
        request.httpBody = formEncode([
            ("grant_type", "refresh_token"),
            ("refresh_token", refreshToken),
            ("client_id", argoClientId),
        ])
        
        let current = session
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw ArgoError.network(error)
        }
        
        let http = response as? HTTPURLResponse
        let statusCode = http?.statusCode ?? 0
        let now = Date()
        var expireDate = parseHTTPDate(http?.value(forHTTPHeaderField: "date")) ?? now
        let tokenError = try? argoJSONDecoder.decode(TokenError.self, from: data)
        
        if !(200..<300).contains(statusCode) {
            if let tokenError {
                if statusCode == 400 || statusCode == 401 || statusCode == 403 {
                    throw ArgoError.tokenError(argoTokenErrorMessage(tokenError))
                }
                throw ArgoError.invalidResponse(argoTokenErrorMessage(tokenError))
            }
            if statusCode == 400 || statusCode == 401 || statusCode == 403 {
                throw ArgoError.tokenError("Rinnovo della sessione rifiutato (HTTP \(statusCode)).")
            }
            throw ArgoError.httpError(statusCode: statusCode)
        }
        
        if let tokenError {
            throw ArgoError.tokenError(argoTokenErrorMessage(tokenError))
        }
        
        let partial: TokenPartial
        do {
            partial = try argoJSONDecoder.decode(TokenPartial.self, from: data)
        } catch {
            throw ArgoError.invalidResponse("Risposta di rinnovo token non valida.")
        }
        
        expireDate.addTimeInterval(TimeInterval(partial.expires_in))
        
        let nextRefreshToken: String
        if let returned = partial.refresh_token?.trimmingCharacters(in: .whitespacesAndNewlines), !returned.isEmpty {
            nextRefreshToken = returned
        } else {
            nextRefreshToken = token.refresh_token
        }
        
        let nextScope: String
        if let returned = partial.scope, !returned.isEmpty {
            nextScope = returned
        } else {
            nextScope = token.scope
        }
        
        try checkSession(current)
        self.token = Token(
            access_token: partial.access_token,
            expires_in: partial.expires_in,
            id_token: partial.id_token ?? token.id_token,
            refresh_token: nextRefreshToken,
            scope: nextScope,
            token_type: partial.token_type ?? token.token_type,
            expireDate: expireDate
        )
        
        self.loginData = nil
    }
    
    func beginWebLogin() throws -> URL {
        let codeVerifier = argoRandomString(43)
        let state = argoRandomString(43)
        let nonce = argoRandomString(43)
        
        guard let url = argoAuthorizationURL(
            challenge: pkceChallengeFromVerifier(codeVerifier),
            state: state,
            nonce: nonce
        ) else {
            throw ArgoError.invalidLoginURL
        }
        
        if token != nil { resetSession() }
        pendingWebLogin = ArgoPendingLogin(
            codeVerifier: codeVerifier,
            state: state
        )
        return url
    }
    
    func completeWebLogin(callbackURL: URL) async throws {
        guard let pending = pendingWebLogin else { throw ArgoError.invalidWebLogin }
        pendingWebLogin = nil
        
        let current = session
        isLoading = true
        defer { if session === current { isLoading = false } }
        
        do {
            if let error = queryValue("error", in: callbackURL) {
                let description = queryValue("error_description", in: callbackURL) ?? error
                throw ArgoError.tokenError(description)
            }
            
            guard queryValue("state", in: callbackURL) == pending.state else {
                throw ArgoError.invalidWebLogin
            }
            
            guard let code = queryValue("code", in: callbackURL) else {
                throw ArgoError.invalidLoginCode
            }
            
            let newToken = try await exchangeCodeForToken(
                code: code,
                codeVerifier: pending.codeVerifier
            )
            try checkSession(current)
            token = newToken
            try await loadSession(hadToken: false)
        } catch {
            try checkSession(current)
            if let argoError = error as? ArgoError, argoError.isAuthenticationFailure {
                resetSession()
            } else if isReady {
                sessionError = error.localizedDescription
                return
            }
            throw error
        }
    }
    
    func exchangeCodeForToken(code: String, codeVerifier: String) async throws -> Token {
        let now = Date()
        guard let tokenURL = URL(string: "\(argoAuthURL)/oauth2/token") else {
            throw ArgoError.invalidLoginURL
        }
        
        var request = URLRequest(url: tokenURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "content-type")
        applyAppHeaders(&request)
        request.httpBody = formEncode([
            ("code", code),
            ("grant_type", "authorization_code"),
            ("redirect_uri", argoRedirectURI),
            ("code_verifier", codeVerifier),
            ("client_id", argoClientId),
        ])
        applyCookies(&request)
        
        let (data, response) = try await session.data(for: request)
        storeCookies(from: response, fallbackURL: request.url)
        var expireDate = parseHTTPDate((response as? HTTPURLResponse)?.value(forHTTPHeaderField: "date")) ?? now
        
        if let error = try? argoJSONDecoder.decode(TokenError.self, from: data) {
            throw ArgoError.tokenError(argoTokenErrorMessage(error))
        }
        
        let partial = try argoJSONDecoder.decode(TokenPartial.self, from: data)
        expireDate.addTimeInterval(TimeInterval(partial.expires_in))
        
        return Token(
            access_token: partial.access_token,
            expires_in: partial.expires_in,
            id_token: partial.id_token ?? "",
            refresh_token: partial.refresh_token ?? "",
            scope: partial.scope ?? "",
            token_type: partial.token_type ?? "Bearer",
            expireDate: expireDate
        )
    }
}

private let argoScopes = ["openid", "offline", "profile", "user.roles", "argo"]

private func argoAuthorizationURL(challenge: String, state: String, nonce: String ) -> URL? {
    let scope = argoScopes.joined(separator: "%20")
    let value =
    "\(argoAuthURL)/oauth2/auth" +
    "?prompt=login" +
    "&nonce=\(nonce)" +
    "&response_type=code" +
    "&code_challenge_method=S256" +
    "&scope=\(scope)" +
    "&code_challenge=\(challenge)" +
    "&redirect_uri=\(argoRedirectURI)" +
    "&client_id=\(argoClientId)" +
    "&state=\(state)"
    
    return URL(string: value)
}
