const bcrypt = require('bcryptjs');
const express = require('express');
const jwt = require('jsonwebtoken');

const { requireAuth } = require('../middleware/auth');
const { getGlobalAppControl } = require('../models/AppControl');
const { User } = require('../models/User');

const router = express.Router();

function serializeUser(user) {
  return {
    id: user._id.toString(),
    name: user.name,
    email: user.email,
    primaryCurrency: user.primaryCurrency,
    lastCloudSyncAt: user.lastCloudSyncAt
      ? user.lastCloudSyncAt.toISOString()
      : null,
    createdAt: user.createdAt.toISOString(),
  };
}

function issuePersistentToken(user) {
  // No expiration claim so the user stays signed in until they explicitly log out.
  return jwt.sign(
    {
      sub: user._id.toString(),
      email: user.email,
    },
    process.env.JWT_SECRET,
  );
}

router.post('/signup', async (req, res) => {
  try {
    const control = await getGlobalAppControl();
    if (!control.isAppEnabled) {
      return res.status(503).json({
        error: control.maintenanceMessage,
        isAppEnabled: false,
      });
    }
    const name = String(req.body?.name ?? '').trim();
    const email = String(req.body?.email ?? '').trim().toLowerCase();
    const password = String(req.body?.password ?? '');
    const primaryCurrency = String(req.body?.primaryCurrency ?? 'INR')
      .trim()
      .toUpperCase();

    if (!name) {
      return res.status(400).json({ error: 'Name is required.' });
    }
    if (!email.includes('@') || !email.includes('.')) {
      return res.status(400).json({ error: 'Valid email address is required.' });
    }
    if (password.length < 4) {
      return res
        .status(400)
        .json({ error: 'PIN must be at least 4 digits.' });
    }

    const existing = await User.findOne({ email });
    if (existing) {
      return res
        .status(409)
        .json({ error: 'An account with this email already exists.' });
    }

    const passwordHash = await bcrypt.hash(password, 10);
    const user = await User.create({
      name,
      email,
      passwordHash,
      primaryCurrency: primaryCurrency || 'INR',
    });

    const token = issuePersistentToken(user);
    return res.status(201).json({
      token,
      user: serializeUser(user),
    });
  } catch {
    return res.status(500).json({ error: 'Failed to create account.' });
  }
});

router.post('/login', async (req, res) => {
  try {
    const control = await getGlobalAppControl();
    if (!control.isAppEnabled) {
      return res.status(503).json({
        error: control.maintenanceMessage,
        isAppEnabled: false,
      });
    }
    const email = String(req.body?.email ?? '').trim().toLowerCase();
    const password = String(req.body?.password ?? '');

    if (!email || !password) {
      return res
        .status(400)
        .json({ error: 'Email and password are required.' });
    }

    const user = await User.findOne({ email });
    if (!user) {
      return res.status(401).json({ error: 'Invalid email or password.' });
    }

    const matches = await bcrypt.compare(password, user.passwordHash);
    if (!matches) {
      return res.status(401).json({ error: 'Invalid email or password.' });
    }

    const token = issuePersistentToken(user);
    return res.json({
      token,
      user: serializeUser(user),
    });
  } catch {
    return res.status(500).json({ error: 'Failed to log in.' });
  }
});

router.get('/me', requireAuth, async (req, res) => {
  try {
    const user = await User.findById(req.userId);
    if (!user) {
      return res.status(404).json({ error: 'User not found.' });
    }
    return res.json({ user: serializeUser(user) });
  } catch {
    return res.status(500).json({ error: 'Failed to fetch user profile.' });
  }
});

router.delete('/account', requireAuth, async (req, res) => {
  try {
    const deleted = await User.findByIdAndDelete(req.userId);
    if (!deleted) {
      return res.status(404).json({ error: 'User not found.' });
    }
    return res.json({ ok: true, message: 'Account deleted.' });
  } catch {
    return res.status(500).json({ error: 'Failed to delete account.' });
  }
});

module.exports = router;
