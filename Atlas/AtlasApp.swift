//
//  AtlasApp.swift
//  Atlas
//
//  Created by Francesco on 11/05/26.
//

import SwiftUI

@main
struct AtlasApp: App {
    @StateObject private var client = ArgoClient()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(client)
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase != .active {
                        client.flushPersistedState()
                    }
                }
        }
    }
}

struct RootView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject var client: ArgoClient

    var body: some View {
        Group {
            if client.isReady {
                ContentView()
                    .transition(.asymmetric(
                        insertion: .move(edge: .trailing),
                        removal:   .move(edge: .leading)
                    ).combined(with: .opacity))
            } else {
                LoginView()
                    .transition(.asymmetric(
                        insertion: .move(edge: .leading),
                        removal:   .move(edge: .trailing)
                    ).combined(with: .opacity))
            }
        }
        .errorAlert($client.sessionError, title: "Aggiornamento non riuscito")
        .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: client.isReady)
        .transaction { transaction in
            if reduceMotion {
                transaction.animation = nil
                transaction.disablesAnimations = true
            }
        }
    }
}
