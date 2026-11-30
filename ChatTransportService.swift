import Foundation
import Combine

enum TransportConnectionState: String {
    case disconnected = "Отключён"
    case connecting = "Подключение..."
    case connected = "Подключён к серверу"
    case offlineFallback = "Локальный режим (сервер недоступен)"
}

struct IncomingSocketPayload: Codable {
    let type: String?
    let sender: String?
    let username: String?
    let text: String?
    let chatUsername: String?
}

@MainActor
final class ChatTransportService: ObservableObject {
    @Published var connectionState: TransportConnectionState = .disconnected
    @Published var lastServerEvent: String = "Ожидание подключения"
    @Published var lastPingDescription: String = "—"

    private var webSocketTask: URLSessionWebSocketTask?
    private var receiveTask: Task<Void, Never>?
    private var reconnectTask: Task<Void, Never>?
    private var endpointString: String = "wss://trollsgram.onrender.com"
    private var autoReconnect: Bool = true

    var onMessageReceived: ((IncomingSocketPayload) -> Void)?
    var onTypingReceived: ((String) -> Void)?

    func configure(endpoint: String, autoReconnect: Bool) {
        let trimmed = endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            self.endpointString = trimmed
        }
        self.autoReconnect = autoReconnect
    }

    func connect() {
        disconnect(cancelReconnect: false)
        guard let url = URL(string: endpointString) else {
            connectionState = .offlineFallback
            lastServerEvent = "Некорректный адрес сокета"
            return
        }

        connectionState = .connecting
        lastServerEvent = "Подключаемся к \(url.host ?? endpointString)..."

        let session = URLSession(configuration: .default)
        let task = session.webSocketTask(with: url)
        self.webSocketTask = task
        task.resume()

        // Отправляем ping для проверки живости соединения
        task.sendPing { [weak self] error in
            Task { @MainActor in
                guard let self else { return }
                if let error {
                    self.connectionState = .offlineFallback
                    self.lastServerEvent = "Фолбэк активен: \(error.localizedDescription)"
                    self.lastPingDescription = "Нет ответа"
                    self.scheduleReconnectIfNeeded()
                } else {
                    self.connectionState = .connected
                    self.lastServerEvent = "Сокет активен"
                    self.lastPingDescription = "OK (\(Self.timeNow()))"
                }
            }
        }

        listenLoop(task: task)
    }

    func disconnect(cancelReconnect: Bool = true) {
        if cancelReconnect {
            reconnectTask?.cancel()
            reconnectTask = nil
        }
        receiveTask?.cancel()
        receiveTask = nil
        webSocketTask?.cancel(with: .normalClosure, reason: nil)
        webSocketTask = nil
        if cancelReconnect {
            connectionState = .disconnected
            lastServerEvent = "Отключено вручную"
        }
    }

    func sendChatMessage(text: String, toUsername: String, fromUsername: String, senderName: String) {
        let payload: [String: Any] = [
            "type": "message",
            "to": toUsername,
            "from": fromUsername,
            "sender": senderName,
            "text": text,
            "timestamp": ISO8601DateFormatter().string(from: Date())
        ]
        sendJSON(payload, fallbackDescription: "Сообщение отправлено локально (очередь/офлайн)")
    }

    func sendTypingIndicator(toUsername: String, fromUsername: String) {
        let payload: [String: Any] = [
            "type": "typing",
            "to": toUsername,
            "from": fromUsername
        ]
        sendJSON(payload, fallbackDescription: "Индикатор печати")
    }

    func sendCallSignal(action: String, targetUsername: String, isVideo: Bool, fromUsername: String) {
        let payload: [String: Any] = [
            "type": "call_signal",
            "action": action,
            "to": targetUsername,
            "from": fromUsername,
            "isVideo": isVideo
        ]
        sendJSON(payload, fallbackDescription: "Сигнал звонка (\(action))")
    }

    private func sendJSON(_ dict: [String: Any], fallbackDescription: String) {
        guard let data = try? JSONSerialization.data(withJSONObject: dict),
              let jsonString = String(data: data, encoding: .utf8),
              let task = webSocketTask,
              connectionState == .connected else {
            lastServerEvent = fallbackDescription
            return
        }

        task.send(.string(jsonString)) { [weak self] error in
            Task { @MainActor in
                guard let self else { return }
                if let error {
                    self.lastServerEvent = "Ошибка отправки: \(error.localizedDescription)"
                    self.connectionState = .offlineFallback
                    self.scheduleReconnectIfNeeded()
                } else {
                    self.lastServerEvent = "Отправлено через WebSocket (\(Self.timeNow()))"
                }
            }
        }
    }

    private func listenLoop(task: URLSessionWebSocketTask) {
        receiveTask = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    let message = try await task.receive()
                    guard let self else { return }
                    await MainActor.run {
                        self.connectionState = .connected
                        self.lastServerEvent = "Получен пакет (\(Self.timeNow()))"
                    }
                    switch message {
                    case .string(let text):
                        self.handleIncomingText(text)
                    case .data(let data):
                        if let text = String(data: data, encoding: .utf8) {
                            self.handleIncomingText(text)
                        }
                    @unknown default:
                        break
                    }
                } catch {
                    guard let self else { return }
                    await MainActor.run {
                        if !Task.isCancelled {
                            self.connectionState = .offlineFallback
                            self.lastServerEvent = "Соединение прервано — локальный режим"
                            self.scheduleReconnectIfNeeded()
                        }
                    }
                    break
                }
            }
        }
    }

    private func handleIncomingText(_ text: String) {
        guard let data = text.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(IncomingSocketPayload.self, from: data) else {
            return
        }
        Task { @MainActor in
            if decoded.type == "typing", let uname = decoded.username ?? decoded.sender {
                self.onTypingReceived?(uname)
            } else {
                self.onMessageReceived?(decoded)
            }
        }
    }

    private func scheduleReconnectIfNeeded() {
        guard autoReconnect else { return }
        reconnectTask?.cancel()
        reconnectTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            guard let self, !Task.isCancelled else { return }
            await MainActor.run {
                if self.connectionState != .connected {
                    self.connect()
                }
            }
        }
    }

    private static func timeNow() -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f.string(from: Date())
    }
}
