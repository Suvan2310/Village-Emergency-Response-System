require('dotenv').config();
const http = require('http');
const express = require('express');
const cors = require('cors');
const morgan = require('morgan');
const { Server } = require('socket.io');

const apiRoutes = require('./src/routes/api');

const app = express();
const server = http.createServer(app);

const PORT = process.env.PORT || 5000;

// Initialize Socket.io with permissive CORS for dashboard clients
const io = new Server(server, {
  cors: {
    origin: '*',
    methods: ['GET', 'POST', 'PUT', 'DELETE', 'OPTIONS']
  }
});

// Store io instance on app context for controllers to access
app.set('io', io);

// Middlewares
app.use(cors());
app.use(express.json());
app.use(express.urlencoded({ extended: true }));
app.use(morgan('dev'));

// Mount API routes under /api
app.use('/api', apiRoutes);

// Top-level route fallbacks (resolves missing base route prefix /api 404s)
const { handleAiGenerate } = require('./src/controllers/emergency_controller');
app.post('/generate', handleAiGenerate);
app.post('/api/generate', handleAiGenerate);
app.post('/consultation', handleAiGenerate);
app.post('/api/consultation', handleAiGenerate);

// Health Check & Gateway Sanity Endpoint
app.get('/health', (req, res) => {
  res.json({
    status: 'healthy',
    uptime: process.uptime(),
    activeSocketClients: io.engine.clientsCount,
    gsmGateway: 'LISTENING',
    timestamp: new Date().toISOString()
  });
});

// Socket.io Connection & Event Handling
io.on('connection', (socket) => {
  console.log(`[Socket.io] Command Dashboard Client connected: ${socket.id}`);

  // Send initial handshake with gateway status
  socket.emit('gateway_status', {
    status: 'LISTENING',
    signalDbm: -68,
    signalQuality: '94%',
    comPort: 'COM3 / ttyUSB0',
    timestamp: new Date().toISOString()
  });

  socket.on('ping_gateway', () => {
    socket.emit('gateway_pong', {
      timestamp: new Date().toISOString(),
      status: 'ONLINE'
    });
  });

  socket.on('disconnect', () => {
    console.log(`[Socket.io] Dashboard Client disconnected: ${socket.id}`);
  });
});

// Global Heartbeat Interval for GSM Gateway simulated telemetry stream
setInterval(() => {
  io.emit('gateway_heartbeat', {
    status: 'LISTENING',
    signalDbm: -65 - Math.floor(Math.random() * 8),
    timestamp: new Date().toISOString()
  });
}, 15000);

// Global Error Handler
app.use((err, req, res, next) => {
  console.error('[Server Error Handler]:', err);
  res.status(500).json({ error: 'Internal Server Error', message: err.message });
});

server.listen(PORT, () => {
  console.log(`\n======================================================`);
  console.log(`🏥 SMART RURAL EMERGENCY HOSPITAL COMMAND SERVER`);
  console.log(`🚀 HTTP & Socket.io listening on http://localhost:${PORT}`);
  console.log(`📡 Inbound GSM Endpoint: POST http://localhost:${PORT}/api/sms-inbound`);
  console.log(`🚑 Dispatch & ACK Endpoint: POST http://localhost:${PORT}/api/emergency/dispatch`);
  console.log(`======================================================\n`);
});

module.exports = { app, server, io };
