//
//  ArgoSupport.swift
//  Atlas
//
//  Created by Francesco on 11/05/26.
//

import CryptoKit
import Foundation

public let argoClientId = "72fd6dea-d0ab-4bb9-8eaa-3ac24c84886c"
public let argoDefaultVersion = "4.3.1"
public let argoAPIBaseURL = "https://didattica.portaleargo.it/famiglia/api"
public let argoAuthURL = "https://auth.portaleargo.it"
public let argoRedirectURI = "it.argosoft.didup.famiglia.new://login-callback"

public enum ArgoError: LocalizedError {
    case notLoggedIn
    case apiError(String)
    case tokenError(String)
    case httpError(statusCode: Int)
    case sessionExpired
    case invalidLoginURL
    case invalidLoginCode
    case invalidWebLogin
    case invalidResponse(String)
    case network(Error)
    
    public var errorDescription: String? {
        switch self {
        case .notLoggedIn:
            return "Il client non ha effettuato il login."
        case .apiError(let message):
            return message
        case .tokenError(let message):
            return "Errore token: \(message)"
        case .httpError(let statusCode):
            return "Errore di rete (HTTP \(statusCode))."
        case .sessionExpired:
            return "La sessione è scaduta. Effettua di nuovo l'accesso."
        case .invalidLoginURL:
            return "URL di login non valido."
        case .invalidLoginCode:
            return "Codice di autorizzazione non trovato, controlla le credenziali."
        case .invalidWebLogin:
            return "Sessione di accesso non valida. Riprova."
        case .invalidResponse(let message):
            return "Risposta non valida: \(message)"
        case .network(let error):
            return "Errore di rete: \(error.localizedDescription)"
        }
    }
    
    public var isAuthenticationFailure: Bool {
        switch self {
        case .notLoggedIn, .tokenError, .sessionExpired, .invalidLoginCode, .invalidWebLogin:
            return true
        case .httpError(let statusCode):
            return statusCode == 401 || statusCode == 403
        case .apiError, .invalidLoginURL, .invalidResponse, .network:
            return false
        }
    }
}

struct ArgoPendingLogin {
    let codeVerifier: String
    let state: String
    let nonce: String
}

let argoJSONDecoder = JSONDecoder()
let argoJSONEncoder = JSONEncoder()

private enum ArgoDateFormatters {
    static let httpDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return formatter
    }()
}

private extension CharacterSet {
    static let argoQueryValueAllowed: CharacterSet = {
        var set = CharacterSet.urlQueryAllowed
        set.remove(charactersIn: "&=+")
        return set
    }()
}

private let argoAppUA = "didUPFamiglia/420 CFNetwork/3860.500.112 Darwin/25.4.0"

func argoFormatDate(_ date: Date) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .current
    let components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second, .nanosecond], from: date)
    let milliseconds = (components.nanosecond ?? 0) / 1_000_000
    return String(
        format: "%04d-%02d-%02d %02d:%02d:%02d.%03d",
        components.year ?? 0,
        components.month ?? 0,
        components.day ?? 0,
        components.hour ?? 0,
        components.minute ?? 0,
        components.second ?? 0,
        milliseconds
    )
}

func argoRandomString(_ length: Int) -> String {
    guard length > 0 else { return "" }
    
    let characters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")
    var generator = SystemRandomNumberGenerator()
    
    return String(
        (0..<length).compactMap { _ in
            characters.randomElement(using: &generator)
        }
    )
}

func pkceChallengeFromVerifier(_ verifier: String) -> String {
    let digest = SHA256.hash(data: Data(verifier.utf8))
    return Data(digest)
        .base64EncodedString()
        .replacingOccurrences(of: "+", with: "-")
        .replacingOccurrences(of: "/", with: "_")
        .replacingOccurrences(of: "=", with: "")
}

func parseHTTPDate(_ string: String?) -> Date? {
    guard let string else { return nil }
    return ArgoDateFormatters.httpDate.date(from: string)
}

func formEncode(_ params: [(String, String)]) -> Data {
    params
        .map { key, value in
            let encodedValue = value.addingPercentEncoding(withAllowedCharacters: .argoQueryValueAllowed) ?? value
            return "\(key)=\(encodedValue)"
        }
        .joined(separator: "&")
        .data(using: .utf8) ?? Data()
}

func queryValue(_ name: String, in url: URL) -> String? {
    URLComponents(url: url, resolvingAgainstBaseURL: false)?
        .queryItems?
        .first(where: { $0.name == name })?
        .value
}

func applyAppHeaders(_ request: inout URLRequest) {
    request.setValue(argoAppUA, forHTTPHeaderField: "User-Agent")
    request.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
    request.setValue("it-IT,it;q=0.9,en;q=0.8", forHTTPHeaderField: "Accept-Language")
    request.setValue("https://www.portaleargo.it", forHTTPHeaderField: "Origin")
    request.setValue("https://www.portaleargo.it/", forHTTPHeaderField: "Referer")
    request.setValue("WEB", forHTTPHeaderField: "os-type")
    request.setValue("u=1, i", forHTTPHeaderField: "Priority")
}

struct TokenPartial: Decodable {
    let access_token: String
    let expires_in: Int
    let id_token: String?
    let refresh_token: String?
    let scope: String?
    let token_type: String?
}

struct TokenError: Decodable {
    let error: String
    let error_description: String?
}

func argoTokenErrorMessage(_ error: TokenError) -> String {
    if let description = error.error_description?.trimmingCharacters(in: .whitespacesAndNewlines),
       !description.isEmpty {
        return "\(error.error): \(description)"
    }
    return error.error
}

func handleOperation<T: PKIdentifiable>(_ incoming: [APIOperation<T>], old: [T]?) -> [T] {
    var result: [T] = old ?? []
    var indexByPK: [String: Int] = [:]
    indexByPK.reserveCapacity(result.count)
    for (index, item) in result.enumerated() {
        indexByPK[item.pk] = index
    }
    var toDelete = Set<String>()
    
    for item in incoming {
        switch item {
        case .delete(let pk):
            toDelete.insert(pk)
        case .insert(let value):
            if let index = indexByPK[value.pk] {
                result[index] = value
            } else {
                indexByPK[value.pk] = result.count
                result.append(value)
            }
        }
    }
    
    return toDelete.isEmpty ? result : result.filter { !toDelete.contains($0.pk) }
}

func handleOperationCustomPK<T>(_ incoming: [APIOperationCustomPK<T>], old: [T]?, pk: (T) -> String) -> [T] {
    var result: [T] = old ?? []
    var indexByKey: [String: Int] = [:]
    indexByKey.reserveCapacity(result.count)
    for (index, item) in result.enumerated() {
        indexByKey[pk(item)] = index
    }
    var toDelete = Set<String>()
    
    for item in incoming {
        switch item {
        case .delete(let pkValue):
            toDelete.insert(pkValue)
        case .insert(let value):
            let key = pk(value)
            if let index = indexByKey[key] {
                result[index] = value
            } else {
                indexByKey[key] = result.count
                result.append(value)
            }
        }
    }
    
    return toDelete.isEmpty ? result : result.filter { !toDelete.contains(pk($0)) }
}

final class NoRedirectDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) { completionHandler(nil) }
}
