import Foundation

protocol ChatTransportProtocol {
    func connect(user: TGUser, onIncomingMessage: @escaping (TGMessage) -> Void)
    func disconnect()
    func sendMessage(_ message: TGMessage, completion: @escaping (Result<TGMessage, Error>) -> Void)
}

final class DemoChatTransport: ChatTransportProtocol {
    private var currentUser: TGUser?
    private var onIncomingMessage: ((TGMessage) -> Void)?
    private var timer: Timer?

    func connect(user: TGUser, onIncomingMessage: @escaping (TGMessage) -> Void) {
        self.currentUser = user
        self.onIncomingMessage = onIncomingMessage

        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 25, repeats: true) { [weak self] _ in
            guard let self else { return }
            let ping = TGMessage(
                chatId: "global-troll-room",
                senderId: "bot-max-friend",
                senderName: "TrollBot",
                text: "Кто тут живой в TrollGram? Кидай тейк 👇",
                deliveryState: .sent
            )
            DispatchQueue.main.async {
                self.onIncomingMessage?(ping)
            }
        }
    }

    func disconnect() {
        timer?.invalidate()
        timer = nil
        onIncomingMessage = nil
    }

    func sendMessage(_ message: TGMessage, completion: @escaping (Result<TGMessage, Error>) -> Void) {
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.35) {
            var delivered = message
            delivered.deliveryState = .sent

            DispatchQueue.main.async {
                completion(.success(delivered))
            }

            if message.chatId == "troll-lab-chat" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                    let reply = TGMessage(
                        chatId: message.chatId,
                        senderId: "bot-troll",
                        senderName: "Собеседник",
                        text: self.makeSmartReply(to: message.text),
                        deliveryState: .sent
                    )
                    DispatchQueue.main.async {
                        self.onIncomingMessage?(reply)
                    }
                }
            }
        }
    }

    private func makeSmartReply(to text: String) -> String {
        let lower = text.lowercased()
        if lower.contains("привет") || lower.contains("ку") || lower.contains("здаров") {
            return "Здарова! Как билд TrollsGram, уже летает?"
        } else if lower.contains("тест") || lower.contains("проверка") {
            return "Связь есть, пакет долетел ✅"
        } else if lower.contains("го") || lower.contains("погнали") {
            return "Газ! Подключаем реальный сокет и зовём кентов."
        } else {
            return "Принято: «\(text)». Пишем дальше!"
        }
    }
}

private struct ServerEnvelope: Decodable {
    let type: String
    let message: TGMessage?
    let messages: [TGMessage]?
}

final class WebSocketChatTransport: ChatTransportProtocol {
    private let serverURL: URL
    private var webSocketTask: URLSessionWebSocketTask?
    private var onIncomingMessage: ((TGMessage) -> Void)?
    private var isConnected = false

    init(serverURL: URL) {
        self.serverURL = serverURL
    }

    func connect(user: TGUser, onIncomingMessage: @escaping (TGMessage) -> Void) {
        self.onIncomingMessage = onIncomingMessage
        let session = URLSession(configuration: .default)
        let task = session.webSocketTask(with: serverURL)
        self.webSocketTask = task
        self.isConnected = true
        task.resume()
        listen()
    }

    func disconnect() {
        isConnected = false
        webSocketTask?.cancel(with: .goingAway, reason: nil)
        webSocketTask = nil
    }

    func sendMessage(_ message: TGMessage, completion: @escaping (Result<TGMessage, Error>) -> Void) {
        guard let task = webSocketTask, isConnected else {
            completion(.failure(URLError(.notConnectedToInternet)))
            return
        }

        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(message)
            guard let jsonString = String(data: data, encoding: .utf8) else {
                completion(.failure(URLError(.cannotParseResponse)))
                return
            }

            task.send(.string(jsonString)) { error in
                DispatchQueue.main.async {
                    if let error {
                        completion(.failure(error))
                    } else {
                        var sentMsg = message
                        sentMsg.deliveryState = .sent
                        completion(.success(sentMsg))
                    }
                }
            }
        } catch {
            completion(.failure(error))
        }
    }

    private func listen() {
        webSocketTask?.receive { [weak self] result in
            guard let self, self.isConnected else { return }

            switch result {
            case .success(.string(let text)):
                if let data = text.data(using: .utf8) {
                    self.handlePayloadData(data)
                }
            case .success(.data(let data)):
                self.handlePayloadData(data)
            case .failure:
                self.isConnected = false
                return
            @unknown default:
                break
            }

            self.listen()
        }
    }

    private func handlePayloadData(_ data: Data) {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        if let envelope = try? decoder.decode(ServerEnvelope.self, from: data) {
            DispatchQueue.main.async {
                if envelope.type == "history", let list = envelope.messages {
                    for msg in list {
                        self.onIncomingMessage?(msg)
                    }
                } else if envelope.type == "message", let msg = envelope.message {
                    self.onIncomingMessage?(msg)
                }
            }
            return
        }

        if let directMsg = try? decoder.decode(TGMessage.self, from: data) {
            DispatchQueue.main.async {
                self.onIncomingMessage?(directMsg)
            }
        }
    }
}
