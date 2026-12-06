const express = require('express');

const { requireAuth } = require('../middleware/auth');
const { CloudBackup } = require('../models/CloudBackup');
const { User } = require('../models/User');

const router = express.Router();

router.get('/status', requireAuth, async (req, res) => {
  try {
    const [user, backup] = await Promise.all([
      User.findById(req.userId),
      CloudBackup.findOne({ userId: req.userId }).select('uploadedAt summary'),
    ]);
    if (!user) {
      return res.status(404).json({ error: 'User not found.' });
    }
    return res.json({
      lastCloudSyncAt: backup?.uploadedAt
        ? backup.uploadedAt.toISOString()
        : user.lastCloudSyncAt
          ? user.lastCloudSyncAt.toISOString()
          : null,
      summary: backup?.summary ?? null,
    });
  } catch {
    return res.status(500).json({ error: 'Failed to check cloud sync status.' });
  }
});

router.post('/upload', requireAuth, async (req, res) => {
  try {
    const payload = req.body?.payload;
    if (!payload || typeof payload !== 'object') {
      return res.status(400).json({ error: 'Backup payload is required.' });
    }
    const summary = req.body?.summary ?? {};
    const uploadedAt = new Date();

    const backup = await CloudBackup.findOneAndUpdate(
      { userId: req.userId },
      {
        userId: req.userId,
        uploadedAt,
        summary,
        payload,
      },
      { upsert: true, new: true, setDefaultsOnInsert: true },
    );

    await User.findByIdAndUpdate(req.userId, { lastCloudSyncAt: uploadedAt });

    return res.json({
      lastCloudSyncAt: backup.uploadedAt.toISOString(),
      summary: backup.summary,
    });
  } catch {
    return res.status(500).json({ error: 'Failed to upload cloud backup.' });
  }
});

router.get('/download', requireAuth, async (req, res) => {
  try {
    const backup = await CloudBackup.findOne({ userId: req.userId });
    if (!backup) {
      return res
        .status(404)
        .json({ error: 'No cloud backup found for this account.' });
    }
    return res.json({
      lastCloudSyncAt: backup.uploadedAt.toISOString(),
      summary: backup.summary,
      payload: backup.payload,
    });
  } catch {
    return res.status(500).json({ error: 'Failed to download cloud backup.' });
  }
});

module.exports = router;
