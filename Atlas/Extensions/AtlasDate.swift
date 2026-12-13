//
//  AtlasDate.swift
//  Atlas
//
//  Created by Francesco on 15/05/26.
//

import Foundation

enum AtlasDate {
    private static let gregorianCalendar = Calendar(identifier: .gregorian)
    private static let posixLocale = Locale(identifier: "en_US_POSIX")
    
    private static let isoDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = gregorianCalendar
        formatter.locale = posixLocale
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
    
    private static let slashDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = gregorianCalendar
        formatter.locale = posixLocale
        formatter.timeZone = .current
        formatter.dateFormat = "dd/MM/yyyy"
        return formatter
    }()
    
    private static let isoDayTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = gregorianCalendar
        formatter.locale = posixLocale
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter
    }()
    
    private static let isoDayTimeSecondsFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = gregorianCalendar
        formatter.locale = posixLocale
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()
    
    private static let slashDayTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = gregorianCalendar
        formatter.locale = posixLocale
        formatter.timeZone = .current
        formatter.dateFormat = "dd/MM/yyyy HH:mm"
        return formatter
    }()
    
    private static let slashDayTimeSecondsFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = gregorianCalendar
        formatter.locale = posixLocale
        formatter.timeZone = .current
        formatter.dateFormat = "dd/MM/yyyy HH:mm:ss"
        return formatter
    }()
    
    private static let looseDayTimeFormatters: [DateFormatter] = [
        "yyyy-MM-dd H:mm",
        "yyyy-MM-dd H:mm:ss",
        "dd/MM/yyyy H:mm",
        "dd/MM/yyyy H:mm:ss",
    ].map { format in
        let formatter = DateFormatter()
        formatter.calendar = gregorianCalendar
        formatter.locale = posixLocale
        formatter.timeZone = .current
        formatter.dateFormat = format
        return formatter
    }
    
    private static let isoDayTimeFractionFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = gregorianCalendar
        formatter.locale = posixLocale
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return formatter
    }()
    
    private static let italianLongDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = gregorianCalendar
        formatter.locale = Locale(identifier: "it_IT")
        formatter.timeZone = .current
        formatter.dateFormat = "EEEE, d MMMM"
        return formatter
    }()
    
    private static let shortDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = gregorianCalendar
        formatter.locale = Locale(identifier: "it_IT")
        formatter.timeZone = .current
        formatter.dateFormat = "dd/MM/yyyy"
        return formatter
    }()
    
    private static let iso8601Formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = .current
        return formatter
    }()
    
    private static let iso8601FractionalFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = .current
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
    
    static func parseISODate(_ value: String) -> Date? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        
        return isoDayFormatter.date(from: trimmed)
        ?? isoDayTimeFormatter.date(from: trimmed)
        ?? isoDayTimeSecondsFormatter.date(from: trimmed)
        ?? isoDayTimeFractionFormatter.date(from: trimmed)
        ?? iso8601Formatter.date(from: trimmed)
        ?? iso8601FractionalFormatter.date(from: trimmed)
    }
    
    static func parseSchoolDate(_ value: String) -> Date? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        
        return parseISODate(trimmed)
        ?? slashDayFormatter.date(from: trimmed)
        ?? slashDayTimeFormatter.date(from: trimmed)
        ?? slashDayTimeSecondsFormatter.date(from: trimmed)
    }
    
    static func parseSchoolDateTime(day: String, time: String) -> Date? {
        let dayPart = day.trimmingCharacters(in: .whitespacesAndNewlines)
        let timePart = time.trimmingCharacters(in: .whitespacesAndNewlines)
        
        guard !dayPart.isEmpty else { return nil }
        guard !timePart.isEmpty else { return parseSchoolDate(dayPart) }
        
        let dateTime = "\(dayPart) \(timePart)"
        
        if let date = isoDayTimeFormatter.date(from: dateTime)
            ?? isoDayTimeSecondsFormatter.date(from: dateTime)
            ?? slashDayTimeFormatter.date(from: dateTime)
            ?? slashDayTimeSecondsFormatter.date(from: dateTime) {
            return date
        }
        
        for formatter in looseDayTimeFormatters {
            if let date = formatter.date(from: dateTime) {
                return date
            }
        }
        
        return parseSchoolDate(dayPart)
    }
    
    static func dayKey(from date: Date) -> String {
        isoDayFormatter.string(from: date)
    }
    
    static func dayKey(from value: String) -> String {
        guard let date = parseSchoolDate(value) else { return String(value.prefix(10)) }
        return dayKey(from: date)
    }
    
    static func italianLongDay(from value: String) -> String {
        guard let date = parseSchoolDate(value) else { return String(value.prefix(10)) }
        let text = italianLongDayFormatter.string(from: date)
        return text.prefix(1).uppercased() + text.dropFirst()
    }
    
    static func shortDate(from value: String) -> String {
        guard let date = parseSchoolDate(value) else { return String(value.prefix(10)) }
        return shortDayFormatter.string(from: date)
    }
}
