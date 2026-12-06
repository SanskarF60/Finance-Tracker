const express = require('express');

const { getGlobalAppControl } = require('../models/AppControl');

const router = express.Router();

router.get('/', async (_req, res) => {
  try {
    const control = await getGlobalAppControl();
    return res.json(control);
  } catch {
    return res.status(500).json({ error: 'Failed to load app status.' });
  }
});

module.exports = router;
