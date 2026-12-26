//
//  UIHelpers.swift
//  Atlas
//

import SwiftUI
import UIKit

enum AtlasTheme {
    static let accent = Color(uiColor: .systemBlue)

    static let pageBackground = Color(uiColor: .systemGroupedBackground)
    static let cardFill = Color(uiColor: .secondarySystemGroupedBackground)
}

struct AtlasBackground: View {
    var body: some View {
        AtlasTheme.pageBackground
            .ignoresSafeArea()
    }
}

extension View {
    func atlasCard() -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return background(AtlasTheme.cardFill, in: shape)
    }
}

struct AtlasRowGroup<Item, ID: Hashable, Content: View>: View {
    let items: [Item]
    let id: KeyPath<Item, ID>
    @ViewBuilder let content: (Item) -> Content

    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(items, id: id) { item in
                VStack(spacing: 0) {
                    if item[keyPath: id] != items.first?[keyPath: id] {
                        Divider()
                    }
                    content(item)
                        .padding(.vertical, 6)
                }
            }
        }
        .padding(.horizontal, 16)
        .atlasCard()
    }
}

struct StudentMonogram: View {
    let name: String
    var interactive = false
    @ScaledMetric(relativeTo: .headline) private var diameter = 52.0

    var body: some View {
        Text(name.nameInitials)
            .font(.headline)
            .foregroundStyle(.tint)
            .frame(width: diameter, height: diameter)
            .atlasGlass(in: Circle(), tint: AtlasTheme.accent.opacity(0.12),
                        interactive: interactive, fallback: AtlasTheme.accent.opacity(0.12))
            .accessibilityHidden(true)
    }
}

struct IconBadge: View {
    let systemName: String
    var color: Color = AtlasTheme.accent
    var size: CGFloat = 34

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct MetadataLabel: View {
    let text: String
    var systemImage: String? = nil
    var color: Color = AtlasTheme.accent

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.caption)
            }
            Text(text)
                .lineLimit(1)
        }
        .font(.caption)
        .foregroundStyle(color)
    }
}

extension String {
    var nameInitials: String {
        split(separator: " ")
            .prefix(2)
            .compactMap { $0.first }
            .map(String.init)
            .joined()
            .uppercased()
    }
}

extension View {
    func errorAlert(_ message: Binding<String?>, title: String = "Operazione non riuscita") -> some View {
        alert(
            title,
            isPresented: Binding(
                get: { message.wrappedValue != nil },
                set: { if !$0 { message.wrappedValue = nil } }
            ),
            actions: {
                Button("OK", role: .cancel) { message.wrappedValue = nil }
            },
            message: {
                Text(message.wrappedValue ?? "Si è verificato un errore.")
            }
        )
    }
}

struct PressableCardStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var scale: CGFloat = 0.985

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? scale : 1)
            .opacity(configuration.isPressed ? 0.94 : 1)
            .animation(reduceMotion ? nil : .snappy(duration: 0.16), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PressableCardStyle {
    static var pressableCard: PressableCardStyle { PressableCardStyle() }
}

extension View {
    func copyMenu(_ text: String) -> some View {
        contextMenu {
            Button {
                UIPasteboard.general.string = text
            } label: {
                Label("Copia", systemImage: "doc.on.doc")
            }
        }
    }
}

struct SectionLink: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title).font(.title2.bold())
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.subheadline.bold())
                    .foregroundStyle(.secondary)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isHeader)
        .accessibilityHint("Mostra tutto")
    }
}
