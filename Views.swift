import SwiftUI

struct TrollsGramRootView: View {
    @EnvironmentObject var vm: MessengerViewModel
    @State private var tab: Int = 0

    var body: some View {
        ZStack(alignment: .top) {
            TabView(selection: $tab) {
                TGChatsListView(onSwitchTab: { tab = $0 })
                    .tabItem {
                        Label("Чаты", systemImage: "message.fill")
                    }
                    .tag(0)

                TGCallsListView()
                    .tabItem {
                        Label("Звонки", systemImage: "phone.fill")
                    }
                    .tag(1)

                TGSettingsRootView()
                    .tabItem {
                        Label("Настройки", systemImage: "gearshape.fill")
                    }
                    .tag(2)
            }
            .tint(vm.settings.accent.color)
            .preferredColorScheme(vm.settings.theme.isDark ? .dark : .light)

            if let notice = vm.bannerNotice {
                Text(notice)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(vm.settings.accent.color))
                    .padding(.top, 10)
            }
        }
        .fullScreenCover(item: $vm.activeCallPeer) { peer in
            TGActiveCallView(peer: peer)
        }
    }
}

// MARK: - Список чатов (стиль Telegram, название TrollsGram)

struct TGChatsListView: View {
    @EnvironmentObject var vm: MessengerViewModel
    let onSwitchTab: (Int) -> Void

    @State private var openChatID: UUID?
    @State private var showByUsernameSheet = false

    var body: some View {
        NavigationStack {
            ZStack {
                vm.settings.theme.bg.ignoresSafeArea()

                VStack(spacing: 0) {
                    // Строка поиска как в TG
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(vm.settings.theme.textSecondary)
                        TextField("Поиск", text: $vm.searchText)
                            .foregroundStyle(vm.settings.theme.textPrimary)
                        if !vm.searchText.isEmpty {
                            Button {
                                vm.searchText = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(vm.settings.theme.textSecondary)
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 11).fill(vm.settings.theme.surface))
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 10)

                    // Статус сети и твой @username
                    HStack(spacing: 8) {
                        Circle()
                            .fill(vm.transport.status == .online ? Color.green : Color.orange)
                            .frame(width: 7, height: 7)
                        Text(vm.transport.status.rawValue)
                            .font(.caption)
                            .foregroundStyle(vm.settings.theme.textSecondary)
                        Spacer()
                        Text("Ваш юз: \(vm.account.handleWithAt)")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(vm.settings.accent.color)
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)

                    if vm.visibleChats.isEmpty {
                        VStack(spacing: 14) {
                            Spacer()
                            Image(systemName: "at.circle")
                                .font(.system(size: 44))
                                .foregroundStyle(vm.settings.accent.color)
                            Text("Чатов пока нет")
                                .font(.headline)
                                .foregroundStyle(vm.settings.theme.textPrimary)
                            Text("Введите @username друга, чтобы открыть чат и написать ему.")
                                .font(.subheadline)
                                .foregroundStyle(vm.settings.theme.textSecondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 32)

                            Button {
                                showByUsernameSheet = true
                            } label: {
                                Text("Написать по @username")
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 20)
                                    .padding(.vertical, 12)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(vm.settings.accent.color)
                            Spacer()
                        }
                    } else {
                        List {
                            ForEach(vm.visibleChats) { chat in
                                Button {
                                    vm.markRead(chat.id)
                                    openChatID = chat.id
                                } label: {
                                    TGChatRow(chat: chat)
                                }
                                .buttonStyle(.plain)
                                .listRowBackground(vm.settings.theme.bg)
                                .listRowSeparatorTint(vm.settings.theme.divider)
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button(role: .destructive) {
                                        vm.deleteChat(chat.id)
                                    } label: {
                                        Label("Удалить", systemImage: "trash")
                                    }
                                    Button {
                                        vm.toggleMute(chat.id)
                                    } label: {
                                        Label(chat.isMuted ? "Звук" : "Без звука", systemImage: "bell.slash")
                                    }
                                    .tint(.gray)
                                }
                                .swipeActions(edge: .leading, allowsFullSwipe: false) {
                                    Button {
                                        vm.togglePin(chat.id)
                                    } label: {
                                        Label(chat.isPinned ? "Открепить" : "Закрепить", systemImage: "pin")
                                    }
                                    .tint(vm.settings.accent.color)
                                }
                            }
                        }
                        .listStyle(.plain)
                        .scrollContentBackground(.hidden)
                    }
                }
            }
            .navigationTitle("TrollsGram")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showByUsernameSheet = true
                    } label: {
                        Image(systemName: "square.and.pencil")
                            .foregroundStyle(vm.settings.accent.color)
                    }
                }
            }
            .navigationDestination(item: $openChatID) { cid in
                TGChatScreen(chatID: cid)
            }
            .sheet(isPresented: $showByUsernameSheet) {
                TGOpenByUsernameSheet { createdID in
                    openChatID = createdID
                }
            }
        }
    }
}

struct TGChatRow: View {
    @EnvironmentObject var vm: MessengerViewModel
    let chat: TGChat

    var body: some View {
        HStack(spacing: 12) {
            TGAvatarView(
                symbol: chat.peer.avatarSymbol,
                hue: chat.peer.hue,
                size: vm.settings.compactRows ? 46 : 54,
                online: chat.peer.isOnline && vm.settings.showOnlineStatus
            )

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(chat.peer.title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(vm.settings.theme.textPrimary)
                        .lineLimit(1)
                    Text(chat.peer.handleWithAt)
                        .font(.caption)
                        .foregroundStyle(vm.settings.theme.textSecondary)
                        .lineLimit(1)
                    if chat.isMuted {
                        Image(systemName: "speaker.slash.fill")
                            .font(.caption2)
                            .foregroundStyle(vm.settings.theme.textSecondary)
                    }
                    Spacer()
                    if chat.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.caption2)
                            .foregroundStyle(vm.settings.theme.textSecondary)
                    }
                    if let last = chat.messages.last {
                        Text(last.timeLabel)
                            .font(.caption)
                            .foregroundStyle(vm.settings.theme.textSecondary)
                    }
                }

                HStack(spacing: 6) {
                    if vm.typingHandles.contains(vm.normalizeHandle(chat.peer.username)) {
                        Text("печатает...")
                            .font(.subheadline)
                            .foregroundStyle(vm.settings.accent.color)
                    } else {
                        Text(chat.previewText)
                            .font(.subheadline)
                            .foregroundStyle(vm.settings.theme.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    if chat.unread > 0 {
                        Text("\(chat.unread)")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(vm.settings.accent.color))
                    }
                }
            }
        }
        .padding(.vertical, vm.settings.compactRows ? 4 : 8)
        .padding(.horizontal, 4)
    }
}

struct TGOpenByUsernameSheet: View {
    @EnvironmentObject var vm: MessengerViewModel
    let onCreated: (UUID) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var handleInput = ""
    @State private var titleInput = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Чат по @username") {
                    TextField("@username", text: $handleInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Имя (необязательно)", text: $titleInput)
                }

                Section {
                    Button("Открыть чат") {
                        let clean = vm.normalizeHandle(handleInput)
                        guard !clean.isEmpty, !handleInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                        if let chat = vm.openOrCreateChat(username: clean, title: titleInput) {
                            dismiss()
                            onCreated(chat.id)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("Новый чат")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Отмена") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Экран чата

struct TGChatScreen: View {
    @EnvironmentObject var vm: MessengerViewModel
    let chatID: UUID

    @State private var draft = ""
    @State private var showPeerProfile = false

    private var chat: TGChat? {
        vm.chats.first { $0.id == chatID }
    }

    var body: some View {
        ZStack {
            vm.settings.theme.bg.ignoresSafeArea()

            if let chat {
                VStack(spacing: 0) {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(spacing: 8) {
                                ForEach(chat.messages) { msg in
                                    TGBubble(
                                        message: msg,
                                        peer: chat.peer,
                                        showAvatar: vm.settings.showChatAvatars
                                    )
                                    .id(msg.id)
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                        }
                        .onChange(of: chat.messages.count) { _, _ in
                            if let lastID = chat.messages.last?.id {
                                withAnimation {
                                    proxy.scrollTo(lastID, anchor: .bottom)
                                }
                            }
                        }
                    }

                    Divider().overlay(vm.settings.theme.divider)

                    HStack(spacing: 10) {
                        TextField("Сообщение", text: $draft, axis: .vertical)
                            .lineLimit(1...5)
                            .font(.system(size: vm.settings.fontSize))
                            .foregroundStyle(vm.settings.theme.textPrimary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 20).fill(vm.settings.theme.surface))
                            .onChange(of: draft) { _, val in
                                if !val.isEmpty {
                                    vm.sendTyping(toHandle: chat.peer.handleWithAt)
                                }
                            }

                        Button {
                            let text = draft
                            draft = ""
                            vm.sendMessage(text: text, chatID: chat.id)
                        } label: {
                            Image(systemName: "arrow.up")
                                .font(.body.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(width: 38, height: 38)
                                .background(Circle().fill(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.gray.opacity(0.45) : vm.settings.accent.color))
                        }
                        .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(vm.settings.theme.bg)
                }
                .navigationTitle(chat.peer.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button {
                            vm.startCall(peer: chat.peer, video: false)
                        } label: {
                            Image(systemName: "phone")
                                .foregroundStyle(vm.settings.accent.color)
                        }
                        Button {
                            showPeerProfile = true
                        } label: {
                            TGAvatarView(symbol: chat.peer.avatarSymbol, hue: chat.peer.hue, size: 30, online: false)
                        }
                    }
                }
                .sheet(isPresented: $showPeerProfile) {
                    TGPeerDetailSheet(peer: chat.peer, chatID: chat.id)
                }
            }
        }
    }
}

struct TGBubble: View {
    @EnvironmentObject var vm: MessengerViewModel
    let message: TGMessage
    let peer: TGPeer
    let showAvatar: Bool

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if !message.isOutgoing && showAvatar {
                TGAvatarView(symbol: peer.avatarSymbol, hue: peer.hue, size: 28, online: false)
            }
            if message.isOutgoing {
                Spacer(minLength: 52)
            }

            HStack(alignment: .bottom, spacing: 6) {
                Text(message.text)
                    .font(.system(size: vm.settings.fontSize))
                    .foregroundStyle(message.isOutgoing ? .white : vm.settings.theme.textPrimary)

                HStack(spacing: 3) {
                    Text(message.timeLabel)
                        .font(.caption2)
                        .foregroundStyle(message.isOutgoing ? .white.opacity(0.75) : vm.settings.theme.textSecondary)
                    if message.isOutgoing {
                        Image(systemName: message.isDelivered ? "checkmark" : "clock")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.8))
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: vm.settings.bubbleRadius.value)
                    .fill(message.isOutgoing ? vm.settings.accent.color : vm.settings.theme.incomingBubble)
            )

            if !message.isOutgoing {
                Spacer(minLength: 52)
            }
        }
    }
}

struct TGPeerDetailSheet: View {
    @EnvironmentObject var vm: MessengerViewModel
    let peer: TGPeer
    let chatID: UUID
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        TGAvatarView(symbol: peer.avatarSymbol, hue: peer.hue, size: 64, online: peer.isOnline)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(peer.title)
                                .font(.title3.weight(.semibold))
                            Text(peer.handleWithAt)
                                .font(.subheadline)
                                .foregroundStyle(vm.settings.accent.color)
                        }
                    }
                    .padding(.vertical, 6)
                }

                Section("О себе") {
                    Text(peer.bio)
                        .foregroundStyle(.secondary)
                }

                Section {
                    Button("Аудиозвонок") {
                        dismiss()
                        vm.startCall(peer: peer, video: false)
                    }
                    Button("Видеозвонок") {
                        dismiss()
                        vm.startCall(peer: peer, video: true)
                    }
                    Button("Удалить чат", role: .destructive) {
                        vm.deleteChat(chatID)
                        dismiss()
                    }
                }
            }
            .navigationTitle("Информация")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Звонки

struct TGCallsListView: View {
    @EnvironmentObject var vm: MessengerViewModel

    var body: some View {
        NavigationStack {
            ZStack {
                vm.settings.theme.bg.ignoresSafeArea()

                if vm.calls.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "phone.arrow.up.right")
                            .font(.system(size: 38))
                            .foregroundStyle(vm.settings.theme.textSecondary)
                        Text("История звонков пуста")
                            .font(.headline)
                            .foregroundStyle(vm.settings.theme.textPrimary)
                        Text("Звонки можно начать из любого чата или карточки пользователя.")
                            .font(.subheadline)
                            .foregroundStyle(vm.settings.theme.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 36)
                    }
                } else {
                    List(vm.calls) { call in
                        HStack(spacing: 12) {
                            TGAvatarView(symbol: call.peer.avatarSymbol, hue: call.peer.hue, size: 46, online: false)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(call.peer.title)
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(vm.settings.theme.textPrimary)
                                Text("\(call.isOutgoing ? "Исходящий" : "Входящий") • \(call.durationText)")
                                    .font(.caption)
                                    .foregroundStyle(vm.settings.theme.textSecondary)
                            }
                            Spacer()
                            Button {
                                vm.startCall(peer: call.peer, video: call.isVideo)
                            } label: {
                                Image(systemName: call.isVideo ? "video" : "phone")
                                    .foregroundStyle(vm.settings.accent.color)
                            }
                        }
                        .listRowBackground(vm.settings.theme.bg)
                        .listRowSeparatorTint(vm.settings.theme.divider)
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("Звонки")
        }
    }
}

struct TGActiveCallView: View {
    @EnvironmentObject var vm: MessengerViewModel
    let peer: TGPeer

    var body: some View {
        ZStack {
            vm.settings.theme.bg.ignoresSafeArea()

            VStack(spacing: 24) {
                Spacer()
                TGAvatarView(symbol: peer.avatarSymbol, hue: peer.hue, size: 104, online: false)
                Text(peer.title)
                    .font(.title.weight(.semibold))
                    .foregroundStyle(vm.settings.theme.textPrimary)
                Text(peer.handleWithAt)
                    .font(.subheadline)
                    .foregroundStyle(vm.settings.theme.textSecondary)
                Text(String(format: "%02d:%02d", vm.activeCallSec / 60, vm.activeCallSec % 60))
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(vm.settings.accent.color)

                Spacer()

                HStack(spacing: 32) {
                    Button {
                        vm.callMuted.toggle()
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: vm.callMuted ? "mic.slash.fill" : "mic.fill")
                                .font(.title3)
                                .frame(width: 56, height: 56)
                                .background(Circle().fill(vm.settings.theme.surface))
                            Text("Микрофон").font(.caption)
                        }
                        .foregroundStyle(vm.settings.theme.textPrimary)
                    }

                    Button {
                        vm.callSpeaker.toggle()
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: vm.callSpeaker ? "speaker.wave.3.fill" : "speaker.fill")
                                .font(.title3)
                                .frame(width: 56, height: 56)
                                .background(Circle().fill(vm.settings.theme.surface))
                            Text("Динамик").font(.caption)
                        }
                        .foregroundStyle(vm.settings.theme.textPrimary)
                    }
                }

                Button {
                    vm.finishCall()
                } label: {
                    Image(systemName: "phone.down.fill")
                        .font(.title2)
                        .foregroundStyle(.white)
                        .frame(width: 64, height: 64)
                        .background(Circle().fill(Color.red))
                }
                .padding(.bottom, 36)
            }
        }
    }
}

// MARK: - Профиль и настройки (стиль Telegram)

struct TGSettingsRootView: View {
    @EnvironmentObject var vm: MessengerViewModel
    @State private var showEditProfile = false

    var body: some View {
        NavigationStack {
            List {
                // Шапка профиля как в Telegram
                Section {
                    HStack(spacing: 14) {
                        TGAvatarView(
                            symbol: vm.account.avatarSymbol,
                            hue: vm.account.avatarHue,
                            size: 66,
                            online: vm.settings.showOnlineStatus
                        )
                        VStack(alignment: .leading, spacing: 3) {
                            Text(vm.account.fullName)
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(vm.settings.theme.textPrimary)
                            Text(vm.account.handleWithAt)
                                .font(.subheadline)
                                .foregroundStyle(vm.settings.theme.textSecondary)
                            Text(vm.account.bio)
                                .font(.caption)
                                .foregroundStyle(vm.settings.theme.textSecondary)
                                .lineLimit(2)
                        }
                        Spacer()
                        Button("Изм.") {
                            showEditProfile = true
                        }
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(vm.settings.accent.color)
                    }
                    .padding(.vertical, 6)
                }

                Section("Оформление и чат") {
                    Picker("Тема", selection: $vm.settings.theme) {
                        ForEach(TGThemeStyle.allCases) { t in
                            Text(t.rawValue).tag(t)
                        }
                    }
                    .onChange(of: vm.settings.theme) { _, _ in vm.persist() }

                    Picker("Акцент", selection: $vm.settings.accent) {
                        ForEach(TGAccent.allCases) { a in
                            Text(a.rawValue).tag(a)
                        }
                    }
                    .onChange(of: vm.settings.accent) { _, _ in vm.persist() }

                    Picker("Углы сообщений", selection: $vm.settings.bubbleRadius) {
                        ForEach(TGBubbleRadius.allCases) { r in
                            Text(r.rawValue).tag(r)
                        }
                    }
                    .onChange(of: vm.settings.bubbleRadius) { _, _ in vm.persist() }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Размер шрифта")
                            Spacer()
                            Text("\(Int(vm.settings.fontSize)) pt")
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $vm.settings.fontSize, in: 13...21, step: 1)
                            .onChange(of: vm.settings.fontSize) { _, _ in vm.persist() }
                    }

                    Toggle("Аватарки в сообщениях", isOn: $vm.settings.showChatAvatars)
                        .onChange(of: vm.settings.showChatAvatars) { _, _ in vm.persist() }

                    Toggle("Компактный список чатов", isOn: $vm.settings.compactRows)
                        .onChange(of: vm.settings.compactRows) { _, _ in vm.persist() }
                }

                Section("Приватность и сеть") {
                    Toggle("Показывать статус в сети", isOn: $vm.settings.showOnlineStatus)
                        .onChange(of: vm.settings.showOnlineStatus) { _, _ in vm.persist() }

                    Toggle("Автопереподключение", isOn: $vm.settings.autoReconnect)
                        .onChange(of: vm.settings.autoReconnect) { _, _ in vm.syncTransport() }

                    TextField("Сервер WebSocket", text: $vm.settings.serverURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onSubmit {
                            vm.syncTransport()
                        }

                    HStack {
                        Text("Состояние")
                        Spacer()
                        Text(vm.transport.status.rawValue)
                            .foregroundStyle(vm.transport.status == .online ? .green : .orange)
                    }

                    HStack {
                        Text("Последняя активность")
                        Spacer()
                        Text(vm.transport.lastActivityTime)
                            .foregroundStyle(.secondary)
                    }

                    Button("Переподключиться сейчас") {
                        vm.syncTransport()
                    }
                }

                Section("Данные") {
                    Button("Очистить чаты и звонки", role: .destructive) {
                        vm.clearAllHistory()
                    }
                }
            }
            .navigationTitle("Настройки")
            .sheet(isPresented: $showEditProfile) {
                TGEditProfileSheet()
            }
        }
    }
}

struct TGEditProfileSheet: View {
    @EnvironmentObject var vm: MessengerViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var surname = ""
    @State private var username = ""
    @State private var bio = ""
    @State private var symbol = "paperplane.fill"
    @State private var hue = 0.58

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Spacer()
                        TGAvatarView(symbol: symbol, hue: hue, size: 84, online: false)
                        Spacer()
                    }
                    .padding(.vertical, 6)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(vm.avatarSymbols, id: \.self) { sym in
                                Button {
                                    symbol = sym
                                } label: {
                                    Image(systemName: sym)
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(symbol == sym ? .white : vm.settings.accent.color)
                                        .frame(width: 40, height: 40)
                                        .background(Circle().fill(symbol == sym ? vm.settings.accent.color : vm.settings.accent.color.opacity(0.14)))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }

                    Slider(value: $hue, in: 0...1)
                }

                Section("Имя и фамилия") {
                    TextField("Имя", text: $name)
                    TextField("Фамилия", text: $surname)
                }

                Section("О себе") {
                    TextField("Расскажите о себе", text: $bio, axis: .vertical)
                        .lineLimit(2...4)
                }

                Section("Имя пользователя") {
                    TextField("@username", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            }
            .navigationTitle("Изменить профиль")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                name = vm.account.name
                surname = vm.account.surname
                username = vm.account.handleWithAt
                bio = vm.account.bio
                symbol = vm.account.avatarSymbol
                hue = vm.account.avatarHue
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Сохранить") {
                        vm.account.name = name
                        vm.account.surname = surname
                        vm.account.username = "@\(vm.normalizeHandle(username))"
                        vm.account.bio = bio
                        vm.account.avatarSymbol = symbol
                        vm.account.avatarHue = hue
                        vm.syncTransport()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}

struct TGAvatarView: View {
    let symbol: String
    let hue: Double
    let size: CGFloat
    let online: Bool

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(hue: hue, saturation: 0.68, brightness: 0.85),
                            Color(hue: (hue + 0.10).truncatingRemainder(dividingBy: 1.0), saturation: 0.74, brightness: 0.70)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: size, height: size)
                .overlay {
                    Image(systemName: symbol)
                        .font(.system(size: size * 0.42, weight: .semibold))
                        .foregroundStyle(.white)
                }

            if online {
                Circle()
                    .fill(Color.green)
                    .frame(width: max(10, size * 0.22), height: max(10, size * 0.22))
                    .overlay(Circle().stroke(Color.black.opacity(0.35), lineWidth: 1.5))
            }
        }
    }
}
