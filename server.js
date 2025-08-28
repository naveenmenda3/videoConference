const express = require("express");
const http = require("http");
const { Server } = require("socket.io");

const app = express();
const server = http.createServer(app);
const io = new Server(server, {
  cors: { origin: "*", methods: ["GET", "POST"] },
});

// Store pending offers for each room
const pendingOffers = new Map();

io.on("connection", (socket) => {
  console.log(" New client connected:", socket.id);

  socket.on("test-connection", (data) => {
    console.log(` Test connection from ${socket.id}: ${data.message}`);
    socket.emit('test-response', { message: 'Hello from server!' });
  });

  socket.on("create-room", (data) => {
    const { room, offer } = data;
    socket.join(room);
    console.log(` Room created: ${room} by ${socket.id}`);
    
    // Store the offer for this room
    pendingOffers.set(room, { offer, creatorId: socket.id });
    
    // Emit offer in flat shape (clients handle both flat and nested)
    socket.to(room).emit("offer", { room, sdp: offer.sdp, type: offer.type });
    console.log(` Offer sent to room ${room}`);
  });

  socket.on("join-room", ({ room }) => {
    socket.join(room);
    console.log(` Client ${socket.id} joined room ${room}`);
    
    // Check if there's a pending offer for this room
    const pendingOffer = pendingOffers.get(room);
    if (pendingOffer) {
      console.log(` Sending pending offer to new joiner ${socket.id} in room ${room}`);
      socket.emit("offer", { 
        room, 
        sdp: pendingOffer.offer.sdp, 
        type: pendingOffer.offer.type 
      });
    } else {
      console.log(`No pending offer found for room ${room}`);
    }
  });

  socket.on("answer", (data) => {
    // Accept both nested and flat forms
    const room = data.room;
    const answerObj = data.answer || data;
    const sdp = answerObj.sdp;
    const type = answerObj.type;

    console.log(` Answer received from ${socket.id} for room ${room}`);
    if (!sdp || !type) {
      console.log(`⚠ Malformed answer payload from ${socket.id}:`, data);
      return;
    }

    console.log(` Relaying answer to room ${room}`);
    socket.to(room).emit("answer", { room, sdp, type });
    // Clear the pending offer since we got an answer
    pendingOffers.delete(room);
  });

  // Legacy flat candidate event
  socket.on("candidate", (data) => {
    const { room, candidate, sdpMid, sdpMLineIndex } = data;
    console.log(` ICE candidate (legacy) sent to room ${room}`);
    socket.to(room).emit("candidate", { room, candidate, sdpMid, sdpMLineIndex });
  });

  // New normalized ice-candidate event (nested candidate object)
  socket.on("ice-candidate", (data) => {
    const room = data.room;
    const c = data.candidate || {};
    const candidate = c.candidate ?? data.candidate;
    const sdpMid = c.sdpMid ?? data.sdpMid;
    const sdpMLineIndex = c.sdpMLineIndex ?? data.sdpMLineIndex;

    console.log(` ICE candidate (nested) sent to room ${room}`);
    // Emit in both formats for maximum compatibility
    socket.to(room).emit("ice-candidate", { room, candidate: { candidate, sdpMid, sdpMLineIndex } });
    socket.to(room).emit("candidate", { room, candidate, sdpMid, sdpMLineIndex });
  });

  socket.on("disconnect", () => {
    console.log(" Client disconnected:", socket.id);
    
    // Clean up pending offers if the creator disconnects
    for (const [room, offer] of pendingOffers.entries()) {
      if (offer.creatorId === socket.id) {
        console.log(` Cleaning up pending offer for room ${room} (creator disconnected)`);
        pendingOffers.delete(room);
      }
    }
  });
});

const PORT = process.env.PORT || 5000;
server.listen(PORT, () => console.log(` Signaling server running on http://localhost:${PORT}`));
