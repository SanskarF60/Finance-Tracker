const cors = require('cors');
const dotenv = require('dotenv');
const express = require('express');
const mongoose = require('mongoose');

const { ensureDefaultAppControl } = require('./models/AppControl');
const appConfigRoutes = require('./routes/appConfig');
const authRoutes = require('./routes/auth');
const syncRoutes = require('./routes/sync');

dotenv.config();

const app = express();
const port = Number(process.env.PORT ?? 4000);

app.use(cors());
app.use(express.json({ limit: '25mb' }));

app.get(['/health', '/healthcheck'], (_req, res) => {
  res.json({
    ok: true,
    dbState: mongoose.connection.readyState,
  });
});

app.use('/api/app-config', appConfigRoutes);
app.use('/api/auth', authRoutes);
app.use('/api/sync', syncRoutes);

async function start() {
  const uri = process.env.MONGODB_URI;
  if (!uri) {
    throw new Error('MONGODB_URI is not configured in .env');
  }
  await mongoose.connect(uri);
  await ensureDefaultAppControl();
  console.log('Connected to MongoDB Atlas');
  app.listen(port, () => {
    console.log(`My Expense Book API listening on http://localhost:${port}`);
  });
}

start().catch((err) => {
  console.error('Failed to start backend server:', err);
  process.exit(1);
});
