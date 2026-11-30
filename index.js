const http = require("http");
const WebSocket = require("ws");

const PORT = process.env.PORT || 8080;

const server = http.createServer((req, res) => {
  res.writeHead(200, { "Content-Type": "text/plain; charset=utf-8" });
  res.end("TrollsGram WebSocket server is running");
});

const wss = new WebSocket.Server({ server });

// Храним последние 100 сообщений по chatId
const historyByChat = new Map();

function saveHistory(msg) {
  if (!msg || !msg.chatId) return;
  const current = historyByChat.get(msg.chatId) || [];
  current.push(msg);
  if (current.length > 100) {
    current.shift();
  }
  historyByChat.set(msg.chatId, current);
}

wss.on("connection", (ws) => {
  // Отправляем историю при подключении нового клиента
  const initialHistory = [];
  for (const msgs of historyByChat.values()) {
    initialHistory.push(...msgs);
  }
  if (initialHistory.length > 0) {
    ws.send(JSON.stringify({ type: "history", messages: initialHistory }));
  }

  ws.on("message", (rawData) => {
    try {
      const parsed = JSON.parse(rawData.toString());

      // Ожидаем объект сообщения TGMessage (с полями id, chatId, senderId, senderName, text, timestamp)
      if (parsed && parsed.text && parsed.chatId) {
        const message = {
          ...parsed,
          deliveryState: "sent",
        };
        saveHistory(message);

        const payload = JSON.stringify({
          type: "message",
          message,
        });

        for (const client of wss.clients) {
          if (client.readyState === WebSocket.OPEN) {
            client.send(payload);
          }
        }
      }
    } catch (err) {
      console.error("Invalid message payload:", err.message);
    }
  });
});

server.listen(PORT, () => {
  console.log(`TrollsGram server listening on port ${PORT}`);
});
