import Foundation

protocol ChatTransportProtocol {
    func connect(user: TGUser, onIncomingMessage: @escaping (TGMessage) -> Void)
    func disconnect()
    func sendMessage(_ message: TGMessage, completion: @escaping (Result<TGMessage, Error>) -> Void)
}

/// Демо-транспорт: позволяет сразу тестировать отправку, статусы и авто-ответы,
/// а когда поднимешь свой WebSocket/сервер — заменяешь реализацию на реальный сокет.
final class DemoChatTransport: ChatTransportProtocol {
    private var currentUser: TGUser?
    private var onIncomingMessage: ((TGMessage) -> Void)?
    private var timer: Timer?

    func connect(user: TGUser, onIncomingMessage: @escaping (TGMessage) -> Void) {
        self.currentUser = user
        self.onIncomingMessage = onIncomingMessage

        // Периодический живой пинг от "друга" в общем чате для проверки UI/уведомлений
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
        // Имитация сетевой задержки (0.35 сек)
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.35) {
            var delivered = message
            delivered.deliveryState = .sent

            DispatchQueue.main.async {
                completion(.success(delivered))
            }

            // Если это личный/тестовый чат с ботом — шлём живой ответ через 1.2 сек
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
            return "Здарова! Как билд TrollGram, уже летает?"
        } else if lower.contains("тест") || lower.contains("проверка") {
            return "Связь есть, пакет долетел ✅"
        } else if lower.contains("го") || lower.contains("погнали") {
            return "Газ! Подключаем реальный сокет и зовём кентов."
        } else {
            return "Принято: «\(text)». Пишем дальше!"
        }
    }
}

/// Заготовка под реальный WebSocket-сервер (например, свой Node.js / Go / Python WebSocket или Supabase/Firebase).
/// Подставляешь свой `wss://...` URL и подключаешь в MessengerViewModel.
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
            let data = try JSONEncoder().encode(message)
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
                if let data = text.data(using: .utf8),
                   let incoming = try? JSONDecoder().decode(TGMessage.self, from: data) {
                    DispatchQueue.main.async {
                        self.onIncomingMessage?(incoming)
                    }
                }
            case .success(.data(let data)):
                if let incoming = try? JSONDecoder().decode(TGMessage.self, from: data) {
                    DispatchQueue.main.async {
                        self.onIncomingMessage?(incoming)
                    }
                }
            case .failure:
                self.isConnected = false
                return
            @unknown default:
                break
            }

            self.listen()
        }
    }
}
