//
//  CommunicationCard.swift
//  Atlas
//
//  Created by Francesco on 13/05/26.
//

import SwiftUI

struct CommunicationCard: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: String
    let subtitle: String
    let message: String
    let dateText: String
    let unread: Bool
    let accentColor: Color
    var attachmentCount: Int = 0

    var body: some View {
        let header = typeSize >= .xxLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        VStack(alignment: .leading, spacing: 6) {
            header {
                HStack(spacing: 7) {
                    if unread {
                        Circle()
                            .fill(accentColor)
                            .frame(width: 8, height: 8)
                            .accessibilityLabel("Non letta")
                    }
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                }
                if typeSize < .xxLarge { Spacer(minLength: 0) }
                Text(dateText)
                    .font(.footnote)
                    .layoutPriority(1)
            }
            if !subtitle.isEmpty && subtitle != title {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
            }
            Text(message)
                .font(.subheadline)
                .lineLimit(3)
            if attachmentCount > 0 {
                Label(attachmentCount == 1 ? "1 allegato" : "\(attachmentCount) allegati", systemImage: "paperclip")
                    .font(.caption)
            }
        }
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.leading)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
