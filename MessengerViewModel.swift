import Foundation
import Combine

@MainActor
final class MessengerViewModel: ObservableObject {
    @Published var currentUser: TGUser
    @Published var chats: [TGChat]
    @Published var messagesByChat: [String: [TGMessage]] = [:]
    @Published var draftText: String = ""
    @Published var statusBanner: String? = "Подключаемся к wss://trollsgram.onrender.com..."
    @Published var serverURLString: String = "wss://trollsgram.onrender.com"

    private var transport: ChatTransportProtocol?
    private let defaultServerURL = "wss://trollsgram.onrender.com"

    init() {
        let user = TGUser(username: "Макс")
        self.currentUser = user

        let now = Date()
        let initialChats: [TGChat] = [
            TGChat(
                id: "general",
                title: "Общий троллинг",
                subtitle: "Живой сокет на Render",
                unreadCount: 0,
                lastMessagePreview: "Подключаемся к серверу...",
                updatedAt: now
            ),
            TGChat(
                id: "troll-lab-chat",
                title: "Тролль-лаба",
                subtitle: "Тесты и проверка связи",
                unreadCount: 0,
                lastMessagePreview: "Напиши что-нибудь для проверки",
                updatedAt: now
            )
        ]
        self.chats = initialChats

        for chat in initialChats {
            messagesByChat[chat.id] = []
        }

        connectToServer()
    }

    func connectToServer(customURL: String? = nil) {
        let raw = (customURL ?? serverURLString).trimmingCharacters(in: .whitespacesAndNewlines)
        let target = raw.isEmpty ? defaultServerURL : raw
        guard let url = URL(string: target) else {
            statusBanner = "Некорректный URL сервера: \(target)"
            return
        }

        serverURLString = target
        transport?.disconnect()

        let client = WebSocketChatTransport(serverURL: url)
        self.transport = client
        statusBanner = "Сервер: \(target)"

        client.connect(user: currentUser) { [weak self] incoming in
            Task { @MainActor in
                guard let self else { return }
                self.handleIncomingMessage(incoming)
            }
        }
    }

    func sendMessage(in chatId: String) {
        let trimmed = draftText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let message = TGMessage(
            chatId: chatId,
            senderId: currentUser.id,
            senderName: currentUser.username,
            text: trimmed,
            timestamp: Date(),
            deliveryState: .sending
        )

        draftText = ""
        appendOrUpdateMessage(message, in: chatId)

        transport?.sendMessage(message) { [weak self] result in
            Task { @MainActor in
                guard let self else { return }
                switch result {
                case .success(var delivered):
                    delivered.deliveryState = .sent
                    self.appendOrUpdateMessage(delivered, in: chatId)
                    self.statusBanner = nil
                case .failure:
                    var failed = message
                    failed.deliveryState = .failed
                    self.appendOrUpdateMessage(failed, in: chatId)
                    self.statusBanner = "Не удалось отправить (сервер мог уснуть на Free-тарифе — попробуй ещё раз)"
                }
            }
        }
    }

    func createCustomChat(title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let slug = trimmed
            .lowercased()
            .replacingOccurrences(of: " ", with: "-")
            .filter { $0.isLetter || $0.isNumber || $0 == "-" }
        let chatId = slug.isEmpty ? UUID().uuidString : "\(slug)-\(UUID().uuidString.prefix(4))"

        let newChat = TGChat(
            id: chatId,
            title: trimmed,
            subtitle: "Комната TrollGram",
            unreadCount: 0,
            lastMessagePreview: "Чат создан",
            updatedAt: Date()
        )

        chats.insert(newChat, at: 0)
        messagesByChat[chatId] = []
    }

    func updateUsername(_ newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        currentUser.username = trimmed
        connectToServer()
    }

    func toggleReaction(messageId: String, in chatId: String, emoji: String) {
        guard var list = messagesByChat[chatId],
              let index = list.firstIndex(where: { $0.id == messageId }) else { return }

        if list[index].reaction == emoji {
            list[index].reaction = nil
        } else {
            list[index].reaction = emoji
        }
        messagesByChat[chatId] = list
    }

    private func handleIncomingMessage(_ incoming: TGMessage) {
        let targetChatId = incoming.chatId.isEmpty ? "general" : incoming.chatId
        if messagesByChat[targetChatId] == nil {
            let autoChat = TGChat(
                id: targetChatId,
                title: targetChatId,
                subtitle: "Входящий чат",
                unreadCount: 0,
                lastMessagePreview: incoming.text,
                updatedAt: incoming.timestamp
            )
            chats.append(autoChat)
            messagesByChat[targetChatId] = []
        }

        var msg = incoming
        if msg.deliveryState == .sending {
            msg.deliveryState = .sent
        }
        appendOrUpdateMessage(msg, in: targetChatId)
        statusBanner = nil
    }

    private func appendOrUpdateMessage(_ message: TGMessage, in chatId: String) {
        var list = messagesByChat[chatId] ?? []
        if let idx = list.firstIndex(where: { $0.id == message.id }) {
            list[idx] = message
        } else {
            list.append(message)
        }
        messagesByChat[chatId] = list

        if let chatIdx = chats.firstIndex(where: { $0.id == chatId }) {
            chats[chatIdx].lastMessagePreview = message.text
            chats[chatIdx].updatedAt = message.timestamp
        }
    }

    deinit {
        transport?.disconnect()
    }
}
