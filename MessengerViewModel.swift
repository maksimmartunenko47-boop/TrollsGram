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

    private var transport: ChatTransportProtocol?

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

        let author = senderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Макс" : senderName
        let user = TGUser(id: senderId, username: author)

        let client = WebSocketChatTransport(serverURL: url)
        self.transport = client
        self.isConnected = true
        self.statusText = "Подключено к \(targetString)"

        client.connect(user: user) { [weak self] incoming in
            Task { @MainActor in
                guard let self else { return }
                self.isConnected = true
                self.statusText = "В сети"
                if let idx = self.messages.firstIndex(where: { $0.id == incoming.id }) {
                    self.messages[idx] = incoming
                } else {
                    self.messages.append(incoming)
                }
            }
        }
    }

    func sendMessage() {
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }

        let author = senderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Макс" : senderName
        let draft = TGMessage(
            chatId: chatId,
            senderId: senderId,
            senderName: author,
            text: text,
            deliveryState: .sending
        )

        inputText = ""
        messages.append(draft)

        transport?.sendMessage(draft) { [weak self] result in
            Task { @MainActor in
                guard let self else { return }
                guard let idx = self.messages.firstIndex(where: { $0.id == draft.id }) else { return }
                switch result {
                case .success(let delivered):
                    self.messages[idx] = delivered
                    self.isConnected = true
                    self.statusText = "В сети"
                case .failure:
                    self.messages[idx].deliveryState = .failed
                    self.isConnected = false
                    self.statusText = "Ошибка отправки (проверь сервер)"
                }
            }
        }
    }

    deinit {
        transport?.disconnect()
    }
}
