import Foundation
import SwiftUI

// MARK: - Темы и оформление

enum AppTheme: String, CaseIterable, Identifiable, Codable {
    case telegramDark = "Тёмная"
    case telegramDay = "Светлая"
    case amoledMidnight = "Полночь"
    case trollNeon = "Неоновый тролль"
    case emerald = "Изумрудная"

    var id: String { rawValue }

    var isDark: Bool {
        self != .telegramDay
    }

    var backgroundColor: Color {
        switch self {
        case .telegramDark: return Color(red: 0.08, green: 0.11, blue: 0.15)
        case .telegramDay: return Color(red: 0.95, green: 0.96, blue: 0.98)
        case .amoledMidnight: return Color.black
        case .trollNeon: return Color(red: 0.06, green: 0.05, blue: 0.14)
        case .emerald: return Color(red: 0.05, green: 0.12, blue: 0.10)
        }
    }

    var secondaryBackgroundColor: Color {
        switch self {
        case .telegramDark: return Color(red: 0.13, green: 0.17, blue: 0.22)
        case .telegramDay: return Color.white
        case .amoledMidnight: return Color(red: 0.08, green: 0.08, blue: 0.09)
        case .trollNeon: return Color(red: 0.12, green: 0.09, blue: 0.24)
        case .emerald: return Color(red: 0.09, green: 0.20, blue: 0.17)
        }
    }

    var incomingBubbleColor: Color {
        switch self {
        case .telegramDark: return Color(red: 0.16, green: 0.21, blue: 0.27)
        case .telegramDay: return Color(red: 0.90, green: 0.92, blue: 0.95)
        case .amoledMidnight: return Color(red: 0.13, green: 0.13, blue: 0.15)
        case .trollNeon: return Color(red: 0.18, green: 0.13, blue: 0.34)
        case .emerald: return Color(red: 0.13, green: 0.27, blue: 0.22)
        }
    }

    var primaryTextColor: Color {
        isDark ? Color.white : Color(red: 0.08, green: 0.09, blue: 0.12)
    }

    var secondaryTextColor: Color {
        isDark ? Color(white: 0.66) : Color(white: 0.42)
    }
}

enum AccentChoice: String, CaseIterable, Identifiable, Codable {
    case telegramBlue = "Синий TG"
    case violet = "Фиолетовый"
    case emerald = "Изумрудный"
    case tangerine = "Оранжевый"
    case pink = "Неоновый розовый"

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .telegramBlue: return Color(red: 0.16, green: 0.56, blue: 0.95)
        case .violet: return Color(red: 0.52, green: 0.36, blue: 0.96)
        case .emerald: return Color(red: 0.12, green: 0.72, blue: 0.50)
        case .tangerine: return Color(red: 0.96, green: 0.50, blue: 0.16)
        case .pink: return Color(red: 0.92, green: 0.25, blue: 0.62)
        }
    }
}

enum ChatWallpaperStyle: String, CaseIterable, Identifiable, Codable {
    case gradient = "Градиент"
    case grid = "Сетка"
    case solid = "Сплошной"

    var id: String { rawValue }
}

enum MessageFontSize: String, CaseIterable, Identifiable, Codable {
    case compact = "Мелкий"
    case regular = "Обычный"
    case large = "Крупный"

    var id: String { rawValue }

    var pointSize: CGFloat {
        switch self {
        case .compact: return 14
        case .regular: return 16
        case .large: return 19
        }
    }
}

enum ChatFolder: String, CaseIterable, Identifiable {
    case all = "Все"
    case direct = "Личные"
    case channels = "Каналы и чаты"
    case unread = "Непрочитанные"
    case saved = "Избранное"

    var id: String { rawValue }
}

// MARK: - Профиль, контакты и сообщения

struct UserProfile: Codable, Equatable {
    var displayName: String
    var username: String
    var bio: String
    var avatarSymbol: String
    var avatarColors: [Double]
    var statusNote: String
    var isOnline: Bool
    var isLoggedIn: Bool

    var normalizedUsername: String {
        let cleaned = username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let withoutAt = cleaned.hasPrefix("@") ? String(cleaned.dropFirst()) : cleaned
        return withoutAt.isEmpty ? "troll_user" : withoutAt
    }

    var displayUsername: String {
        "@\(normalizedUsername)"
    }

    var avatarGradient: LinearGradient {
        let c1 = Color(hue: avatarColors.indices.contains(0) ? avatarColors[0] : 0.58, saturation: 0.72, brightness: 0.88)
        let c2 = Color(hue: avatarColors.indices.contains(1) ? avatarColors[1] : 0.72, saturation: 0.78, brightness: 0.76)
        return LinearGradient(colors: [c1, c2], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

struct ChatContact: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var username: String
    var bio: String
    var avatarSymbol: String
    var hue: Double
    var isOnline: Bool
    var lastSeenText: String
    var isChannel: Bool

    var formattedUsername: String {
        let clean = username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let body = clean.hasPrefix("@") ? String(clean.dropFirst()) : clean
        return "@\(body)"
    }
}

struct ChatMessage: Identifiable, Codable, Equatable {
    let id: UUID
    let senderName: String
    let senderUsername: String
    let text: String
    let timestamp: Date
    let isOutgoing: Bool
    var isRead: Bool
    var reactions: [String: Int]
    var replySnippet: String?

    var formattedTime: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: timestamp)
    }
}

struct ChatThread: Identifiable, Codable, Equatable {
    let id: UUID
    var contact: ChatContact
    var messages: [ChatMessage]
    var unreadCount: Int
    var isPinned: Bool
    var isMuted: Bool
    var isArchived: Bool
    var isSavedMessages: Bool
    var pinnedMessageText: String?

    var lastMessagePreview: String {
        if let last = messages.last {
            return last.isOutgoing ? "Вы: \(last.text)" : last.text
        }
        return "Нажмите, чтобы начать переписку"
    }

    var lastActivityDate: Date {
        messages.last?.timestamp ?? Date()
    }
}

enum CallDirection: String, Codable {
    case outgoing = "Исходящий"
    case incoming = "Входящий"
    case missed = "Пропущенный"
}

struct CallRecord: Identifiable, Codable, Equatable {
    let id: UUID
    let contact: ChatContact
    let direction: CallDirection
    let isVideo: Bool
    let timestamp: Date
    let durationSeconds: Int

    var formattedDuration: String {
        guard durationSeconds > 0 else { return direction == .missed ? "Не ответил" : "0:00" }
        let m = durationSeconds / 60
        let s = durationSeconds % 60
        return String(format: "%d:%02d", m, s)
    }

    var formattedDate: String {
        let f = DateFormatter()
        f.dateStyle = .short
        f.timeStyle = .short
        return f.string(from: timestamp)
    }
}

struct AppSettings: Codable, Equatable {
    var theme: AppTheme = .telegramDark
    var accent: AccentChoice = .telegramBlue
    var wallpaperStyle: ChatWallpaperStyle = .gradient
    var fontSize: MessageFontSize = .regular
    var showAvatarsInChat: Bool = true
    var compactChatList: Bool = false
    var soundEnabled: Bool = true
    var hapticEnabled: Bool = true
    var messagePreviewEnabled: Bool = true
    var autoReconnectWebSocket: Bool = true
    var dataSaverMode: Bool = false
    var trollModeEnabled: Bool = true
    var hideOnlineStatus: Bool = false
    var backendURL: String = "wss://trollsgram.onrender.com"
}
