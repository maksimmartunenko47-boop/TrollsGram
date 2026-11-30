import Foundation
import SwiftUI

enum TGThemeStyle: String, CaseIterable, Identifiable, Codable {
    case dark = "Тёмная"
    case nightBlue = "Тёмно-синяя"
    case light = "Светлая"

    var id: String { rawValue }

    var isDark: Bool {
        self != .light
    }

    var bg: Color {
        switch self {
        case .dark: return Color(red: 0.06, green: 0.06, blue: 0.07)
        case .nightBlue: return Color(red: 0.09, green: 0.13, blue: 0.18)
        case .light: return Color(red: 0.94, green: 0.95, blue: 0.96)
        }
    }

    var surface: Color {
        switch self {
        case .dark: return Color(red: 0.11, green: 0.11, blue: 0.12)
        case .nightBlue: return Color(red: 0.13, green: 0.19, blue: 0.26)
        case .light: return Color.white
        }
    }

    var incomingBubble: Color {
        switch self {
        case .dark: return Color(red: 0.15, green: 0.15, blue: 0.17)
        case .nightBlue: return Color(red: 0.17, green: 0.24, blue: 0.32)
        case .light: return Color.white
        }
    }

    var textPrimary: Color {
        isDark ? .white : Color(red: 0.07, green: 0.08, blue: 0.09)
    }

    var textSecondary: Color {
        isDark ? Color(white: 0.58) : Color(white: 0.45)
    }

    var divider: Color {
        isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.08)
    }
}

enum TGAccent: String, CaseIterable, Identifiable, Codable {
    case sky = "Небесный"
    case violet = "Фиолетовый"
    case mint = "Мятный"
    case amber = "Янтарный"

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .sky: return Color(red: 0.20, green: 0.56, blue: 0.94)
        case .violet: return Color(red: 0.48, green: 0.36, blue: 0.95)
        case .mint: return Color(red: 0.16, green: 0.72, blue: 0.56)
        case .amber: return Color(red: 0.92, green: 0.56, blue: 0.16)
        }
    }
}

enum TGBubbleRadius: String, CaseIterable, Identifiable, Codable {
    case tgClassic = "Классический"
    case soft = "Мягкий"

    var id: String { rawValue }

    var value: CGFloat {
        switch self {
        case .tgClassic: return 16
        case .soft: return 22
        }
    }
}

struct TGAccount: Codable, Equatable {
    var name: String
    var surname: String
    var username: String
    var bio: String
    var phoneOrTag: String
    var avatarSymbol: String
    var avatarHue: Double

    var fullName: String {
        let combined = "\(name) \(surname)".trimmingCharacters(in: .whitespacesAndNewlines)
        return combined.isEmpty ? "Пользователь" : combined
    }

    var cleanHandle: String {
        let raw = username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let stripped = raw.hasPrefix("@") ? String(raw.dropFirst()) : raw
        let filtered = stripped.filter { $0.isLetter || $0.isNumber || $0 == "_" }
        return filtered.isEmpty ? "trollsgram_user" : String(filtered)
    }

    var handleWithAt: String {
        "@\(cleanHandle)"
    }
}

struct TGPeer: Identifiable, Codable, Equatable {
    let id: UUID
    var title: String
    var username: String
    var bio: String
    var avatarSymbol: String
    var hue: Double
    var isOnline: Bool

    var handleWithAt: String {
        let raw = username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let stripped = raw.hasPrefix("@") ? String(raw.dropFirst()) : raw
        return "@\(stripped)"
    }
}

struct TGMessage: Identifiable, Codable, Equatable {
    let id: UUID
    let senderHandle: String
    let senderName: String
    let text: String
    let date: Date
    let isOutgoing: Bool
    var isDelivered: Bool

    var timeLabel: String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }
}

struct TGChat: Identifiable, Codable, Equatable {
    let id: UUID
    var peer: TGPeer
    var messages: [TGMessage]
    var unread: Int
    var isPinned: Bool
    var isMuted: Bool

    var previewText: String {
        guard let last = messages.last else { return "Нет сообщений" }
        return last.isOutgoing ? "Вы: \(last.text)" : last.text
    }

    var lastDate: Date {
        messages.last?.date ?? Date.distantPast
    }
}

struct TGCallEntry: Identifiable, Codable, Equatable {
    let id: UUID
    let peer: TGPeer
    let isOutgoing: Bool
    let isVideo: Bool
    let date: Date
    let durationSec: Int

    var durationText: String {
        if durationSec <= 0 { return isOutgoing ? "Отменён" : "Пропущенный" }
        return String(format: "%d:%02d", durationSec / 60, durationSec % 60)
    }
}

struct TGSettings: Codable, Equatable {
    var theme: TGThemeStyle = .dark
    var accent: TGAccent = .sky
    var bubbleRadius: TGBubbleRadius = .tgClassic
    var fontSize: Double = 16
    var showChatAvatars: Bool = true
    var sendOnEnter: Bool = true
    var autoReconnect: Bool = true
    var showOnlineStatus: Bool = true
    var compactRows: Bool = false
    var serverURL: String = "wss://trollsgram.onrender.com"
}
