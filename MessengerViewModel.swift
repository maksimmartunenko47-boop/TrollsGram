import Foundation
import Combine

@MainActor
final class MessengerViewModel: ObservableObject {
    @Published var messages: [TGMessage] = []
    @Published var inputText: String = ""
    @Published var senderName: String = "Макс"
    @Published var senderId: String = UUID().uuidString
    @Published var chatId: String = "general"
    @Published var serverURLString: String = "wss://trollsgram.onrender.com"
    @Published var isConnected: Bool = false
    @Published var statusText: String = "Готов к подключению"

    private var transport: WebSocketChatTransport?

    init() {
        connect()
    }

    func connect(to customURLString: String? = nil) {
        let targetString = (customURLString ?? serverURLString).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: targetString), !targetString.isEmpty else {
            statusText = "Некорректный wss:// адрес"
            isConnected = false
            return
        }

        serverURLString = targetString
        transport?.disconnect()
        statusText = "Подключение к серверу..."

        let client = WebSocketChatTransport(serverURL: url)
        client.onHistoryReceived = { [weak self] history in
            Task { @MainActor in
                self?.messages = history
                self?.isConnected = true
                self?.statusText = "В сети"
            }
        }
        client.onMessageReceived = { [weak self] message in
            Task { @MainActor in
                if let existingIndex = self?.messages.firstIndex(where: { $0.id == message.id }) {
                    self?.messages[existingIndex] = message
                } else {
                    self?.messages.append(message)
                }
                self?.isConnected = true
                self?.statusText = "В сети"
            }
        }
        client.onConnectionStateChanged = { [weak self] connected, info in
            Task { @MainActor in
                self?.isConnected = connected
                self?.statusText = info ?? (connected ? "В сети" : "Отключено")
            }
        }

        self.transport = client
        client.connect()
        isConnected = true
        statusText = "Подключено (ожидание ответа)"
    }

    func sendMessage() {
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }

        let author = senderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Макс" : senderName
        let message = TGMessage(
            id: UUID().uuidString,
            chatId: chatId,
            senderId: senderId,
            senderName: author,
            text: text,
            timestamp: Date(),
            deliveryState: .sending
        )

        inputText = ""
        messages.append(message)
        transport?.send(message: message)
    }

    deinit {
        transport?.disconnect()
    }
}
