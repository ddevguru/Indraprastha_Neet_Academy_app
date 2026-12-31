const express = require('express');
const cors = require('cors');
const helmet = require('helmet');
const zlib = require('zlib');
const rateLimit = require('express-rate-limit');
require('dotenv').config({ path: require('path').resolve(__dirname, '../.env'), override: true });
const { ensureDatabaseSchema, loadRuntimeConfigFromDb } = require('./db');

const authRoutes = require('./routes/auth');
const contentRoutes = require('./routes/content');
const adminRoutes = require('./routes/admin');
const { logError: gcpLogError, logInfo: gcpLogInfo } = require('./services/gcp_log');

const app = express();
app.set('trust proxy', 1);

// Lightweight gzip response compression for slow mobile/hotspot networks (shrinks JSON by ~80%)
app.use((req, res, next) => {
  const acceptEnc = String(req.headers['accept-encoding'] || '');
  if (!/\bgzip\b/i.test(acceptEnc) || req.method === 'HEAD') return next();
  const origJson = res.json.bind(res);
  res.json = (payload) => {
    if (res.headersSent) return origJson(payload);
    let raw;
    try {
      raw = JSON.stringify(payload);
    } catch (_) {
      return origJson(payload);
    }
    const buf = Buffer.from(raw, 'utf8');
    if (buf.length < 1024) {
      res.setHeader('Content-Type', 'application/json; charset=utf-8');
      return res.send(buf);
    }
    return zlib.gzip(buf, { level: 6 }, (err, gz) => {
      if (err || !gz || res.headersSent) {
        return origJson(payload);
      }
      res.setHeader('Content-Encoding', 'gzip');
      res.setHeader('Vary', 'Accept-Encoding');
      res.setHeader('Content-Type', 'application/json; charset=utf-8');
      res.setHeader('Content-Length', gz.length);
      return res.send(gz);
    });
  };
  next();
});
const allowedOrigins = (process.env.CORS_ORIGINS || '')
  .split(',')
  .map((o) => o.trim())
  .filter(Boolean);
app.use(
  cors({
    origin: (origin, cb) => {
      if (!origin || allowedOrigins.length === 0 || allowedOrigins.includes(origin)) {
        return cb(null, true);
      }
      return cb(new Error('Not allowed by CORS'));
    },
    credentials: true,
  })
);
app.use(
  helmet({
    crossOriginResourcePolicy: { policy: 'cross-origin' },
    contentSecurityPolicy: false,
  })
);

// Loader.io domain verification — set LOADER_IO_TOKEN=loaderio-xxxxxxxx
// Registered before rate limit so verification always succeeds.
const loaderIoToken = (process.env.LOADER_IO_TOKEN || '').trim();
if (loaderIoToken) {
  const sendLoaderToken = (_req, res) => {
    res.type('text/plain').send(loaderIoToken);
  };
  app.get(`/${loaderIoToken}`, sendLoaderToken);
  app.get(`/${loaderIoToken}.txt`, sendLoaderToken);
}

const rateLimitWindowMs = Number(process.env.RATE_LIMIT_WINDOW_MS) || 15 * 60 * 1000;
const rateLimitMax = Number(process.env.RATE_LIMIT_MAX) || 300;
app.use(
  rateLimit({
    windowMs: rateLimitWindowMs,
    max: rateLimitMax,
    standardHeaders: true,
    legacyHeaders: false,
    skip: (req) =>
      req.path.startsWith('/api/teacher/screen-cast') ||
      req.path.startsWith('/api/admin/teachers/live-screens') ||
      req.path.includes('/live-screen'),
  })
);
app.use(express.json({ limit: '50mb' }));
app.use(express.urlencoded({ extended: true, limit: '50mb' }));
app.get('/health', (_req, res) => res.json({ ok: true }));

app.use((req, res, next) => {
  req.reqStart = Date.now();
  next();
});

app.use((req, res, next) => {
  res.on('finish', () => {
    if (res.statusCode >= 400) {
      gcpLogError('HTTP request failed', {
        method: req.method,
        path: req.originalUrl,
        statusCode: res.statusCode,
        durationMs: req.reqStart ? Date.now() - req.reqStart : null,
      });
    }
  });
  next();
});

app.use('/api/auth', authRoutes);
app.use('/api/content', contentRoutes);
app.use('/api/ai', contentRoutes);
app.use('/api/admin', adminRoutes);
app.use('/api/admin', require('./routes/adminCommunity'));
app.use('/api/community', require('./routes/community'));
app.use('/api/doubts', require('./routes/doubts'));
app.use('/api/teacher', require('./routes/teacher'));
app.use('/api/analytics', require('./routes/analytics'));
app.use('/api/ai-intelligence', require('./routes/aiIntelligenceRoutes'));
app.use('/api/analytics/ai-intelligence', require('./routes/aiIntelligenceRoutes'));
app.use('/api/streaks', require('./routes/streaks'));
app.use('/api/leaderboard', require('./routes/leaderboard'));
app.use('/api/payments', require('./routes/payments'));
app.use('/api/support', require('./routes/support'));
app.use('/api/na-ai', require('./routes/naAiRoutes'));

const logger = require('./services/logger');

app.use((err, req, res, _next) => {
  const elapsed = req.reqStart ? `${Date.now() - req.reqStart}ms` : 'n/a';
  gcpLogError('Unhandled API error', {
    method: req.method,
    path: req.originalUrl,
    elapsed,
    message: err?.message || 'Unknown error',
    stack: err?.stack,
  });

  logger.logError({
    errorType: 'UNHANDLED_EXPRESS_ERROR',
    message: err?.message || 'Unknown server error',
    stack: err?.stack,
    endpoint: req.originalUrl,
    operation: `${req.method} ${req.originalUrl}`,
    statusCode: 500,
    userId: req.user?.id || null,
  });

  if (res.headersSent) return;
  res.status(500).json({ error: 'Internal server error' });
});

const PORT = process.env.PORT || 3000;

async function startServer() {
  try {
    gcpLogInfo('Initializing database schema');
    await ensureDatabaseSchema();
    gcpLogInfo('Database schema ready');
  } catch (error) {
    gcpLogError('Database schema initialization warning (continuing server startup):', {
      message: error.message,
      stack: error.stack,
    });
    console.error('[DB_INIT_ERROR] Database schema initialization warning:', error.message);
  }

  try {
    await loadRuntimeConfigFromDb();
  } catch (cfgError) {
    console.warn('[CONFIG_INIT_WARNING] Failed to load runtime config from DB:', cfgError.message);
  }

  app.listen(PORT, () => {
    gcpLogInfo('Backend server started', { port: PORT });
    console.log(`[SERVER_START] Indraprastha NEET Academy backend server listening on port ${PORT}`);
  });
}

startServer();