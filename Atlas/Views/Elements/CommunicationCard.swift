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
    let rawDate: String
    let unread: Bool
    let accentColor: Color
    var attachmentCount: Int = 0

    private var dateText: String {
        guard let date = AtlasDate.parseSchoolDate(rawDate) else { return rawDate }
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Oggi" }
        if calendar.isDateInYesterday(date) { return "Ieri" }
        let style = Date.FormatStyle.dateTime.locale(Locale(identifier: "it_IT")).day().month(.abbreviated)
        return date.formatted(calendar.isDate(date, equalTo: .now, toGranularity: .year) ? style : style.year())
    }

    var body: some View {
        let preview = message.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        let stacked = typeSize >= .xxLarge
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 5))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))

        VStack(alignment: .leading, spacing: 7) {
            layout {
                HStack(spacing: 6) {
                    if unread {
                        Circle()
                            .fill(accentColor)
                            .frame(width: 8, height: 8)
                            .accessibilityLabel("Non letta")
                    }
                    Text(subtitle.isEmpty ? "Comunicazione" : subtitle)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(unread ? accentColor : Color.secondary)
                        .lineLimit(stacked ? nil : 2)
                }
                if !stacked { Spacer(minLength: 0) }
                Text(dateText)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: true, vertical: false)
            }

            Text(preview.isEmpty ? title : preview)
                .font(.body.weight(unread ? .semibold : .regular))
                .foregroundStyle(.primary)
                .lineLimit(stacked ? 5 : 3)
                .fixedSize(horizontal: false, vertical: true)

            layout {
                if !preview.isEmpty && title != subtitle && title != preview && title != "Comunicazione" {
                    Text(title)
                        .lineLimit(stacked ? nil : 1)
                }
                if attachmentCount > 0 {
                    if !stacked { Spacer(minLength: 0) }
                    Label(attachmentCount == 1 ? "1 allegato" : "\(attachmentCount) allegati", systemImage: "paperclip")
                        .layoutPriority(1)
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.leading)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
