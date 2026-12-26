//
//  ContentView.swift
//  Atlas
//
//  Created by Francesco on 11/05/26.
//

import SwiftUI

enum AppTab: Int, Hashable {
    case home
    case voti
    case registro
    case bacheca
    case profilo

    var title: String {
        switch self {
        case .home: return "Home"
        case .voti: return "Voti"
        case .registro: return "Registro"
        case .bacheca: return "Bacheca"
        case .profilo: return "Profilo"
        }
    }

    var symbol: String {
        switch self {
        case .home: return "house"
        case .voti: return "star"
        case .registro: return "book"
        case .bacheca: return "megaphone"
        case .profilo: return "person"
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var client: ArgoClient
    @SceneStorage("selectedTab") private var selectedTabRaw = AppTab.home.rawValue

    private var selectedTab: Binding<AppTab> {
        Binding(
            get: { AppTab(rawValue: selectedTabRaw) ?? .home },
            set: { selectedTabRaw = $0.rawValue }
        )
    }

    @State private var notices: [CommunicationDisplayItem] = []

    var body: some View {
        TabView(selection: selectedTab) {
            DashboardView(selectedTab: selectedTab, notices: notices)
                .tabItem {
                    Label(AppTab.home.title, systemImage: AppTab.home.symbol)
                }
                .tag(AppTab.home)

            VotiView()
                .tabItem {
                    Label(AppTab.voti.title, systemImage: AppTab.voti.symbol)
                }
                .tag(AppTab.voti)

            RegistroView()
                .tabItem {
                    Label(AppTab.registro.title, systemImage: AppTab.registro.symbol)
                }
                .tag(AppTab.registro)

            BachecaView(items: notices)
                .tabItem {
                    Label(AppTab.bacheca.title, systemImage: AppTab.bacheca.symbol)
                }
                .badge(notices.filter(\.isUnread).count)
                .tag(AppTab.bacheca)

            ProfileView()
                .tabItem {
                    Label(AppTab.profilo.title, systemImage: AppTab.profilo.symbol)
                }
                .tag(AppTab.profilo)
        }
        .onChange(of: client.dashboard?.dataAggiornamento, initial: true) { _, _ in
            notices = CommunicationDisplayItem.feed(for: client)
        }
        .onChange(of: client.openedNotices) { _, _ in
            notices = CommunicationDisplayItem.feed(for: client)
        }
        .atlasTabBehavior()
        .tint(AtlasTheme.accent)
        .sensoryFeedback(.selection, trigger: selectedTabRaw)
    }
}
