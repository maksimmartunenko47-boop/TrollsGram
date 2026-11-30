import Foundation
import Combine

@MainActor
final class MessengerViewModel: ObservableObject {
    @Published var currentUser: TGUser
    @Published var chats: [TGChat] = []
    @Published var messagesByChat: [String: [TGMessage]] = [:]
    @Published var draftText: String = ""
    @Published var statusBanner: String?

    private let transport: ChatTransportProtocol
    private let userDefaults = UserDefaults.standard

    private let userKey = "trollgram.currentUser.v1"
    private let messagesKey = "trollgram.messages.v1"

    init(transport: ChatTransportProtocol = DemoChatTransport()) {
        self.transport = transport

        if let data = userDefaults.data(forKey: userKey),
           let savedUser = try? JSONDecoder().decode(TGUser.self, from: data) {
            self.currentUser = savedUser
        } else {
            self.currentUser = TGUser(username: "Макс_14")
        }

        setupDefaultChats()
        loadSavedMessages()

        transport.connect(user: currentUser) { [weak self] incoming in
            Task { @MainActor in
                self?.handleIncomingMessage(incoming)
            }
        }
    }

    deinit {
        transport.disconnect()
    }

    func updateUsername(_ newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        currentUser.username = trimmed
        saveUser()
        statusBanner = "Ник обновлён: \(trimmed)"
    }

    func sendMessage(in chatId: String) {
        let trimmed = draftText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let outgoing = TGMessage(
            chatId: chatId,
            senderId: currentUser.id,
            senderName: currentUser.username,
            text: trimmed,
            timestamp: Date(),
            deliveryState: .sending
        )

        draftText = ""
        appendMessage(outgoing)

        transport.sendMessage(outgoing) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let updated):
                self.updateMessageState(updated)
            case .failure:
                var failed = outgoing
                failed.deliveryState = .failed
                self.updateMessageState(failed)
                self.statusBanner = "Не удалось отправить — проверь сеть"
            }
        }
    }

    func toggleReaction(messageId: String, in chatId: String, emoji: String = "🔥") {
        guard var list = messagesByChat[chatId],
              let idx = list.firstIndex(where: { $0.id == messageId }) else { return }

        if list[idx].reaction == emoji {
            list[idx].reaction = nil
        } else {
            list[idx].reaction = emoji
        }
        messagesByChat[chatId] = list
        saveMessages()
    }

    func createCustomChat(title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let newChat = TGChat(
            id: "chat-\(UUID().uuidString.prefix(8))",
            title: trimmed,
            subtitle: "комната в TrollGram",
            unreadCount: 0,
            lastMessagePreview: "Чат создан",
            updatedAt: Date()
        )
        chats.insert(newChat, at: 0)
        messagesByChat[newChat.id] = []
        saveMessages()
    }

    private func handleIncomingMessage(_ message: TGMessage) {
        // Не дублируем свои же эхо-сообщения, если сервер шлёт их обратно
        if message.senderId == currentUser.id { return }
        appendMessage(message)
    }

    private func appendMessage(_ message: TGMessage) {
        var list = messagesByChat[message.chatId] ?? []
        if !list.contains(where: { $0.id == message.id }) {
            list.append(message)
            messagesByChat[message.chatId] = list
        }

        if let chatIdx = chats.firstIndex(where: { $0.id == message.chatId }) {
            chats[chatIdx].lastMessagePreview = "\(message.senderName): \(message.text)"
            chats[chatIdx].updatedAt = message.timestamp
            let updatedChat = chats.remove(at: chatIdx)
            chats.insert(updatedChat, at: 0)
        }

        saveMessages()
    }

    private func updateMessageState(_ message: TGMessage) {
        guard var list = messagesByChat[message.chatId],
              let idx = list.firstIndex(where: { $0.id == message.id }) else { return }
        list[idx] = message
        messagesByChat[message.chatId] = list

        if let chatIdx = chats.firstIndex(where: { $0.id == message.chatId }) {
            chats[chatIdx].lastMessagePreview = "\(message.senderName): \(message.text)"
            chats[chatIdx].updatedAt = message.timestamp
        }

        saveMessages()
    }

    private func setupDefaultChats() {
        chats = [
            TGChat(
                id: "global-troll-room",
                title: "Общий Тролль-Чат",
                subtitle: "комната для друзей издалека",
                unreadCount: 0,
                lastMessagePreview: "Добро пожаловать в TrollGram!",
                updatedAt: Date()
            ),
            TGChat(
                id: "troll-lab-chat",
                title: "Тест Связи / Бот",
                subtitle: "проверка доставки и ответов",
                unreadCount: 0,
                lastMessagePreview: "Напиши «привет» или «тест»",
                updatedAt: Date().addingTimeInterval(-60)
            )
        ]

        if messagesByChat["global-troll-room"] == nil {
            messagesByChat["global-troll-room"] = [
                TGMessage(
                    chatId: "global-troll-room",
                    senderId: "system",
                    senderName: "TrollGram",
                    text: "Первый билд запущен. Зови друзей и тестируй переписку!"
                )
            ]
        }

        if messagesByChat["troll-lab-chat"] == nil {
            messagesByChat["troll-lab-chat"] = [
                TGMessage(
                    chatId: "troll-lab-chat",
                    senderId: "bot-troll",
                    senderName: "Собеседник",
                    text: "Привет! Напиши сюда что-нибудь, проверим как работает отправка."
                )
            ]
        }
    }

    private func saveUser() {
        if let data = try? JSONEncoder().encode(currentUser) {
            userDefaults.set(data, forKey: userKey)
        }
    }

    private func saveMessages() {
        if let data = try? JSONEncoder().encode(messagesByChat) {
            userDefaults.set(data, forKey: messagesKey)
        }
    }

    private func loadSavedMessages() {
        if let data = userDefaults.data(forKey: messagesKey),
           let decoded = try? JSONDecoder().decode([String: [TGMessage]].self, from: data) {
            for (chatId, msgs) in decoded {
                messagesByChat[chatId] = msgs
                if let last = msgs.last, let idx = chats.firstIndex(where: { $0.id == chatId }) {
                    chats[idx].lastMessagePreview = "\(last.senderName): \(last.text)"
                    chats[idx].updatedAt = last.timestamp
                }
            }
        }
    }
}
