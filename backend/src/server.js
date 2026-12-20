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

app.get(['/privacy', '/privacy-policy'], (_req, res) => {
  res.type('html').send(`<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>Privacy Policy - My Expense Book</title>
  <style>
    body { font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; max-width: 760px; margin: 40px auto; padding: 0 20px; line-height: 1.65; color: #1f2937; }
    h1, h2 { color: #111827; }
    h1 { margin-bottom: 4px; }
    .updated { color: #6b7280; font-size: 14px; margin-bottom: 28px; }
  </style>
</head>
<body>
  <h1>Privacy Policy</h1>
  <div class="updated">Last updated: December 20, 2026</div>
  <p><strong>My Expense Book</strong> ("we", "our", or "the app") respects your privacy. This Privacy Policy explains how we handle your information when you use our mobile application.</p>
  <h2>1. Information We Collect</h2>
  <ul>
    <li><strong>Account Information:</strong> When you register or sign in, we collect your name, email address, and encrypted password credentials to authenticate your account.</li>
    <li><strong>Financial Records:</strong> Your expenses, income, categories, and budgets are stored locally on your device.</li>
    <li><strong>Biometric Authentication:</strong> If you enable Fingerprint or Face ID lock, biometric verification is handled entirely by your device's operating system. We never access or store your biometric data.</li>
    <li><strong>Notifications:</strong> If you grant permission, the app schedules local reminders on your device for daily expense logging, recurring payments, and budget alerts.</li>
  </ul>
  <h2>2. How We Use Information</h2>
  <p>We use your account information solely to provide authentication and app access. We do not sell, rent, or share your personal or financial data with third-party advertisers or data brokers.</p>
  <h2>3. Data Security &amp; Retention</h2>
  <p>Passwords are securely hashed, and local app data remains on your device under your control. You may log out or delete your local data at any time from Settings.</p>
  <h2>4. Contact Us</h2>
  <p>If you have questions about this Privacy Policy or wish to request account deletion, contact us at <a href="mailto:support@f30.co.in">support@f30.co.in</a>.</p>
</body>
</html>`);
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
