const http = require("http");
const WebSocket = require("ws");

const PORT = process.env.PORT || 10000;

const server = http.createServer((req, res) => {
  res.writeHead(200, { "Content-Type": "text/plain; charset=utf-8" });
  res.end("TrollsGram WebSocket server is running");
});

const wss = new WebSocket.Server({ server });

// Карта активных клиентов: нормализованный username (без @) -> Set<WebSocket>
const clientsByHandle = new Map();

function normalizeHandle(raw) {
  if (!raw || typeof raw !== "string") return "";
  return raw
    .trim()
    .toLowerCase()
    .replace(/^@+/, "")
    .replace(/[^a-z0-9_]/g, "");
}

function registerSocket(ws, rawHandle) {
  const handle = normalizeHandle(rawHandle);
  if (!handle) return;

  if (ws._trollsHandle && ws._trollsHandle !== handle) {
    unregisterSocket(ws);
  }

  ws._trollsHandle = handle;
  if (!clientsByHandle.has(handle)) {
    clientsByHandle.set(handle, new Set());
  }
  clientsByHandle.get(handle).add(ws);
}

function unregisterSocket(ws) {
  const handle = ws._trollsHandle;
  if (!handle) return;
  const set = clientsByHandle.get(handle);
  if (set) {
    set.delete(ws);
    if (set.size === 0) {
      clientsByHandle.delete(handle);
    }
  }
  ws._trollsHandle = null;
}

function sendToHandle(targetRawHandle, payloadObj) {
  const target = normalizeHandle(targetRawHandle);
  if (!target) return false;
  const sockets = clientsByHandle.get(target);
  if (!sockets || sockets.size === 0) return false;

  const raw = JSON.stringify(payloadObj);
  let delivered = false;
  for (const client of sockets) {
    if (client.readyState === WebSocket.OPEN) {
      client.send(raw);
      delivered = true;
    }
  }
  return delivered;
}

wss.on("connection", (ws) => {
  ws.isAlive = true;
  ws.on("pong", () => {
    ws.isAlive = true;
  });

  ws.on("message", (rawData) => {
    let packet;
    try {
      packet = JSON.parse(rawData.toString("utf8"));
    } catch (_) {
      return;
    }
    if (!packet || typeof packet !== "object") return;

    const fromHandle = normalizeHandle(packet.from);
    if (fromHandle) {
      registerSocket(ws, fromHandle);
    }

    if (packet.type === "register") {
      registerSocket(ws, packet.from);
      ws.send(
        JSON.stringify({
          type: "registered",
          handle: ws._trollsHandle ? `@${ws._trollsHandle}` : "",
          onlineCount: clientsByHandle.size
        })
      );
      return;
    }

    if (packet.type === "message") {
      const toHandle = normalizeHandle(packet.to);
      const text = typeof packet.text === "string" ? packet.text.trim() : "";
      if (!toHandle || !text || !ws._trollsHandle) return;

      const outgoing = {
        type: "message",
        from: `@${ws._trollsHandle}`,
        senderName:
          typeof packet.senderName === "string" && packet.senderName.trim()
            ? packet.senderName.trim()
            : `@${ws._trollsHandle}`,
        to: `@${toHandle}`,
        text: text
      };

      const delivered = sendToHandle(toHandle, outgoing);
      ws.send(
        JSON.stringify({
          type: "delivery_status",
          to: `@${toHandle}`,
          delivered: delivered
        })
      );
      return;
    }

    if (packet.type === "typing") {
      const toHandle = normalizeHandle(packet.to);
      if (!toHandle || !ws._trollsHandle) return;
      sendToHandle(toHandle, {
        type: "typing",
        from: `@${ws._trollsHandle}`,
        to: `@${toHandle}`
      });
    }
  });

  ws.on("close", () => {
    unregisterSocket(ws);
  });

  ws.on("error", () => {
    unregisterSocket(ws);
  });
});

const pingInterval = setInterval(() => {
  wss.clients.forEach((ws) => {
    if (ws.isAlive === false) {
      unregisterSocket(ws);
      return ws.terminate();
    }
    ws.isAlive = false;
    ws.ping();
  });
}, 25000);

wss.on("close", () => {
  clearInterval(pingInterval);
});

server.listen(PORT, () => {
  console.log(`TrollsGram server listening on port ${PORT}`);
});
