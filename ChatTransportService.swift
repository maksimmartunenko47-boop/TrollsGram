import Foundation
import Combine

enum SocketStatus: String {
    case idle = "Отключён"
    case connecting = "Подключение..."
    case online = "В сети"
    case offline = "Сервер недоступен"
}

struct WirePacket: Codable {
    let type: String
    let from: String?
    let senderName: String?
    let to: String?
    let text: String?
    let delivered: Bool?
}

@MainActor
final class ChatTransportService: ObservableObject {
    @Published var status: SocketStatus = .idle
    @Published var lastErrorText: String?
    @Published var lastActivityTime: String = "—"

    private var task: URLSessionWebSocketTask?
    private var listenJob: Task<Void, Never>?
    private var retryJob: Task<Void, Never>?

    private var endpoint: String = "wss://trollsgram.onrender.com"
    private var registeredHandle: String = "@trollsgram_user"
    private var registeredName: String = "Пользователь"
    private var autoReconnect: Bool = true

    var onIncomingMessage: ((_ fromHandle: String, _ senderName: String, _ text: String) -> Void)?
    var onIncomingTyping: ((_ fromHandle: String) -> Void)?
    var onDeliveryStatus: ((_ toHandle: String, _ delivered: Bool) -> Void)?

    func updateIdentity(endpoint: String, handle: String, name: String, autoReconnect: Bool) {
        let cleanEndpoint = endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanEndpoint.isEmpty {
            self.endpoint = cleanEndpoint
        }
        self.registeredHandle = handle
        self.registeredName = name
        self.autoReconnect = autoReconnect
    }

    func connect() {
        stop(clearRetry: false)
        guard let url = URL(string: endpoint) else {
            status = .offline
            lastErrorText = "Неверный адрес сервера"
            return
        }

        status = .connecting
        lastErrorText = nil

        let session = URLSession(configuration: .default)
        let ws = session.webSocketTask(with: url)
        self.task = ws
        ws.resume()

        sendPacket([
            "type": "register",
            "from": registeredHandle,
            "senderName": registeredName
        ])

        ws.sendPing { [weak self] err in
            Task { @MainActor in
                guard let self else { return }
                if let err {
                    self.status = .offline
                    self.lastErrorText = err.localizedDescription
                    self.scheduleRetry()
                } else {
                    self.status = .online
                    self.lastErrorText = nil
                    self.stamp()
                }
            }
        }

        listenJob = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    let msg = try await ws.receive()
                    guard let self else { return }
                    await MainActor.run {
                        self.status = .online
                        self.lastErrorText = nil
                        self.stamp()
                    }
                    switch msg {
                    case .string(let raw):
                        self.parseRawJSON(raw)
                    case .data(let data):
                        if let raw = String(data: data, encoding: .utf8) {
                            self.parseRawJSON(raw)
                        }
                    @unknown default:
                        break
                    }
                } catch {
                    guard let self else { return }
                    await MainActor.run {
                        if !Task.isCancelled {
                            self.status = .offline
                            self.lastErrorText = error.localizedDescription
                            self.scheduleRetry()
                        }
                    }
                    break
                }
            }
        }
    }

    func stop(clearRetry: Bool = true) {
        if clearRetry {
            retryJob?.cancel()
            retryJob = nil
        }
        listenJob?.cancel()
        listenJob = nil
        task?.cancel(with: .normalClosure, reason: nil)
        task = nil
        if clearRetry {
            status = .idle
        }
    }

    func sendDirectMessage(toHandle: String, text: String) {
        sendPacket([
            "type": "message",
            "from": registeredHandle,
            "senderName": registeredName,
            "to": toHandle,
            "text": text
        ])
    }

    func sendTyping(toHandle: String) {
        sendPacket([
            "type": "typing",
            "from": registeredHandle,
            "to": toHandle
        ])
    }

    private func sendPacket(_ obj: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: obj),
              let str = String(data: data, encoding: .utf8),
              let ws = task else { return }

        ws.send(.string(str)) { [weak self] err in
            Task { @MainActor in
                guard let self else { return }
                if let err {
                    self.lastErrorText = err.localizedDescription
                    self.status = .offline
                    self.scheduleRetry()
                } else {
                    self.stamp()
                }
            }
        }
    }

    private func parseRawJSON(_ raw: String) {
        guard let data = raw.data(using: .utf8),
              let packet = try? JSONDecoder().decode(WirePacket.self, from: data) else { return }

        Task { @MainActor in
            let sender = packet.from ?? ""
            if packet.type == "typing", !sender.isEmpty {
                self.onIncomingTyping?(sender)
            } else if packet.type == "message", let text = packet.text, !text.isEmpty, !sender.isEmpty {
                let name = packet.senderName ?? sender
                self.onIncomingMessage?(sender, name, text)
            } else if packet.type == "delivery_status", let to = packet.to {
                self.onDeliveryStatus?(to, packet.delivered ?? false)
            }
        }
    }

    private func scheduleRetry() {
        guard autoReconnect else { return }
        retryJob?.cancel()
        retryJob = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard let self, !Task.isCancelled else { return }
            await MainActor.run {
                if self.status != .online {
                    self.connect()
                }
            }
        }
    }

    private func stamp() {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        lastActivityTime = f.string(from: Date())
    }
}
