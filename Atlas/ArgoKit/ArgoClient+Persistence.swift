//
//  ArgoClient+Persistence.swift
//  Atlas
//
//  Created by Francesco on 11/05/26.
//

import Foundation

extension ArgoClient {
    private struct PersistedState: Codable {
        let token: Token?
        let loginData: LoginData?
        let profile: Profilo?
        let dashboard: DashboardDati?
        let openedNotices: Set<String>?
        let completedHomework: Set<String>?
        
        var hasContent: Bool {
            token != nil || loginData != nil || profile != nil || dashboard != nil
        }
    }
    
    private static let persistDebounce: UInt64 = 350_000_000
    
    private static let stateDirectoryName = "Atlas"
    private static let stateFileName = "client-state.json"
    
    static func makeStateFileURL() -> URL {
        let fileManager = FileManager.default
        let baseDirectory = fileManager.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first ?? fileManager.temporaryDirectory
        
        let appDirectory = baseDirectory.appendingPathComponent(
            stateDirectoryName,
            isDirectory: true
        )
        
        do {
            try fileManager.createDirectory(
                at: appDirectory,
                withIntermediateDirectories: true
            )
            try fileManager.setAttributes(
                [.protectionKey: FileProtectionType.complete],
                ofItemAtPath: appDirectory.path
            )
        } catch { }
        
        return appDirectory.appendingPathComponent(stateFileName)
    }
    
    private static func legacyStateFileURL() -> URL? {
        let fileManager = FileManager.default
        guard let baseDirectory = fileManager.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first else {
            return nil
        }
        
        return baseDirectory
            .appendingPathComponent(stateFileName)
    }
    
    func restorePersistedState() {
        let urls = [stateFileURL, Self.legacyStateFileURL()].compactMap { $0 }
        
        for url in urls {
            guard
                let data = try? Data(contentsOf: url),
                !data.isEmpty,
                let snapshot = try? argoJSONDecoder.decode(PersistedState.self, from: data)
            else {
                continue
            }
            
            isRestoringState = true
            token = snapshot.token
            loginData = snapshot.loginData
            profile = snapshot.profile
            dashboard = snapshot.dashboard
            openedNotices = snapshot.openedNotices ?? []
            completedHomework = snapshot.completedHomework ?? []
            isReady = token != nil && profile != nil
            isRestoringState = false
            
            if url != stateFileURL, writeSnapshot(snapshot) {
                try? FileManager.default.removeItem(at: url)
            }
            
            return
        }
    }
    
    func persistState() {
        guard !isRestoringState else { return }
        
        persistTask?.cancel()
        let snapshot = makeSnapshot()
        
        guard snapshot.hasContent else {
            clearPersistedState()
            return
        }
        
        persistTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.persistDebounce)
            guard !Task.isCancelled, let self else { return }
            self.writeSnapshot(snapshot)
        }
    }
    
    func flushPersistedState() {
        persistTask?.cancel()
        persistTask = nil
        
        let snapshot = makeSnapshot()
        guard snapshot.hasContent else {
            clearPersistedState()
            return
        }
        writeSnapshot(snapshot)
    }
    
    private func makeSnapshot() -> PersistedState {
        PersistedState(
            token: token,
            loginData: loginData,
            profile: profile,
            dashboard: dashboard,
            openedNotices: openedNotices,
            completedHomework: completedHomework
        )
    }
    
    @discardableResult
    private func writeSnapshot(_ snapshot: PersistedState) -> Bool {
        do {
            let data = try argoJSONEncoder.encode(snapshot)
            try data.write(
                to: stateFileURL,
                options: [.atomic, .completeFileProtection]
            )
            
            var url = stateFileURL
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? url.setResourceValues(values)
            return true
        } catch {
            return false
        }
    }
    
    func clearPersistedState() {
        persistTask?.cancel()
        persistTask = nil
        try? FileManager.default.removeItem(at: stateFileURL)
        if let legacyURL = Self.legacyStateFileURL() {
            try? FileManager.default.removeItem(at: legacyURL)
        }
    }
}
