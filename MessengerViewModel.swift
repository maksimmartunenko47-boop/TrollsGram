import Foundation
import SwiftUI
import Combine

@MainActor
final class MessengerViewModel: ObservableObject {
    @Published var account: TGAccount
    @Published var settings: TGSettings
    @Published var chats: [TGChat]
    @Published var calls: [TGCallEntry]

    @Published var searchText: String = ""
    @Published var typingHandles: Set<String> = []
    @Published var bannerNotice: String?

    @Published var activeCallPeer: TGPeer?
    @Published var activeCallVideo: Bool = false
    @Published var activeCallSec: Int = 0
    @Published var callMuted: Bool = false
    @Published var callSpeaker: Bool = true

    let transport = ChatTransportService()
    private var callClock: Task<Void, Never>?

    private let accountKey = "tg_real_account_v2"
    private let settingsKey = "tg_real_settings_v2"
    private let chatsKey = "tg_real_chats_v2"
    private let callsKey = "tg_real_calls_v2"

    let avatarSymbols = [
        "person.fill", "paperplane.fill", "bolt.fill", "star.fill",
        "flame.fill", "heart.fill", "headphones", "sparkles"
    ]

    init() {
        let loadedAccount: TGAccount
        if let d = UserDefaults.standard.data(forKey: accountKey),
           let saved = try? JSONDecoder().decode(TGAccount.self, from: d) {
            loadedAccount = saved
        } else {
            loadedAccount = TGAccount(
                name: "Максим",
                surname: "",
                username: "@maksim",
                bio: "О себе...",
                phoneOrTag: "@maksim",
                avatarSymbol: "paperplane.fill",
                avatarHue: 0.58
            )
        }
        self.account = loadedAccount

        let loadedSettings: TGSettings
        if let d = UserDefaults.standard.data(forKey: settingsKey),
           let saved = try? JSONDecoder().decode(TGSettings.self, from: d) {
            loadedSettings = saved
        } else {
            loadedSettings = TGSettings()
        }
        self.settings = loadedSettings

        if let d = UserDefaults.standard.data(forKey: chatsKey),
           let saved = try? JSONDecoder().decode([TGChat].self, from: d) {
            self.chats = saved
        } else {
            self.chats = []
        }

        if let d = UserDefaults.standard.data(forKey: callsKey),
           let saved = try? JSONDecoder().decode([TGCallEntry].self, from: d) {
            self.calls = saved
        } else {
            self.calls = []
        }

        wireCallbacks()
        syncTransport()
    }

    private func wireCallbacks() {
        transport.onIncomingMessage = { [weak self] fromHandle, senderName, text in
            guard let self else { return }
            let normalized = self.normalizeHandle(fromHandle)
            if normalized == self.account.cleanHandle { return }

            if let idx = self.chats.firstIndex(where: { self.normalizeHandle($0.peer.username) == normalized }) {
                let msg = TGMessage(
                    id: UUID(),
                    senderHandle: "@\(normalized)",
                    senderName: senderName,
                    text: text,
                    date: Date(),
                    isOutgoing: false,
                    isDelivered: true
                )
                self.chats[idx].messages.append(msg)
                if !self.chats[idx].isMuted {
                    self.chats[idx].unread += 1
                }
            } else {
                let peer = TGPeer(
                    id: UUID(),
                    title: senderName.isEmpty ? "@\(normalized)" : senderName,
                    username: "@\(normalized)",
                    bio: "Пользователь @\(normalized)",
                    avatarSymbol: "person.fill",
                    hue: Double(abs(normalized.hashValue) % 100) / 100.0,
                    isOnline: true
                )
                let msg = TGMessage(
                    id: UUID(),
                    senderHandle: "@\(normalized)",
                    senderName: peer.title,
                    text: text,
                    date: Date(),
                    isOutgoing: false,
                    isDelivered: true
                )
                let newChat = TGChat(
                    id: UUID(),
                    peer: peer,
                    messages: [msg],
                    unread: 1,
                    isPinned: false,
                    isMuted: false
                )
                self.chats.insert(newChat, at: 0)
            }
            self.persist()
        }

        transport.onIncomingTyping = { [weak self] fromHandle in
            guard let self else { return }
            let normalized = self.normalizeHandle(fromHandle)
            self.typingHandles.insert(normalized)
            Task {
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                self.typingHandles.remove(normalized)
            }
        }

        transport.onDeliveryStatus = { [weak self] toHandle, delivered in
            guard let self else { return }
            let target = self.normalizeHandle(toHandle)
            if let idx = self.chats.firstIndex(where: { self.normalizeHandle($0.peer.username) == target }),
               let lastIdx = self.chats[idx].messages.indices.last,
               self.chats[idx].messages[lastIdx].isOutgoing {
                self.chats[idx].messages[lastIdx].isDelivered = delivered
                self.persist()
            }
            if !delivered {
                self.notify("@\(target) сейчас не в сети")
            }
        }
    }

    var visibleChats: [TGChat] {
        chats
            .filter { chat in
                let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                guard !q.isEmpty else { return true }
                return chat.peer.title.lowercased().contains(q)
                    || chat.peer.handleWithAt.lowercased().contains(q)
                    || chat.messages.contains { $0.text.lowercased().contains(q) }
            }
            .sorted { a, b in
                if a.isPinned != b.isPinned { return a.isPinned && !b.isPinned }
                return a.lastDate > b.lastDate
            }
    }

    func normalizeHandle(_ raw: String) -> String {
        let lower = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let noAt = lower.hasPrefix("@") ? String(lower.dropFirst()) : lower
        let valid = noAt.filter { $0.isLetter || $0.isNumber || $0 == "_" }
        return valid.isEmpty ? "user" : String(valid)
    }

    @discardableResult
    func openOrCreateChat(username: String, title: String? = nil, bio: String? = nil) -> TGChat? {
        let clean = normalizeHandle(username)
        guard !clean.isEmpty else { return nil }
        let handle = "@\(clean)"

        if let existing = chats.first(where: { normalizeHandle($0.peer.username) == clean }) {
            markRead(existing.id)
            return existing
        }

        let peerTitle = (title?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
            ? title!.trimmingCharacters(in: .whitespacesAndNewlines)
            : handle
        let peerBio = (bio?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
            ? bio!.trimmingCharacters(in: .whitespacesAndNewlines)
            : "Аккаунт \(handle)"

        let peer = TGPeer(
            id: UUID(),
            title: peerTitle,
            username: handle,
            bio: peerBio,
            avatarSymbol: "person.fill",
            hue: Double(abs(clean.hashValue) % 100) / 100.0,
            isOnline: true
        )

        let chat = TGChat(
            id: UUID(),
            peer: peer,
            messages: [],
            unread: 0,
            isPinned: false,
            isMuted: false
        )
        chats.insert(chat, at: 0)
        persist()
        return chat
    }

    func sendMessage(text: String, chatID: UUID) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let idx = chats.firstIndex(where: { $0.id == chatID }) else { return }

        let msg = TGMessage(
            id: UUID(),
            senderHandle: account.handleWithAt,
            senderName: account.fullName,
            text: trimmed,
            date: Date(),
            isOutgoing: true,
            isDelivered: false
        )
        chats[idx].messages.append(msg)

        let targetHandle = chats[idx].peer.handleWithAt
        transport.sendDirectMessage(toHandle: targetHandle, text: trimmed)
        persist()
    }

    func sendTyping(toHandle: String) {
        transport.sendTyping(toHandle: toHandle)
    }

    func markRead(_ chatID: UUID) {
        guard let idx = chats.firstIndex(where: { $0.id == chatID }) else { return }
        chats[idx].unread = 0
        persist()
    }

    func deleteChat(_ chatID: UUID) {
        chats.removeAll { $0.id == chatID }
        persist()
    }

    func togglePin(_ chatID: UUID) {
        guard let idx = chats.firstIndex(where: { $0.id == chatID }) else { return }
        chats[idx].isPinned.toggle()
        persist()
    }

    func toggleMute(_ chatID: UUID) {
        guard let idx = chats.firstIndex(where: { $0.id == chatID }) else { return }
        chats[idx].isMuted.toggle()
        persist()
    }

    func startCall(peer: TGPeer, video: Bool) {
        activeCallPeer = peer
        activeCallVideo = video
        activeCallSec = 0
        callMuted = false
        callSpeaker = true

        callClock?.cancel()
        callClock = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard let self, !Task.isCancelled, self.activeCallPeer != nil else { break }
                self.activeCallSec += 1
            }
        }
    }

    func finishCall() {
        callClock?.cancel()
        callClock = nil
        if let peer = activeCallPeer {
            calls.insert(
                TGCallEntry(
                    id: UUID(),
                    peer: peer,
                    isOutgoing: true,
                    isVideo: activeCallVideo,
                    date: Date(),
                    durationSec: activeCallSec
                ),
                at: 0
            )
            persist()
        }
        activeCallPeer = nil
        activeCallSec = 0
    }

    func syncTransport() {
        transport.updateIdentity(
            endpoint: settings.serverURL,
            handle: account.handleWithAt,
            name: account.fullName,
            autoReconnect: settings.autoReconnect
        )
        transport.connect()
        persist()
    }

    func clearAllHistory() {
        chats.removeAll()
        calls.removeAll()
        persist()
        notify("История очищена")
    }

    func notify(_ message: String) {
        bannerNotice = message
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if self.bannerNotice == message {
                self.bannerNotice = nil
            }
        }
    }

    func persist() {
        if let d = try? JSONEncoder().encode(account) {
            UserDefaults.standard.set(d, forKey: accountKey)
        }
        if let d = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(d, forKey: settingsKey)
        }
        if let d = try? JSONEncoder().encode(chats) {
            UserDefaults.standard.set(d, forKey: chatsKey)
        }
        if let d = try? JSONEncoder().encode(calls) {
            UserDefaults.standard.set(d, forKey: callsKey)
        }
    }
}
