import express from 'express';
import cors from 'cors';
import { createServer } from 'http';
import { Server } from 'socket.io';
import path from 'path';
import dotenv from 'dotenv';

dotenv.config();

import routes from './routes';
import { setupSocketIO } from './services/socket.service';

const app = express();
const httpServer = createServer(app);

// The portal and staff web app are served by Caddy from the same host as the
// API (FRONTEND_URL), so that is the only browser origin needed in production.
const allowedOrigins = [
  process.env.FRONTEND_URL,
  'http://localhost:5173',
  'http://localhost:3000',
].filter(Boolean) as string[];

export const io = new Server(httpServer, {
  cors: {
    origin: (origin, callback) => {
      if (!origin || !origin.includes('://') || allowedOrigins.includes(origin)) {
        callback(null, true);
      } else {
        callback(new Error('Not allowed by CORS'));
      }
    },
    methods: ['GET', 'POST'],
    credentials: true,
  },
});

app.use(cors({
  origin: (origin, callback) => {
    if (!origin || allowedOrigins.includes(origin)) {
      callback(null, true);
    } else {
      callback(new Error('Not allowed by CORS'));
    }
  },
  credentials: true,
}));

app.use(express.json({ limit: '50mb' }));
app.use(express.urlencoded({ extended: true, limit: '50mb' }));

// Static file serving for uploads
app.use('/uploads', express.static(path.join(__dirname, '../uploads')));

// API routes
app.use('/api', routes);

// Health check
app.get('/health', (_req, res) => {
  res.json({ status: 'ok', service: 'Dubyx API', version: '1.0.0', timestamp: new Date() });
});

// Errors from route handlers: answer the request instead of crashing
app.use((err: any, _req: express.Request, res: express.Response, next: express.NextFunction) => {
  if (res.headersSent) return next(err);
  if (err?.code === 'P2002') {
    const fields = Array.isArray(err.meta?.target) ? err.meta.target.join(', ') : 'value';
    return res.status(409).json({ message: `A record with this ${fields} already exists` });
  }
  if (err?.code === 'P2025') return res.status(404).json({ message: 'Record not found' });
  if (err?.name?.startsWith('Prisma')) {
    console.error(err);
    return res.status(400).json({ message: 'Invalid request' });
  }
  if (err instanceof Error) return res.status(400).json({ message: err.message });
  console.error(err);
  res.status(500).json({ message: 'Internal server error' });
});

// Last resort: log, never take the server down for one bad request
process.on('unhandledRejection', (reason) => console.error('Unhandled rejection:', reason));

// Setup Socket.IO for GPS tracking
setupSocketIO(io);

const PORT = process.env.PORT || 5000;
httpServer.listen(PORT, () => {
  console.log(`🚀 Dubyx API running on port ${PORT}`);
  console.log(`📡 Socket.IO GPS tracking active`);
  console.log(`🌍 Environment: ${process.env.NODE_ENV}`);
});

export default app;
