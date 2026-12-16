//
//  ArgoClient+Network.swift
//  Atlas
//
//  Created by Francesco on 11/05/26.
//

import Foundation

private struct AnyEncodable: Encodable {
    private let encodeClosure: (Encoder) throws -> Void
    
    init(_ value: Encodable) {
        encodeClosure = value.encode
    }
    
    func encode(to encoder: Encoder) throws {
        try encodeClosure(encoder)
    }
}

extension ArgoClient {
    func applyCookies(_ request: inout URLRequest) {
        guard let url = request.url else { return }
        
        var pairs: [String: String] = [:]
        
        for cookie in cookieStorage.cookies(for: url) ?? [] {
            pairs[cookie.name] = cookie.value
        }
        
        if let host = url.host?.lowercased(), let hostCookies = manualCookiesForHost(host) {
            for (name, value) in hostCookies {
                pairs[name] = value
            }
        }
        
        guard !pairs.isEmpty else { return }
        let header = pairs
            .sorted { $0.key < $1.key }
            .map { "\($0.key)=\($0.value)" }
            .joined(separator: "; ")
        request.setValue(header, forHTTPHeaderField: "Cookie")
    }
    
    func storeCookies(from response: URLResponse, fallbackURL: URL?) {
        guard let http = response as? HTTPURLResponse else { return }
        guard let url = response.url ?? fallbackURL else { return }
        
        var headerFields: [String: String] = [:]
        for (rawKey, rawValue) in http.allHeaderFields {
            guard let key = rawKey as? String, let value = rawValue as? String else { continue }
            headerFields[key] = value
        }
        
        let cookies = HTTPCookie.cookies(withResponseHeaderFields: headerFields, for: url)
        for cookie in cookies {
            cookieStorage.setCookie(cookie)
        }
        
        if let host = url.host?.lowercased() {
            let setCookieLines = extractSetCookieLines(from: http)
            for line in setCookieLines {
                storeManualCookie(setCookieLine: line, host: host)
            }
        }
    }
    
    func extractSetCookieLines(from response: HTTPURLResponse) -> [String] {
        guard let raw = response.value(forHTTPHeaderField: "Set-Cookie"), !raw.isEmpty else {
            return []
        }
        return splitCombinedSetCookieHeader(raw)
    }
    
    func splitCombinedSetCookieHeader(_ raw: String) -> [String] {
        var lines: [String] = []
        var current = ""
        let chars = Array(raw)
        var index = 0
        
        while index < chars.count {
            let ch = chars[index]
            
            if ch == "," {
                var probe = index + 1
                while probe < chars.count && chars[probe].isWhitespace { probe += 1 }
                
                var cursor = probe
                var sawEquals = false
                var hitTerminator = false
                while cursor < chars.count {
                    if chars[cursor] == "=" {
                        sawEquals = true
                        break
                    }
                    if chars[cursor] == ";" || chars[cursor] == "," || chars[cursor].isWhitespace {
                        hitTerminator = true
                        break
                    }
                    cursor += 1
                }
                
                if sawEquals && !hitTerminator {
                    let trimmed = current.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty { lines.append(trimmed) }
                    current = ""
                    index += 1
                    continue
                }
            }
            
            current.append(ch)
            index += 1
        }
        
        let tail = current.trimmingCharacters(in: .whitespacesAndNewlines)
        if !tail.isEmpty { lines.append(tail) }
        return lines
    }
    
    func storeManualCookie(setCookieLine: String, host: String) {
        let firstPart = setCookieLine.split(separator: ";", maxSplits: 1).first.map(String.init) ?? setCookieLine
        guard let eqIndex = firstPart.firstIndex(of: "=") else { return }
        
        let name = String(firstPart[..<eqIndex]).trimmingCharacters(in: .whitespaces)
        let value = String(firstPart[firstPart.index(after: eqIndex)...]).trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        
        var hostMap = manualCookieJar[host] ?? [:]
        hostMap[name] = value
        manualCookieJar[host] = hostMap
    }
    
    func manualCookiesForHost(_ host: String) -> [String: String]? {
        var pairs: [String: String] = [:]
        
        for (storedHost, cookies) in manualCookieJar where host.hasSuffix("." + storedHost) {
            pairs.merge(cookies) { _, new in new }
        }
        
        if let exact = manualCookieJar[host] {
            pairs.merge(exact) { _, new in new }
        }
        
        return pairs.isEmpty ? nil : pairs
    }
    
    func apiRequest<T: Decodable>(
        _ path: String,
        method: String? = nil,
        jsonBody: Encodable? = nil
    ) async throws -> T {
        let (data, _) = try await apiRequestRaw(path, method: method, jsonBody: jsonBody)
        
        do {
            return try argoJSONDecoder.decode(T.self, from: data)
        } catch {
            throw ArgoError.invalidResponse(
                "Impossibile interpretare la risposta di \(path)."
            )
        }
    }
    
    func apiRequestRaw(_ path: String, method: String? = nil, jsonBody: Encodable? = nil, isRetry: Bool = false) async throws -> (Data, URLResponse) {
        let current = session
        let hasBody = jsonBody != nil
        let httpMethod = method ?? (hasBody ? "POST" : "GET")
        
        guard let url = URL(string: "\(argoAPIBaseURL)/\(path)") else {
            throw ArgoError.invalidLoginURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = httpMethod
        request.timeoutInterval = 30
        applyAppHeaders(&request)
        request.setValue(version, forHTTPHeaderField: "argo-client-version")
        
        if let accessToken = token?.access_token, !accessToken.isEmpty {
            request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "authorization")
        }
        
        if let loginData {
            request.setValue(loginData.token, forHTTPHeaderField: "x-auth-token")
            request.setValue(loginData.codMin, forHTTPHeaderField: "x-cod-min")
        }
        
        if let body = jsonBody {
            request.setValue("application/json", forHTTPHeaderField: "content-type")
            request.httpBody = try argoJSONEncoder.encode(AnyEncodable(body))
        }
        
        applyCookies(&request)
        
        do {
            let (data, response) = try await session.data(for: request)
            try checkSession(current)
            storeCookies(from: response, fallbackURL: request.url)
            
            if let http = response as? HTTPURLResponse {
                if http.statusCode == 401 || http.statusCode == 403 || http.statusCode == 458 {
                    let canRefresh = !isRetry
                        && token != nil
                        && !path.hasPrefix("auth/")
                        && path != "login"
                    
                    if canRefresh {
                        try await refreshToken(force: true)
                        try checkSession(current)
                        if loginData == nil {
                            try await fetchLoginData()
                            try checkSession(current)
                        }
                        return try await apiRequestRaw(
                            path,
                            method: method,
                            jsonBody: jsonBody,
                            isRetry: true
                        )
                    }
                    throw ArgoError.sessionExpired
                }
                
                guard (200..<300).contains(http.statusCode) else {
                    throw ArgoError.httpError(statusCode: http.statusCode)
                }
            }
            
            return (data, response)
        } catch let error as ArgoError {
            try checkSession(current)
            if error.isAuthenticationFailure {
                resetSession()
            }
            throw error
        } catch {
            throw ArgoError.network(error)
        }
    }
    
    func fetchLoginData() async throws {
        let current = session
        let body: [String: String] = [
            "lista-opzioni-notifiche": "{}",
            "lista-x-auth-token": "[]",
            "clientID": argoRandomString(163),
        ]
        let response: LoginResponse = try await apiRequest("login", jsonBody: body)
        guard response.success, let first = response.data.first else {
            throw ArgoError.apiError(response.msg ?? "Errore nel recupero dati di login")
        }
        try checkSession(current)
        loginData = first
    }
    
    func fetchProfilo() async throws {
        let current = session
        let response: ProfiloResponse = try await apiRequest("profilo")
        guard response.success else { throw ArgoError.apiError(response.msg ?? "Errore profilo") }
        try checkSession(current)
        profile = response.data
    }
    
    func fetchDashboard() async throws {
        let current = session
        guard let prof = profile else { return }
        
        let cached = dashboard?.sharedDocuments == nil ? nil : dashboard
        let since = cached.map { argoFormatDate($0.dataAggiornamento) } ?? "\(prof.anno.dataInizio) 00:00:00.000"
        
        let body: [String: String] = [
            "dataultimoaggiornamento": since,
        ]
        
        let (data, response) = try await apiRequestRaw("dashboard/dashboard", jsonBody: body)
        try checkSession(current)
        let serverDate = parseHTTPDate((response as? HTTPURLResponse)?.value(forHTTPHeaderField: "date")) ?? Date()
        let decoded = try argoJSONDecoder.decode(DashboardResponse.self, from: data)
        guard decoded.success, let raw = decoded.data.dati.first else {
            throw ArgoError.apiError(decoded.msg ?? "Errore dashboard")
        }
        
        let previous = raw.rimuoviDatiLocali ?? false ? nil : cached
        
        dashboard = DashboardDati(
            mediaPerMese: raw.mediaPerMese ?? previous?.mediaPerMese,
            sharedDocuments: handleOperation(raw.fileCondivisi?.listaFile ?? [], old: previous?.sharedDocuments),
            fuoriClasse: handleOperation(raw.fuoriClasse ?? [], old: previous?.fuoriClasse),
            msg: raw.msg ?? "",
            opzioni: raw.opzioni ?? previous?.opzioni ?? [],
            mediaGenerale: raw.mediaGenerale ?? previous?.mediaGenerale ?? 0,
            listaMaterie: raw.listaMaterie ?? previous?.listaMaterie ?? [],
            rimuoviDatiLocali: raw.rimuoviDatiLocali ?? false,
            listaPeriodi: raw.listaPeriodi ?? previous?.listaPeriodi,
            promemoria: handleOperation(raw.promemoria ?? [], old: previous?.promemoria),
            bacheca: handleOperation(raw.bacheca ?? [], old: previous?.bacheca),
            voti: handleOperation(raw.voti ?? [], old: previous?.voti),
            bachecaAlunno: handleOperation(raw.bachecaAlunno ?? [], old: previous?.bachecaAlunno),
            registro: handleOperation(raw.registro ?? [], old: previous?.registro),
            appello: handleOperation(raw.appello ?? [], old: previous?.appello),
            prenotazioniAlunni: handleOperation(raw.prenotazioniAlunni ?? [], old: previous?.prenotazioniAlunni),
            listaDocentiClasse: raw.listaDocentiClasse ?? previous?.listaDocentiClasse ?? [],
            mediaMaterie: raw.mediaMaterie ?? previous?.mediaMaterie ?? [:],
            mediaPerPeriodo: raw.mediaPerPeriodo ?? previous?.mediaPerPeriodo,
            ricaricaDati: raw.ricaricaDati ?? false,
            profiloDisabilitato: raw.profiloDisabilitato ?? false,
            classiExtra: raw.classiExtra ?? false,
            pk: raw.pk ?? previous?.pk ?? "",
            dataAggiornamento: serverDate
        )
    }
    
    func fetchWhat(lastUpdate: String) async throws -> WhatDati {
        let authToken = "[\"\(loginData?.token ?? "")\"]"
        
        let body: [String: String] = [
            "dataultimoaggiornamento": lastUpdate,
            "lista-x-auth-token": authToken,
            "lista-x-auth-token-account": authToken,
        ]
        
        let response: WhatResponse = try await apiRequest("dashboard/what", jsonBody: body)
        guard response.success, let first = response.data.dati.first else {
            throw ArgoError.apiError(response.msg ?? "Errore what")
        }
        return first
    }
    
    func aggiornaData() async throws {
        let body = ["dataultimoaggiornamento": argoFormatDate(Date())]
        let response: GenericResponse = try await apiRequest("dashboard/aggiornadata", jsonBody: body)
        guard response.success else { throw ArgoError.apiError(response.msg ?? "Errore aggiornadata") }
    }
    
    func rimuoviProfilo() async throws {
        let response: GenericResponse = try await apiRequest("rimuoviprofilo", jsonBody: [:] as [String: String])
        guard response.success else { throw ArgoError.apiError(response.msg ?? "Errore logout") }
    }
}
