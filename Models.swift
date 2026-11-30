import Foundation

struct TGUser: Identifiable, Codable, Equatable {
    let id: String
    var username: String
    var statusText: String

    init(id: String = UUID().uuidString, username: String, statusText: String = "в сети • троллю в TrollGram") {
        self.id = id
        self.username = username
        self.statusText = statusText
    }
}

enum DeliveryState: String, Codable {
    case sending
    case sent
    case failed
}

struct TGMessage: Identifiable, Codable, Equatable {
    let id: String
    let chatId: String
    let senderId: String
    let senderName: String
    let text: String
    let timestamp: Date
    var deliveryState: DeliveryState
    var reaction: String?

    init(
        id: String = UUID().uuidString,
        chatId: String,
        senderId: String,
        senderName: String,
        text: String,
        timestamp: Date = Date(),
        deliveryState: DeliveryState = .sent,
        reaction: String? = nil
    ) {
        self.id = id
        self.chatId = chatId
        self.senderId = senderId
        self.senderName = senderName
        self.text = text
        self.timestamp = timestamp
        self.deliveryState = deliveryState
        self.reaction = reaction
    }
}

struct TGChat: Identifiable, Codable, Equatable {
    let id: String
    var title: String
    var subtitle: String
    var unreadCount: Int
    var lastMessagePreview: String
    var updatedAt: Date
}
