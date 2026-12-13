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
        
        let now = Date()
        let scopeList = "[" + token.scope.split(separator: " ").joined(separator: ", ") + "]"
        
        let bodyDict: [String: String?] = [
            "r-token": token.refresh_token,
            "client-id": argoClientId,
            "scopes": scopeList,
            "old-bearer": token.access_token,
            "primo-accesso": "false",
            "ripeti-login": "false",
            "exp-bearer": argoFormatDate(token.expireDate),
            "ts-app": argoFormatDate(now),
            "proc": "initState_global_random_12345",
            "username": loginData?.username,
        ]
        
        let (data, response) = try await apiRequestRaw(
            "auth/refresh-token",
            jsonBody: bodyDict.compactMapValues { $0 },
            validateStatus: false
        )
        var expireDate = parseHTTPDate((response as? HTTPURLResponse)?.value(forHTTPHeaderField: "date")) ?? now
        
        if let error = try? argoJSONDecoder.decode(TokenError.self, from: data) {
            self.token = nil
            throw ArgoError.tokenError("\(error.error): \(error.error_description)")
        }
        
        let partial = try argoJSONDecoder.decode(TokenPartial.self, from: data)
        expireDate.addTimeInterval(TimeInterval(partial.expires_in))
        
        self.token = Token(
            access_token: partial.access_token,
            expires_in: partial.expires_in,
            id_token: partial.id_token ?? token.id_token,
            refresh_token: partial.refresh_token ?? token.refresh_token,
            scope: partial.scope ?? token.scope,
            token_type: partial.token_type ?? token.token_type,
            expireDate: expireDate
        )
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
        
        pendingWebLogin = ArgoPendingLogin(
            codeVerifier: codeVerifier,
            state: state,
            nonce: nonce
        )
        return url
    }
    
    func completeWebLogin(callbackURL: URL) async throws {
        guard let pending = pendingWebLogin else { throw ArgoError.invalidWebLogin }
        pendingWebLogin = nil
        
        isLoading = true
        defer { isLoading = false }
        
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
            
            token = try await exchangeCodeForToken(
                code: code,
                codeVerifier: pending.codeVerifier
            )
            try await loadSession(hadToken: false)
        } catch {
            if let argoError = error as? ArgoError, argoError.isAuthenticationFailure {
                resetSession()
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
            throw ArgoError.tokenError("\(error.error): \(error.error_description)")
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
