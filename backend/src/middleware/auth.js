const jwt = require('jsonwebtoken');

const { getGlobalAppControl } = require('../models/AppControl');

async function requireAuth(req, res, next) {
  const header = req.headers.authorization ?? '';
  const token = header.startsWith('Bearer ') ? header.slice(7).trim() : '';
  if (!token) {
    return res.status(401).json({ error: 'Authentication token is required.' });
  }
  try {
    const control = await getGlobalAppControl();
    if (!control.isAppEnabled) {
      return res.status(503).json({
        error: control.maintenanceMessage,
        isAppEnabled: false,
      });
    }
    const payload = jwt.verify(token, process.env.JWT_SECRET);
    req.userId = payload.sub;
    req.userEmail = payload.email;
    return next();
  } catch {
    return res.status(401).json({ error: 'Invalid authentication token.' });
  }
}

module.exports = { requireAuth };
