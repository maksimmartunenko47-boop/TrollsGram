import SwiftUI

struct RootMessengerView: View {
    @EnvironmentObject var vm: MessengerViewModel
    @State private var selectedTab: Int = 0

    var body: some View {
        ZStack(alignment: .top) {
            TabView(selection: $selectedTab) {
                ChatsTabView()
                    .tabItem {
                        Label("Чаты", systemImage: "bubble.left.and.bubble.right.fill")
                    }
                    .tag(0)

                CallsTabView()
                    .tabItem {
                        Label("Звонки", systemImage: "phone.fill")
                    }
                    .tag(1)

                UsernameFinderTabView(onOpenChat: { selectedTab = 0 })
                    .tabItem {
                        Label("По @юзу", systemImage: "at")
                    }
                    .tag(2)

                ProfileAndSettingsTabView()
                    .tabItem {
                        Label("Профиль", systemImage: "person.crop.circle.fill")
                    }
                    .tag(3)
            }
            .tint(vm.settings.accent.color)
            .preferredColorScheme(vm.settings.theme.isDark ? .dark : .light)

            if let toast = vm.toastMessage {
                Text(toast)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(vm.settings.accent.color))
                    .shadow(radius: 8)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .fullScreenCover(item: $vm.activeCallContact) { contact in
            ActiveCallScreenView(contact: contact)
        }
    }
}

// MARK: - Вкладка 1: Чаты и папки

struct ChatsTabView: View {
    @EnvironmentObject var vm: MessengerViewModel
    @State private var activeThreadID: UUID?
    @State private var showingNewUsernameSheet = false

    var body: some View {
        NavigationStack {
            ZStack {
                vm.settings.theme.backgroundColor.ignoresSafeArea()

                VStack(spacing: 0) {
                    // Верхняя строка статуса подключения и быстрый поиск
                    HStack(spacing: 8) {
                        Circle()
                            .fill(vm.transport.connectionState == .connected ? Color.green : Color.orange)
                            .frame(width: 8, height: 8)
                        Text(vm.transport.connectionState.rawValue)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(vm.settings.theme.secondaryTextColor)
                        Spacer()
                        Text(vm.profile.displayUsername)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(vm.settings.accent.color)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)

                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(vm.settings.theme.secondaryTextColor)
                        TextField("Поиск по имени, @юзернейму или сообщениям...", text: $vm.searchQuery)
                            .foregroundStyle(vm.settings.theme.primaryTextColor)
                        if !vm.searchQuery.isEmpty {
                            Button {
                                vm.searchQuery = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(vm.settings.theme.secondaryTextColor)
                            }
                        }
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 12).fill(vm.settings.theme.secondaryBackgroundColor))
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)

                    // Папки чатов
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(ChatFolder.allCases) { folder in
                                let isSelected = vm.selectedFolder == folder
                                Button {
                                    withAnimation(.snappy) {
                                        vm.selectedFolder = folder
                                    }
                                } label: {
                                    Text(folder.rawValue)
                                        .font(.subheadline.weight(isSelected ? .bold : .medium))
                                        .foregroundStyle(isSelected ? .white : vm.settings.theme.primaryTextColor)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 7)
                                        .background(
                                            Capsule()
                                                .fill(isSelected ? vm.settings.accent.color : vm.settings.theme.secondaryBackgroundColor)
                                        )
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 4)
                    }

                    // Список чатов
                    ScrollView {
                        LazyVStack(spacing: vm.settings.compactChatList ? 4 : 8) {
                            ForEach(vm.filteredThreads) { thread in
                                ChatRowCardView(thread: thread)
                                    .onTapGesture {
                                        vm.markThreadAsRead(thread.id)
                                        activeThreadID = thread.id
                                    }
                                    .contextMenu {
                                        Button {
                                            vm.togglePinThread(thread.id)
                                        } label: {
                                            Label(thread.isPinned ? "Открепить" : "Закрепить", systemImage: "pin")
                                        }
                                        Button {
                                            vm.toggleMuteThread(thread.id)
                                        } label: {
                                            Label(thread.isMuted ? "Включить звук" : "Без звука", systemImage: "bell.slash")
                                        }
                                        Button {
                                            vm.startCall(to: thread.contact, isVideo: false)
                                        } label: {
                                            Label("Позвонить", systemImage: "phone")
                                        }
                                        Button {
                                            vm.toggleArchiveThread(thread.id)
                                        } label: {
                                            Label(thread.isArchived ? "Вернуть из архива" : "В архив", systemImage: "archivebox")
                                        }
                                    }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 24)
                    }
                }
            }
            .navigationTitle("TrollsGram")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingNewUsernameSheet = true
                    } label: {
                        Image(systemName: "square.and.pencil")
                            .foregroundStyle(vm.settings.accent.color)
                    }
                }
            }
            .navigationDestination(item: $activeThreadID) { threadID in
                ChatDetailView(threadID: threadID)
            }
            .sheet(isPresented: $showingNewUsernameSheet) {
                QuickUsernameModalView { openedID in
                    activeThreadID = openedID
                }
            }
        }
    }
}

struct ChatRowCardView: View {
    @EnvironmentObject var vm: MessengerViewModel
    let thread: ChatThread

    var body: some View {
        HStack(spacing: 12) {
            AvatarBadgeView(
                symbol: thread.contact.avatarSymbol,
                hue: thread.contact.hue,
                size: vm.settings.compactChatList ? 44 : 54,
                isOnline: thread.contact.isOnline && !vm.settings.hideOnlineStatus
            )

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    if thread.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.caption2)
                            .foregroundStyle(vm.settings.accent.color)
                    }
                    Text(thread.contact.name)
                        .font(.headline)
                        .foregroundStyle(vm.settings.theme.primaryTextColor)
                        .lineLimit(1)
                    Text(thread.contact.formattedUsername)
                        .font(.caption)
                        .foregroundStyle(vm.settings.accent.color)
                        .lineLimit(1)
                    if thread.isMuted {
                        Image(systemName: "speaker.slash.fill")
                            .font(.caption2)
                            .foregroundStyle(vm.settings.theme.secondaryTextColor)
                    }
                    Spacer()
                    Text(thread.messages.last?.formattedTime ?? "")
                        .font(.caption2)
                        .foregroundStyle(vm.settings.theme.secondaryTextColor)
                }

                HStack {
                    Text(thread.lastMessagePreview)
                        .font(.subheadline)
                        .foregroundStyle(vm.settings.theme.secondaryTextColor)
                        .lineLimit(1)
                    Spacer()
                    if thread.unreadCount > 0 {
                        Text("\(thread.unreadCount)")
                            .font(.caption2.bold())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(vm.settings.accent.color))
                    }
                }
            }
        }
        .padding(vm.settings.compactChatList ? 10 : 12)
        .background(RoundedRectangle(cornerRadius: 16).fill(vm.settings.theme.secondaryBackgroundColor))
    }
}

// MARK: - Экран диалога

struct ChatDetailView: View {
    @EnvironmentObject var vm: MessengerViewModel
    let threadID: UUID

    @State private var draftText: String = ""
    @State private var replySnippet: String?
    @State private var showingContactSheet = false

    private var thread: ChatThread? {
        vm.threads.first { $0.id == threadID }
    }

    var body: some View {
        ZStack {
            chatBackground
                .ignoresSafeArea()

            if let thread {
                VStack(spacing: 0) {
                    if let pinned = thread.pinnedMessageText {
                        HStack(spacing: 8) {
                            Rectangle()
                                .fill(vm.settings.accent.color)
                                .frame(width: 3, height: 28)
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Закреплённое сообщение")
                                    .font(.caption2.bold())
                                    .foregroundStyle(vm.settings.accent.color)
                                Text(pinned)
                                    .font(.caption)
                                    .foregroundStyle(vm.settings.theme.primaryTextColor)
                                    .lineLimit(1)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(vm.settings.theme.secondaryBackgroundColor.opacity(0.95))
                    }

                    if vm.typingUsernames.contains(vm.normalizeHandle(thread.contact.username)) {
                        Text("\(thread.contact.name) печатает...")
                            .font(.caption)
                            .foregroundStyle(vm.settings.accent.color)
                            .padding(.top, 4)
                    }

                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(thread.messages) { msg in
                                MessageBubbleView(
                                    message: msg,
                                    threadID: thread.id,
                                    showAvatar: vm.settings.showAvatarsInChat,
                                    contact: thread.contact,
                                    onReply: { replySnippet = msg.text }
                                )
                            }
                        }
                        .padding(14)
                    }

                    // Быстрые фразы
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(vm.quickPhrases, id: \.self) { phrase in
                                Button {
                                    draftText = phrase
                                } label: {
                                    Text(phrase)
                                        .font(.caption)
                                        .foregroundStyle(vm.settings.theme.primaryTextColor)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(Capsule().fill(vm.settings.theme.secondaryBackgroundColor))
                                }
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                    }

                    if let reply = replySnippet {
                        HStack {
                            Text("Ответ на: \(reply)")
                                .font(.caption)
                                .foregroundStyle(vm.settings.theme.secondaryTextColor)
                                .lineLimit(1)
                            Spacer()
                            Button {
                                replySnippet = nil
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.caption)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(vm.settings.theme.secondaryBackgroundColor)
                    }

                    // Поле ввода
                    HStack(spacing: 10) {
                        TextField("Сообщение...", text: $draftText)
                            .font(.system(size: vm.settings.fontSize.pointSize))
                            .foregroundStyle(vm.settings.theme.primaryTextColor)
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 18).fill(vm.settings.theme.secondaryBackgroundColor))
                            .onChange(of: draftText) { _, newValue in
                                if !newValue.isEmpty {
                                    vm.notifyTyping(toUsername: thread.contact.formattedUsername)
                                }
                            }

                        Button {
                            vm.sendMessage(text: draftText, toThreadID: thread.id, replyTo: replySnippet)
                            draftText = ""
                            replySnippet = nil
                        } label: {
                            Image(systemName: "paperplane.fill")
                                .font(.body.bold())
                                .foregroundStyle(.white)
                                .padding(11)
                                .background(Circle().fill(vm.settings.accent.color))
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(vm.settings.theme.backgroundColor)
                }
                .navigationTitle(thread.contact.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button {
                            vm.startCall(to: thread.contact, isVideo: false)
                        } label: {
                            Image(systemName: "phone.fill")
                                .foregroundStyle(vm.settings.accent.color)
                        }
                        Button {
                            vm.startCall(to: thread.contact, isVideo: true)
                        } label: {
                            Image(systemName: "video.fill")
                                .foregroundStyle(vm.settings.accent.color)
                        }
                        Button {
                            showingContactSheet = true
                        } label: {
                            Image(systemName: "info.circle")
                                .foregroundStyle(vm.settings.accent.color)
                        }
                    }
                }
                .sheet(isPresented: $showingContactSheet) {
                    ContactInfoSheetView(contact: thread.contact, threadID: thread.id)
                }
            }
        }
    }

    @ViewBuilder
    private var chatBackground: some View {
        switch vm.settings.wallpaperStyle {
        case .gradient:
            LinearGradient(
                colors: [vm.settings.theme.backgroundColor, vm.settings.accent.color.opacity(0.14)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .grid:
            vm.settings.theme.backgroundColor
        case .solid:
            vm.settings.theme.backgroundColor
        }
    }
}

struct MessageBubbleView: View {
    @EnvironmentObject var vm: MessengerViewModel
    let message: ChatMessage
    let threadID: UUID
    let showAvatar: Bool
    let contact: ChatContact
    let onReply: () -> Void

    private let reactionOptions = ["🔥", "👍", "😂", "❤️", "😈"]

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if !message.isOutgoing && showAvatar {
                AvatarBadgeView(symbol: contact.avatarSymbol, hue: contact.hue, size: 30, isOnline: false)
            }
            if message.isOutgoing { Spacer(minLength: 44) }

            VStack(alignment: message.isOutgoing ? .trailing : .leading, spacing: 4) {
                if let snippet = message.replySnippet {
                    Text(snippet)
                        .font(.caption2)
                        .foregroundStyle(message.isOutgoing ? .white.opacity(0.85) : vm.settings.theme.secondaryTextColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 8).fill(.black.opacity(0.15)))
                }

                Text(message.text)
                    .font(.system(size: vm.settings.fontSize.pointSize))
                    .foregroundStyle(message.isOutgoing ? .white : vm.settings.theme.primaryTextColor)

                HStack(spacing: 4) {
                    Text(message.formattedTime)
                        .font(.caption2)
                        .foregroundStyle(message.isOutgoing ? .white.opacity(0.78) : vm.settings.theme.secondaryTextColor)
                    if message.isOutgoing {
                        Image(systemName: message.isRead ? "checkmark.circle.fill" : "checkmark.circle")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.85))
                    }
                }

                if !message.reactions.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(message.reactions.keys.sorted(), id: \.self) { emoji in
                            Text("\(emoji) \(message.reactions[emoji] ?? 1)")
                                .font(.caption2.bold())
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(vm.settings.theme.secondaryBackgroundColor))
                        }
                    }
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(message.isOutgoing ? vm.settings.accent.color : vm.settings.theme.incomingBubbleColor)
            )
            .contextMenu {
                ForEach(reactionOptions, id: \.self) { emoji in
                    Button("Реакция \(emoji)") {
                        vm.toggleReaction(emoji: emoji, messageID: message.id, threadID: threadID)
                    }
                }
                Button("Ответить", action: onReply)
                Button("Удалить", role: .destructive) {
                    vm.deleteMessage(messageID: message.id, threadID: threadID)
                }
            }

            if !message.isOutgoing { Spacer(minLength: 44) }
        }
    }
}

struct ContactInfoSheetView: View {
    @EnvironmentObject var vm: MessengerViewModel
    let contact: ChatContact
    let threadID: UUID
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                AvatarBadgeView(symbol: contact.avatarSymbol, hue: contact.hue, size: 84, isOnline: contact.isOnline)
                Text(contact.name)
                    .font(.title2.bold())
                Text(contact.formattedUsername)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(vm.settings.accent.color)
                Text(contact.bio)
                    .font(.body)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(vm.settings.theme.secondaryTextColor)
                    .padding(.horizontal)

                HStack(spacing: 16) {
                    Button {
                        dismiss()
                        vm.startCall(to: contact, isVideo: false)
                    } label: {
                        Label("Звонок", systemImage: "phone.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(vm.settings.accent.color)

                    Button {
                        dismiss()
                        vm.startCall(to: contact, isVideo: true)
                    } label: {
                        Label("Видео", systemImage: "video.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                .padding(.horizontal)

                Button("Очистить историю чата", role: .destructive) {
                    vm.clearThreadHistory(threadID)
                    dismiss()
                }
                .padding(.top, 8)

                Spacer()
            }
            .padding(.top, 24)
            .navigationTitle("Профиль контакта")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Вкладка 2: Звонки

struct CallsTabView: View {
    @EnvironmentObject var vm: MessengerViewModel
    @State private var onlyMissed = false

    private var visibleCalls: [CallRecord] {
        onlyMissed ? vm.callHistory.filter { $0.direction == .missed } : vm.callHistory
    }

    var body: some View {
        NavigationStack {
            ZStack {
                vm.settings.theme.backgroundColor.ignoresSafeArea()

                VStack(spacing: 12) {
                    Picker("Фильтр звонков", selection: $onlyMissed) {
                        Text("Все звонки").tag(false)
                        Text("Пропущенные").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)

                    // Быстрый звонок любому контакту
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(vm.knownContacts) { contact in
                                VStack(spacing: 6) {
                                    AvatarBadgeView(symbol: contact.avatarSymbol, hue: contact.hue, size: 50, isOnline: contact.isOnline)
                                    Text(contact.name)
                                        .font(.caption.bold())
                                        .foregroundStyle(vm.settings.theme.primaryTextColor)
                                    Button {
                                        vm.startCall(to: contact, isVideo: false)
                                    } label: {
                                        Image(systemName: "phone.fill")
                                            .font(.caption)
                                            .padding(6)
                                            .background(Circle().fill(vm.settings.accent.color))
                                            .foregroundStyle(.white)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(visibleCalls) { item in
                                HStack(spacing: 12) {
                                    AvatarBadgeView(symbol: item.contact.avatarSymbol, hue: item.contact.hue, size: 46, isOnline: false)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(item.contact.name)
                                            .font(.headline)
                                            .foregroundStyle(item.direction == .missed ? .red : vm.settings.theme.primaryTextColor)
                                        HStack(spacing: 6) {
                                            Image(systemName: item.isVideo ? "video.fill" : "phone.arrow.up.right")
                                                .font(.caption)
                                            Text("\(item.direction.rawValue) • \(item.formattedDuration)")
                                                .font(.caption)
                                        }
                                        .foregroundStyle(vm.settings.theme.secondaryTextColor)
                                    }
                                    Spacer()
                                    Text(item.formattedDate)
                                        .font(.caption2)
                                        .foregroundStyle(vm.settings.theme.secondaryTextColor)
                                    Button {
                                        vm.startCall(to: item.contact, isVideo: item.isVideo)
                                    } label: {
                                        Image(systemName: item.isVideo ? "video.fill" : "phone.fill")
                                            .foregroundStyle(vm.settings.accent.color)
                                    }
                                }
                                .padding(12)
                                .background(RoundedRectangle(cornerRadius: 14).fill(vm.settings.theme.secondaryBackgroundColor))
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
            }
            .navigationTitle("Звонки")
        }
    }
}

struct ActiveCallScreenView: View {
    @EnvironmentObject var vm: MessengerViewModel
    let contact: ChatContact

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [vm.settings.accent.color.opacity(0.45), Color.black],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 24) {
                Spacer()
                AvatarBadgeView(symbol: contact.avatarSymbol, hue: contact.hue, size: 110, isOnline: true)
                Text(contact.name)
                    .font(.largeTitle.bold())
                    .foregroundStyle(.white)
                Text(contact.formattedUsername)
                    .font(.headline)
                    .foregroundStyle(.white.opacity(0.8))
                Text(vm.activeCallIsVideo ? "Видеозвонок • \(formatSec(vm.activeCallSeconds))" : "Голосовой звонок • \(formatSec(vm.activeCallSeconds))")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.green)

                Spacer()

                HStack(spacing: 28) {
                    CallCircleButton(
                        icon: vm.isCallMuted ? "mic.slash.fill" : "mic.fill",
                        label: vm.isCallMuted ? "Микр. выкл" : "Микрофон",
                        isActive: vm.isCallMuted
                    ) {
                        vm.isCallMuted.toggle()
                    }

                    CallCircleButton(
                        icon: vm.isCallSpeaker ? "speaker.wave.3.fill" : "speaker.fill",
                        label: "Динамик",
                        isActive: vm.isCallSpeaker
                    ) {
                        vm.isCallSpeaker.toggle()
                    }

                    CallCircleButton(
                        icon: vm.isCallCameraOn ? "video.fill" : "video.slash.fill",
                        label: "Камера",
                        isActive: vm.isCallCameraOn
                    ) {
                        vm.isCallCameraOn.toggle()
                        vm.activeCallIsVideo = vm.isCallCameraOn
                    }
                }

                Button {
                    vm.endCall()
                } label: {
                    Image(systemName: "phone.down.fill")
                        .font(.title2.bold())
                        .foregroundStyle(.white)
                        .padding(22)
                        .background(Circle().fill(Color.red))
                }
                .padding(.bottom, 32)
            }
        }
    }

    private func formatSec(_ sec: Int) -> String {
        String(format: "%02d:%02d", sec / 60, sec % 60)
    }
}

struct CallCircleButton: View {
    let icon: String
    let label: String
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            Button(action: action) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(isActive ? .black : .white)
                    .padding(16)
                    .background(Circle().fill(isActive ? .white : .white.opacity(0.2)))
            }
            Text(label)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.85))
        }
    }
}

// MARK: - Вкладка 3: Поиск и добавление друга по @username

struct UsernameFinderTabView: View {
    @EnvironmentObject var vm: MessengerViewModel
    let onOpenChat: () -> Void

    @State private var handleInput: String = ""
    @State private var customNameInput: String = ""
    @State private var customBioInput: String = ""

    var body: some View {
        NavigationStack {
            ZStack {
                vm.settings.theme.backgroundColor.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Написать другу по @username")
                                .font(.headline)
                                .foregroundStyle(vm.settings.theme.primaryTextColor)
                            Text("Если друг поставил юзернейм (например @alex_troll), введи его здесь и сразу открой чат.")
                                .font(.caption)
                                .foregroundStyle(vm.settings.theme.secondaryTextColor)

                            TextField("@username друга", text: $handleInput)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .padding(12)
                                .background(RoundedRectangle(cornerRadius: 12).fill(vm.settings.theme.backgroundColor))

                            TextField("Имя друга (необязательно)", text: $customNameInput)
                                .padding(12)
                                .background(RoundedRectangle(cornerRadius: 12).fill(vm.settings.theme.backgroundColor))

                            TextField("Описание / заметка о друге (необязательно)", text: $customBioInput)
                                .padding(12)
                                .background(RoundedRectangle(cornerRadius: 12).fill(vm.settings.theme.backgroundColor))

                            Button {
                                guard !handleInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                                vm.startChatByUsername(handleInput, customName: customNameInput, customBio: customBioInput)
                                handleInput = ""
                                customNameInput = ""
                                customBioInput = ""
                                onOpenChat()
                            } label: {
                                Label("Открыть чат по @username", systemImage: "paperplane.fill")
                                    .font(.headline)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(vm.settings.accent.color)
                        }
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 16).fill(vm.settings.theme.secondaryBackgroundColor))

                        Text("Готовые юзернеймы в каталоге")
                            .font(.headline)
                            .foregroundStyle(vm.settings.theme.primaryTextColor)

                        ForEach(vm.knownContacts) { contact in
                            HStack(spacing: 12) {
                                AvatarBadgeView(symbol: contact.avatarSymbol, hue: contact.hue, size: 46, isOnline: contact.isOnline)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(contact.name)
                                        .font(.subheadline.bold())
                                        .foregroundStyle(vm.settings.theme.primaryTextColor)
                                    Text(contact.formattedUsername)
                                        .font(.caption.bold())
                                        .foregroundStyle(vm.settings.accent.color)
                                    Text(contact.bio)
                                        .font(.caption)
                                        .foregroundStyle(vm.settings.theme.secondaryTextColor)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Button("Чат") {
                                    vm.startChatByUsername(contact.username)
                                    onOpenChat()
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(vm.settings.accent.color)
                            }
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 14).fill(vm.settings.theme.secondaryBackgroundColor))
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle("Поиск по @username")
        }
    }
}

struct QuickUsernameModalView: View {
    @EnvironmentObject var vm: MessengerViewModel
    let onOpenChat: (UUID) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var username: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Новый чат по @username") {
                    TextField("@friend_username", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Создать и открыть чат") {
                        let thread = vm.startChatByUsername(username)
                        dismiss()
                        onOpenChat(thread.id)
                    }
                }
            }
            .navigationTitle("Новый чат")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Закрыть") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Вкладка 4: Профиль, аккаунт, темы и настройки

struct ProfileAndSettingsTabView: View {
    @EnvironmentObject var vm: MessengerViewModel
    @State private var showingLoginSheet = false

    var body: some View {
        NavigationStack {
            Form {
                // Карточка аккаунта
                Section("Мой аккаунт") {
                    HStack(spacing: 14) {
                        AvatarBadgeView(
                            symbol: vm.profile.avatarSymbol,
                            hue: vm.profile.avatarColors.first ?? 0.58,
                            size: 64,
                            isOnline: vm.profile.isOnline
                        )
                        VStack(alignment: .leading, spacing: 4) {
                            Text(vm.profile.displayName)
                                .font(.title3.bold())
                            Text(vm.profile.displayUsername)
                                .font(.subheadline.bold())
                                .foregroundStyle(vm.settings.accent.color)
                            Text(vm.profile.bio)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }

                    TextField("Имя", text: $vm.profile.displayName)
                        .onChange(of: vm.profile.displayName) { _, _ in vm.saveAll() }

                    TextField("Мой @username", text: $vm.profile.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: vm.profile.username) { _, _ in vm.saveAll() }

                    TextField("Описание («О себе»)", text: $vm.profile.bio)
                        .onChange(of: vm.profile.bio) { _, _ in vm.saveAll() }

                    TextField("Статус", text: $vm.profile.statusNote)
                        .onChange(of: vm.profile.statusNote) { _, _ in vm.saveAll() }

                    HStack {
                        Button("Случайный @юзернейм") {
                            vm.randomizeUsernameAndBio()
                        }
                        Spacer()
                        Button(vm.profile.isLoggedIn ? "Аккаунт / Сменить" : "Войти в аккаунт") {
                            showingLoginSheet = true
                        }
                    }
                }

                // Выбор аватарки
                Section("Выбор аватарки") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
                        ForEach(vm.availableAvatars, id: \.self) { symbol in
                            let selected = vm.profile.avatarSymbol == symbol
                            Button {
                                vm.profile.avatarSymbol = symbol
                                vm.saveAll()
                            } label: {
                                Image(systemName: symbol)
                                    .font(.title3)
                                    .foregroundStyle(selected ? .white : vm.settings.accent.color)
                                    .frame(width: 44, height: 44)
                                    .background(
                                        Circle()
                                            .fill(selected ? vm.settings.accent.color : vm.settings.accent.color.opacity(0.14))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }

                // Темы и оформление
                Section("Темы и внешний вид") {
                    Picker("Тема приложения", selection: $vm.settings.theme) {
                        ForEach(AppTheme.allCases) { theme in
                            Text(theme.rawValue).tag(theme)
                        }
                    }
                    .onChange(of: vm.settings.theme) { _, _ in vm.applySettingsChanges() }

                    Picker("Акцентный цвет", selection: $vm.settings.accent) {
                        ForEach(AccentChoice.allCases) { acc in
                            Text(acc.rawValue).tag(acc)
                        }
                    }
                    .onChange(of: vm.settings.accent) { _, _ in vm.applySettingsChanges() }

                    Picker("Фон чатов", selection: $vm.settings.wallpaperStyle) {
                        ForEach(ChatWallpaperStyle.allCases) { wp in
                            Text(wp.rawValue).tag(wp)
                        }
                    }
                    .onChange(of: vm.settings.wallpaperStyle) { _, _ in vm.applySettingsChanges() }

                    Picker("Размер текста", selection: $vm.settings.fontSize) {
                        ForEach(MessageFontSize.allCases) { sz in
                            Text(sz.rawValue).tag(sz)
                        }
                    }
                    .onChange(of: vm.settings.fontSize) { _, _ in vm.applySettingsChanges() }

                    Toggle("Аватарки в ленте чата", isOn: $vm.settings.showAvatarsInChat)
                        .onChange(of: vm.settings.showAvatarsInChat) { _, _ in vm.applySettingsChanges() }

                    Toggle("Компактный список чатов", isOn: $vm.settings.compactChatList)
                        .onChange(of: vm.settings.compactChatList) { _, _ in vm.applySettingsChanges() }

                    Button("Сбросить настройки оформления") {
                        vm.resetAppearanceToDefault()
                    }
                }

                // Фишки, уведомления и сеть
                Section("Фишки, уведомления и сеть") {
                    Toggle("Тролль-режим (быстрые фишки)", isOn: $vm.settings.trollModeEnabled)
                        .onChange(of: vm.settings.trollModeEnabled) { _, _ in vm.applySettingsChanges() }

                    Toggle("Скрывать статус «в сети»", isOn: $vm.settings.hideOnlineStatus)
                        .onChange(of: vm.settings.hideOnlineStatus) { _, _ in vm.applySettingsChanges() }

                    Toggle("Звуки сообщений", isOn: $vm.settings.soundEnabled)
                        .onChange(of: vm.settings.soundEnabled) { _, _ in vm.applySettingsChanges() }

                    Toggle("Тактильный отклик", isOn: $vm.settings.hapticEnabled)
                        .onChange(of: vm.settings.hapticEnabled) { _, _ in vm.applySettingsChanges() }

                    Toggle("Автопереподключение сокета", isOn: $vm.settings.autoReconnectWebSocket)
                        .onChange(of: vm.settings.autoReconnectWebSocket) { _, _ in vm.applySettingsChanges() }

                    Toggle("Экономия данных (пауза сокета)", isOn: $vm.settings.dataSaverMode)
                        .onChange(of: vm.settings.dataSaverMode) { _, _ in vm.applySettingsChanges() }

                    TextField("WebSocket сервер", text: $vm.settings.backendURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: vm.settings.backendURL) { _, _ in vm.applySettingsChanges() }

                    LabeledContent("Статус сети", value: vm.transport.connectionState.rawValue)
                    LabeledContent("Последнее событие", value: vm.transport.lastServerEvent)
                    LabeledContent("Пинг", value: vm.transport.lastPingDescription)

                    Button("Переподключиться к серверу") {
                        vm.transport.connect()
                    }
                }
            }
            .navigationTitle("Профиль и настройки")
            .sheet(isPresented: $showingLoginSheet) {
                AccountAuthModalView()
            }
        }
    }
}

struct AccountAuthModalView: View {
    @EnvironmentObject var vm: MessengerViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var nameInput: String = ""
    @State private var usernameInput: String = ""
    @State private var bioInput: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Вход в свой аккаунт TrollsGram") {
                    TextField("Ваше имя", text: $nameInput)
                    TextField("@ваш_юзернейм", text: $usernameInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Ваше описание", text: $bioInput)
                    Button("Войти и сохранить") {
                        vm.signInAccount(name: nameInput, username: usernameInput, bio: bioInput)
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(vm.settings.accent.color)
                }

                if vm.profile.isLoggedIn {
                    Section {
                        Button("Выйти из аккаунта", role: .destructive) {
                            vm.signOutAccount()
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle("Аккаунт")
            .onAppear {
                nameInput = vm.profile.displayName
                usernameInput = vm.profile.displayUsername
                bioInput = vm.profile.bio
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Закрыть") { dismiss() }
                }
            }
        }
    }
}

struct AvatarBadgeView: View {
    let symbol: String
    let hue: Double
    let size: CGFloat
    let isOnline: Bool

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(hue: hue, saturation: 0.72, brightness: 0.86),
                            Color(hue: (hue + 0.14).truncatingRemainder(dividingBy: 1.0), saturation: 0.76, brightness: 0.72)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: size, height: size)
                .overlay {
                    Image(systemName: symbol)
                        .font(.system(size: size * 0.44, weight: .semibold))
                        .foregroundStyle(.white)
                }

            if isOnline {
                Circle()
                    .fill(Color.green)
                    .frame(width: max(10, size * 0.24), height: max(10, size * 0.24))
                    .overlay(Circle().stroke(Color.black.opacity(0.25), lineWidth: 1.5))
            }
        }
    }
}
