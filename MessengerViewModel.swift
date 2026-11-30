import Foundation
import SwiftUI
import Combine

@MainActor
final class MessengerViewModel: ObservableObject {
    @Published var profile: UserProfile
    @Published var settings: AppSettings
    @Published var threads: [ChatThread]
    @Published var knownContacts: [ChatContact]
    @Published var callHistory: [CallRecord]

    @Published var selectedFolder: ChatFolder = .all
    @Published var searchQuery: String = ""
    @Published var usernameLookupInput: String = ""
    @Published var lookupStatusMessage: String?
    @Published var toastMessage: String?

    // Состояние активного звонка
    @Published var activeCallContact: ChatContact?
    @Published var activeCallIsVideo: Bool = false
    @Published var activeCallSeconds: Int = 0
    @Published var isCallMuted: Bool = false
    @Published var isCallSpeaker: Bool = true
    @Published var isCallCameraOn: Bool = false
    @Published var typingUsernames: Set<String> = []

    let transport = ChatTransportService()

    private var callTimerTask: Task<Void, Never>?
    private var cancellables = Set<AnyCancellable>()

    private let profileKey = "trollsgram_profile_v1"
    private let settingsKey = "trollsgram_settings_v1"
    private let threadsKey = "trollsgram_threads_v1"
    private let callsKey = "trollsgram_calls_v1"

    let availableAvatars = [
        "face.smiling.inverse", "bolt.fill", "flame.fill", "crown.fill",
        "sparkles", "gamecontroller.fill", "headphones", "paperplane.fill",
        "moon.stars.fill", "alien.fill", "hare.fill", "pawprint.fill"
    ]

    let quickPhrases = [
        "Го в чат по @username!",
        "Зайду через пару минут",
        "Проверил билд TrollsGram — огонь 🔥",
        "Набираю звонок...",
        "Тролль-режим активирован 😈"
    ]

    init() {
        if let data = UserDefaults.standard.data(forKey: profileKey),
           let saved = try? JSONDecoder().decode(UserProfile.self, from: data) {
            self.profile = saved
        } else {
            self.profile = UserProfile(
                displayName: "Максим",
                username: "@maksim_troll",
                bio: "Собираю TrollsGram без Mac и Xcode • Люблю кастомные темы и фичи",
                avatarSymbol: "bolt.fill",
                avatarColors: [0.56, 0.76],
                statusNote: "В сети • Собираю .ipa",
                isOnline: true,
                isLoggedIn: true
            )
        }

        if let data = UserDefaults.standard.data(forKey: settingsKey),
           let saved = try? JSONDecoder().decode(AppSettings.self, from: data) {
            self.settings = saved
        } else {
            self.settings = AppSettings()
        }

        let seedContacts: [ChatContact] = [
            ChatContact(
                id: UUID(),
                name: "Артём",
                username: "@artem_dev",
                bio: "Поставил юзернейм — пиши в любое время! Тестим звонки и веб-сокеты.",
                avatarSymbol: "gamecontroller.fill",
                hue: 0.62,
                isOnline: true,
                lastSeenText: "в сети",
                isChannel: false
            ),
            ChatContact(
                id: UUID(),
                name: "TrollsGram Changelog",
                username: "@trollsgram_news",
                bio: "Официальный канал обновлений, тем и новых фишек клиента.",
                avatarSymbol: "megaphone.fill",
                hue: 0.45,
                isOnline: true,
                lastSeenText: "канал",
                isChannel: true
            ),
            ChatContact(
                id: UUID(),
                name: "Лиза",
                username: "@liza_ui",
                bio: "Дизайн, градиенты, тёмные темы и идеальные карточки.",
                avatarSymbol: "sparkles",
                hue: 0.88,
                isOnline: false,
                lastSeenText: "была 12 мин назад",
                isChannel: false
            ),
            ChatContact(
                id: UUID(),
                name: "Денис",
                username: "@denis_net",
                bio: "Слежу за бэкендом wss://trollsgram.onrender.com и пингами.",
                avatarSymbol: "headphones",
                hue: 0.12,
                isOnline: true,
                lastSeenText: "в сети",
                isChannel: false
            )
        ]
        self.knownContacts = seedContacts

        if let data = UserDefaults.standard.data(forKey: threadsKey),
           let saved = try? JSONDecoder().decode([ChatThread].self, from: data),
           !saved.isEmpty {
            self.threads = saved
        } else {
            let savedMeContact = ChatContact(
                id: UUID(),
                name: "Избранное",
                username: self.profile.displayUsername,
                bio: "Личные заметки, ссылки и важные сообщения",
                avatarSymbol: "bookmark.fill",
                hue: 0.55,
                isOnline: true,
                lastSeenText: "облако",
                isChannel: false
            )
            let now = Date()
            self.threads = [
                ChatThread(
                    id: UUID(),
                    contact: savedMeContact,
                    messages: [
                        ChatMessage(id: UUID(), senderName: "Максим", senderUsername: self.profile.displayUsername, text: "Здесь хранятся заметки и быстрые ссылки.", timestamp: now.addingTimeInterval(-3600), isOutgoing: true, isRead: true, reactions: ["🔥": 1], replySnippet: nil)
                    ],
                    unreadCount: 0,
                    isPinned: true,
                    isMuted: false,
                    isArchived: false,
                    isSavedMessages: true,
                    pinnedMessageText: "Личное пространство для заметок"
                ),
                ChatThread(
                    id: UUID(),
                    contact: seedContacts[0],
                    messages: [
                        ChatMessage(id: UUID(), senderName: "Артём", senderUsername: "@artem_dev", text: "Привет! Я поставил юз @artem_dev — напиши мне и проверь звонок.", timestamp: now.addingTimeInterval(-1800), isOutgoing: false, isRead: true, reactions: ["👍": 1], replySnippet: nil),
                        ChatMessage(id: UUID(), senderName: "Максим", senderUsername: self.profile.displayUsername, text: "Вижу тебя! Сейчас протестирую темы, реакции и звонок.", timestamp: now.addingTimeInterval(-1200), isOutgoing: true, isRead: true, reactions: [:], replySnippet: nil)
                    ],
                    unreadCount: 1,
                    isPinned: true,
                    isMuted: false,
                    isArchived: false,
                    isSavedMessages: false,
                    pinnedMessageText: "Договорились потестить звонки и @username"
                ),
                ChatThread(
                    id: UUID(),
                    contact: seedContacts[1],
                    messages: [
                        ChatMessage(id: UUID(), senderName: "TrollsGram Changelog", senderUsername: "@trollsgram_news", text: "Добавлены 5 тем оформления, папки чатов, поиск по @username и экран звонков.", timestamp: now.addingTimeInterval(-7200), isOutgoing: false, isRead: false, reactions: ["🎉": 3], replySnippet: nil)
                    ],
                    unreadCount: 2,
                    isPinned: false,
                    isMuted: false,
                    isArchived: false,
                    isSavedMessages: false,
                    pinnedMessageText: nil
                ),
                ChatThread(
                    id: UUID(),
                    contact: seedContacts[2],
                    messages: [
                        ChatMessage(id: UUID(), senderName: "Лиза", senderUsername: "@liza_ui", text: "Попробуй тему «Неоновый тролль» или «Полночь» в настройках!", timestamp: now.addingTimeInterval(-5400), isOutgoing: false, isRead: false, reactions: [:], replySnippet: nil)
                    ],
                    unreadCount: 1,
                    isPinned: false,
                    isMuted: false,
                    isArchived: false,
                    isSavedMessages: false,
                    pinnedMessageText: nil
                ),
                ChatThread(
                    id: UUID(),
                    contact: seedContacts[3],
                    messages: [
                        ChatMessage(id: UUID(), senderName: "Денис", senderUsername: "@denis_net", text: "Сокет на Render настроен, при обрыве связи клиент мягко уходит в локальный режим.", timestamp: now.addingTimeInterval(-900), isOutgoing: false, isRead: true, reactions: [:], replySnippet: nil)
                    ],
                    unreadCount: 0,
                    isPinned: false,
                    isMuted: true,
                    isArchived: false,
                    isSavedMessages: false,
                    pinnedMessageText: nil
                )
            ]
        }

        if let data = UserDefaults.standard.data(forKey: callsKey),
           let saved = try? JSONDecoder().decode([CallRecord].self, from: data),
           !saved.isEmpty {
            self.callHistory = saved
        } else {
            let now = Date()
            self.callHistory = [
                CallRecord(id: UUID(), contact: seedContacts[0], direction: .outgoing, isVideo: false, timestamp: now.addingTimeInterval(-2400), durationSeconds: 148),
                CallRecord(id: UUID(), contact: seedContacts[2], direction: .incoming, isVideo: true, timestamp: now.addingTimeInterval(-8600), durationSeconds: 312),
                CallRecord(id: UUID(), contact: seedContacts[3], direction: .missed, isVideo: false, timestamp: now.addingTimeInterval(-14400), durationSeconds: 0)
            ]
        }

        bindTransport()
        transport.configure(endpoint: settings.backendURL, autoReconnect: settings.autoReconnectWebSocket)
        if !settings.dataSaverMode {
            transport.connect()
        }
    }

    private func bindTransport() {
        transport.onMessageReceived = { [weak self] payload in
            guard let self else { return }
            guard let text = payload.text, !text.isEmpty else { return }
            let uname = self.normalizeHandle(payload.username ?? payload.sender ?? "guest")
            let senderTitle = payload.sender ?? "@\(uname)"
            self.appendIncomingMessage(text: text, fromUsername: "@\(uname)", senderName: senderTitle)
        }

        transport.onTypingReceived = { [weak self] uname in
            guard let self else { return }
            let clean = self.normalizeHandle(uname)
            self.typingUsernames.insert(clean)
            Task {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                self.typingUsernames.remove(clean)
            }
        }
    }

    var filteredThreads: [ChatThread] {
        threads
            .filter { thread in
                if !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    let q = searchQuery.lowercased()
                    let matchName = thread.contact.name.lowercased().contains(q)
                    let matchUser = thread.contact.formattedUsername.lowercased().contains(q)
                    let matchMsg = thread.messages.contains { $0.text.lowercased().contains(q) }
                    if !(matchName || matchUser || matchMsg) { return false }
                }
                if thread.isArchived && selectedFolder != .all { return false }
                switch selectedFolder {
                case .all: return !thread.isArchived
                case .direct: return !thread.contact.isChannel && !thread.isSavedMessages && !thread.isArchived
                case .channels: return thread.contact.isChannel && !thread.isArchived
                case .unread: return thread.unreadCount > 0 && !thread.isArchived
                case .saved: return thread.isSavedMessages
                }
            }
            .sorted { lhs, rhs in
                if lhs.isPinned != rhs.isPinned { return lhs.isPinned && !rhs.isPinned }
                return lhs.lastActivityDate > rhs.lastActivityDate
            }
    }

    func normalizeHandle(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let stripped = trimmed.hasPrefix("@") ? String(trimmed.dropFirst()) : trimmed
        let allowed = stripped.filter { $0.isLetter || $0.isNumber || $0 == "_" }
        return allowed.isEmpty ? "friend_user" : String(allowed)
    }

    // MARK: - Поиск и старт чата по @username

    @discardableResult
    func startChatByUsername(_ rawUsername: String, customName: String? = nil, customBio: String? = nil) -> ChatThread {
        let clean = normalizeHandle(rawUsername)
        let handle = "@\(clean)"

        if let existingIndex = threads.firstIndex(where: { normalizeHandle($0.contact.username) == clean }) {
            markThreadAsRead(threads[existingIndex].id)
            lookupStatusMessage = "Открыт существующий чат с \(handle)"
            showToast("Чат с \(handle) открыт")
            return threads[existingIndex]
        }

        let matchedContact = knownContacts.first { normalizeHandle($0.username) == clean }
        let contact = matchedContact ?? ChatContact(
            id: UUID(),
            name: (customName?.isEmpty == false ? customName! : clean.capitalized),
            username: handle,
            bio: (customBio?.isEmpty == false ? customBio! : "Пользователь \(handle) в TrollsGram"),
            avatarSymbol: availableAvatars[abs(clean.hashValue) % availableAvatars.count],
            hue: Double(abs(clean.hashValue) % 100) / 100.0,
            isOnline: true,
            lastSeenText: "в сети",
            isChannel: false
        )

        if matchedContact == nil {
            knownContacts.append(contact)
        }

        let newThread = ChatThread(
            id: UUID(),
            contact: contact,
            messages: [
                ChatMessage(
                    id: UUID(),
                    senderName: "Система",
                    senderUsername: "@system",
                    text: "Чат с \(handle) создан. Напишите первое сообщение!",
                    timestamp: Date(),
                    isOutgoing: false,
                    isRead: true,
                    reactions: [:],
                    replySnippet: nil
                )
            ],
            unreadCount: 0,
            isPinned: false,
            isMuted: false,
            isArchived: false,
            isSavedMessages: false,
            pinnedMessageText: nil
        )

        threads.insert(newThread, at: 0)
        lookupStatusMessage = "Создан чат с \(handle)"
        showToast("Добавлен пользователь \(handle)")
        saveAll()
        return newThread
    }

    // MARK: - Сообщения и реакции

    func sendMessage(text: String, toThreadID: UUID, replyTo: String? = nil) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let idx = threads.firstIndex(where: { $0.id == toThreadID }) else { return }

        let msg = ChatMessage(
            id: UUID(),
            senderName: profile.displayName,
            senderUsername: profile.displayUsername,
            text: trimmed,
            timestamp: Date(),
            isOutgoing: true,
            isRead: true,
            reactions: [:],
            replySnippet: replyTo
        )
        threads[idx].messages.append(msg)

        let targetThread = threads[idx]
        if !targetThread.isSavedMessages {
            transport.sendChatMessage(
                text: trimmed,
                toUsername: targetThread.contact.formattedUsername,
                fromUsername: profile.displayUsername,
                senderName: profile.displayName
            )

            // Мягкий локальный отклик собеседника, если сеть в фолбэке или включён тролль-режим
            if transport.connectionState != .connected || settings.trollModeEnabled {
                let contact = targetThread.contact
                Task {
                    try? await Task.sleep(nanoseconds: 1_100_000_000)
                    let replyText: String
                    if self.settings.trollModeEnabled && trimmed.lowercased().contains("тролл") {
                        replyText = "Тролль-ответ принят от \(contact.formattedUsername) 😈"
                    } else {
                        replyText = "Принято от \(self.profile.displayUsername): «\(trimmed)»"
                    }
                    self.appendIncomingMessage(text: replyText, fromUsername: contact.formattedUsername, senderName: contact.name)
                }
            }
        }
        saveAll()
    }

    func appendIncomingMessage(text: String, fromUsername: String, senderName: String) {
        let clean = normalizeHandle(fromUsername)
        if let idx = threads.firstIndex(where: { normalizeHandle($0.contact.username) == clean }) {
            let incoming = ChatMessage(
                id: UUID(),
                senderName: senderName,
                senderUsername: "@\(clean)",
                text: text,
                timestamp: Date(),
                isOutgoing: false,
                isRead: false,
                reactions: [:],
                replySnippet: nil
            )
            threads[idx].messages.append(incoming)
            if !threads[idx].isMuted {
                threads[idx].unreadCount += 1
            }
            saveAll()
        }
    }

    func toggleReaction(emoji: String, messageID: UUID, threadID: UUID) {
        guard let tIdx = threads.firstIndex(where: { $0.id == threadID }),
              let mIdx = threads[tIdx].messages.firstIndex(where: { $0.id == messageID }) else { return }
        let current = threads[tIdx].messages[mIdx].reactions[emoji] ?? 0
        if current > 0 {
            threads[tIdx].messages[mIdx].reactions.removeValue(forKey: emoji)
        } else {
            threads[tIdx].messages[mIdx].reactions[emoji] = 1
        }
        saveAll()
    }

    func deleteMessage(messageID: UUID, threadID: UUID) {
        guard let tIdx = threads.firstIndex(where: { $0.id == threadID }) else { return }
        threads[tIdx].messages.removeAll { $0.id == messageID }
        saveAll()
    }

    func togglePinThread(_ threadID: UUID) {
        guard let idx = threads.firstIndex(where: { $0.id == threadID }) else { return }
        threads[idx].isPinned.toggle()
        saveAll()
    }

    func toggleMuteThread(_ threadID: UUID) {
        guard let idx = threads.firstIndex(where: { $0.id == threadID }) else { return }
        threads[idx].isMuted.toggle()
        saveAll()
    }

    func toggleArchiveThread(_ threadID: UUID) {
        guard let idx = threads.firstIndex(where: { $0.id == threadID }) else { return }
        threads[idx].isArchived.toggle()
        saveAll()
    }

    func clearThreadHistory(_ threadID: UUID) {
        guard let idx = threads.firstIndex(where: { $0.id == threadID }) else { return }
        threads[idx].messages.removeAll()
        saveAll()
    }

    func markThreadAsRead(_ threadID: UUID) {
        guard let idx = threads.firstIndex(where: { $0.id == threadID }) else { return }
        threads[idx].unreadCount = 0
        saveAll()
    }

    func notifyTyping(toUsername: String) {
        transport.sendTypingIndicator(toUsername: toUsername, fromUsername: profile.displayUsername)
    }

    // MARK: - Звонки

    func startCall(to contact: ChatContact, isVideo: Bool) {
        activeCallContact = contact
        activeCallIsVideo = isVideo
        activeCallSeconds = 0
        isCallMuted = false
        isCallSpeaker = true
        isCallCameraOn = isVideo

        transport.sendCallSignal(
            action: "start",
            targetUsername: contact.formattedUsername,
            isVideo: isVideo,
            fromUsername: profile.displayUsername
        )

        callTimerTask?.cancel()
        callTimerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard let self, !Task.isCancelled, self.activeCallContact != nil else { break }
                self.activeCallSeconds += 1
            }
        }
    }

    func endCall() {
        callTimerTask?.cancel()
        callTimerTask = nil

        if let contact = activeCallContact {
            transport.sendCallSignal(
                action: "end",
                targetUsername: contact.formattedUsername,
                isVideo: activeCallIsVideo,
                fromUsername: profile.displayUsername
            )
            let record = CallRecord(
                id: UUID(),
                contact: contact,
                direction: .outgoing,
                isVideo: activeCallIsVideo,
                timestamp: Date(),
                durationSeconds: activeCallSeconds
            )
            callHistory.insert(record, at: 0)
            saveAll()
        }

        activeCallContact = nil
        activeCallSeconds = 0
        isCallMuted = false
        isCallCameraOn = false
    }

    // MARK: - Профиль, генератор юза и настройки

    func randomizeUsernameAndBio() {
        let prefixes = ["troll", "hyper", "ultra", "cyber", "night", "fast", "swift"]
        let suffixes = ["gram", "fox", "wave", "node", "pro", "vibe", "spark"]
        let p = prefixes.randomElement() ?? "troll"
        let s = suffixes.randomElement() ?? "gram"
        let num = Int.random(in: 10...999)
        profile.username = "@\(p)_\(s)_\(num)"
        profile.bio = "Новый юзернейм \(profile.displayUsername) • Пиши в TrollsGram"
        saveAll()
        showToast("Сгенерирован \(profile.displayUsername)")
    }

    func signInAccount(name: String, username: String, bio: String) {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        profile.displayName = cleanName.isEmpty ? "Пользователь" : cleanName
        profile.username = "@\(normalizeHandle(username))"
        profile.bio = bio
        profile.isLoggedIn = true
        profile.isOnline = true
        saveAll()
        showToast("Вход выполнен как \(profile.displayUsername)")
    }

    func signOutAccount() {
        profile.isLoggedIn = false
        saveAll()
        showToast("Выход из аккаунта выполнен")
    }

    func applySettingsChanges() {
        transport.configure(endpoint: settings.backendURL, autoReconnect: settings.autoReconnectWebSocket)
        if settings.dataSaverMode {
            transport.disconnect()
        } else {
            transport.connect()
        }
        saveAll()
    }

    func resetAppearanceToDefault() {
        settings.theme = .telegramDark
        settings.accent = .telegramBlue
        settings.wallpaperStyle = .gradient
        settings.fontSize = .regular
        settings.showAvatarsInChat = true
        settings.compactChatList = false
        saveAll()
        showToast("Оформление сброшено")
    }

    func showToast(_ text: String) {
        toastMessage = text
        Task {
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if self.toastMessage == text {
                self.toastMessage = nil
            }
        }
    }

    func saveAll() {
        if let d = try? JSONEncoder().encode(profile) {
            UserDefaults.standard.set(d, forKey: profileKey)
        }
        if let d = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(d, forKey: settingsKey)
        }
        if let d = try? JSONEncoder().encode(threads) {
            UserDefaults.standard.set(d, forKey: threadsKey)
        }
        if let d = try? JSONEncoder().encode(callHistory) {
            UserDefaults.standard.set(d, forKey: callsKey)
        }
    }
}
