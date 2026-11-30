import SwiftUI

struct ContentView: View {
    @StateObject private var viewModel = MessengerViewModel()
    @State private var showNewChatSheet = false
    @State private var showProfileSheet = false
    @State private var newChatTitle = ""
    @State private var editingUsername = ""

    var body: some View {
        NavigationStack {
            List {
                if let banner = viewModel.statusBanner {
                    Text(banner)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(Color.blue.gradient, in: RoundedRectangle(cornerRadius: 10))
                        .listRowSeparator(.hidden)
                        .onTapGesture { viewModel.statusBanner = nil }
                }

                ForEach(viewModel.chats) { chat in
                    NavigationLink {
                        ChatRoomView(chat: chat, viewModel: viewModel)
                    } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(Color.indigo.opacity(0.16))
                                    .frame(width: 48, height: 48)
                                Text(String(chat.title.prefix(1)).uppercased())
                                    .font(.headline.bold())
                                    .foregroundStyle(.indigo)
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(chat.title)
                                        .font(.headline)
                                        .lineLimit(1)
                                    Spacer()
                                    Text(chat.updatedAt, style: .time)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                Text(chat.lastMessagePreview)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .listStyle(.plain)
            .navigationTitle("TrollGram")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        editingUsername = viewModel.currentUser.username
                        showProfileSheet = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "person.crop.circle")
                            Text(viewModel.currentUser.username)
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        newChatTitle = ""
                        showNewChatSheet = true
                    } label: {
                        Image(systemName: "square.and.pencil")
                    }
                }
            }
            .sheet(isPresented: $showNewChatSheet) {
                NavigationStack {
                    Form {
                        Section("Новая комната") {
                            TextField("Название чата (например, Пацаны 2026)", text: $newChatTitle)
                        }
                    }
                    .navigationTitle("Создать чат")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Отмена") { showNewChatSheet = false }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Создать") {
                                viewModel.createCustomChat(title: newChatTitle)
                                showNewChatSheet = false
                            }
                            .disabled(newChatTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                }
                .presentationDetents([.medium])
            }
            .sheet(isPresented: $showProfileSheet) {
                NavigationStack {
                    Form {
                        Section("Твой профиль в TrollGram") {
                            TextField("Никнейм", text: $editingUsername)
                            Text("ID: \(viewModel.currentUser.id.prefix(8))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .navigationTitle("Профиль")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Закрыть") { showProfileSheet = false }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Сохранить") {
                                viewModel.updateUsername(editingUsername)
                                showProfileSheet = false
                            }
                        }
                    }
                }
                .presentationDetents([.medium])
            }
        }
    }
}

struct ChatRoomView: View {
    let chat: TGChat
    @ObservedObject var viewModel: MessengerViewModel

    private var messages: [TGMessage] {
        viewModel.messagesByChat[chat.id] ?? []
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(messages) { message in
                            MessageBubbleView(
                                message: message,
                                isMe: message.senderId == viewModel.currentUser.id,
                                onDoubleTap: {
                                    viewModel.toggleReaction(messageId: message.id, in: chat.id, emoji: "🔥")
                                }
                            )
                            .id(message.id)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                }
                .onChange(of: messages.count) { _, _ in
                    if let lastId = messages.last?.id {
                        withAnimation {
                            proxy.scrollTo(lastId, anchor: .bottom)
                        }
                    }
                }
            }

            Divider()

            HStack(spacing: 10) {
                TextField("Сообщение в TrollGram...", text: $viewModel.draftText, axis: .vertical)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20))
                    .lineLimit(1...4)

                Button {
                    viewModel.sendMessage(in: chat.id)
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(
                            viewModel.draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            ? Color.gray
                            : Color.indigo
                        )
                }
                .disabled(viewModel.draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.bar)
        }
        .navigationTitle(chat.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct MessageBubbleView: View {
    let message: TGMessage
    let isMe: Bool
    let onDoubleTap: () -> Void

    var body: some View {
        HStack {
            if isMe { Spacer(minLength: 48) }

            VStack(alignment: isMe ? .trailing : .leading, spacing: 4) {
                if !isMe {
                    Text(message.senderName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.indigo)
                }

                Text(message.text)
                    .font(.body)
                    .foregroundStyle(isMe ? .white : .primary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        isMe ? Color.indigo : Color(.secondarySystemBackground),
                        in: RoundedRectangle(cornerRadius: 18)
                    )
                    .onTapGesture(count: 2) {
                        onDoubleTap()
                    }

                HStack(spacing: 6) {
                    if let reaction = message.reaction {
                        Text(reaction)
                            .font(.caption)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.ultraThinMaterial, in: Capsule())
                    }

                    Text(message.timestamp, style: .time)
                        .font(.caption2)
                        .foregroundStyle(.secondary)

                    if isMe {
                        statusIcon
                    }
                }
            }

            if !isMe { Spacer(minLength: 48) }
        }
    }

    @ViewBuilder
    private var statusIcon: some View {
        switch message.deliveryState {
        case .sending:
            Image(systemName: "clock")
                .font(.caption2)
                .foregroundStyle(.secondary)
        case .sent:
            Image(systemName: "checkmark.circle.fill")
                .font(.caption2)
                .foregroundStyle(.indigo)
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.caption2)
                .foregroundStyle(.red)
        }
    }
}
