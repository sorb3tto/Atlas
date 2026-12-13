//
//  CommunicationCard.swift
//  Atlas
//
//  Created by Francesco on 13/05/26.
//

import SwiftUI

struct CommunicationCard: View {
    let title: String
    let subtitle: String
    let message: String
    let dateText: String
    let unread: Bool
    let accentColor: Color
    var attachmentCount: Int = 0
    var showsChevron: Bool = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(accentColor)
                .frame(width: 4)

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(title)
                            .font(.subheadline.bold())
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: 6) {
                        Text(dateText)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                        HStack(spacing: 6) {
                            if attachmentCount > 0 {
                                Label("\(attachmentCount)", systemImage: "paperclip")
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.secondary)
                                    .labelStyle(.titleAndIcon)
                                    .accessibilityLabel("\(attachmentCount) allegati")
                            }
                            if unread {
                                Circle()
                                    .fill(accentColor)
                                    .frame(width: 7, height: 7)
                                    .accessibilityLabel("Non letta")
                            }
                            if showsChevron {
                                Image(systemName: "chevron.right")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                }
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .lineLimit(4)
                    .multilineTextAlignment(.leading)
            }
        }
        .padding(14)
        .applyLiquidGlassBackground(cornerRadius: 18)
        .accessibilityElement(children: .combine)
        .accessibilityHint(unread ? "Comunicazione non letta" : "")
    }
}
