const mongoose = require('mongoose');

const appControlSchema = new mongoose.Schema(
  {
    key: {
      type: String,
      required: true,
      unique: true,
      default: 'global',
    },
    isAppEnabled: {
      type: Boolean,
      required: true,
      default: true,
    },
    maintenanceMessage: {
      type: String,
      default: 'This application is currently unavailable. Please try again later.',
    },
  },
  {
    timestamps: true,
  },
);

const AppControl = mongoose.model('AppControl', appControlSchema);

async function ensureDefaultAppControl() {
  await AppControl.findOneAndUpdate(
    { key: 'global' },
    {
      $setOnInsert: {
        key: 'global',
        isAppEnabled: true,
        maintenanceMessage:
          'This application is currently unavailable. Please try again later.',
      },
    },
    { upsert: true, new: true },
  );
}

async function getGlobalAppControl() {
  const doc = await AppControl.findOne({ key: 'global' });
  if (!doc) {
    return {
      isAppEnabled: true,
      maintenanceMessage:
        'This application is currently unavailable. Please try again later.',
      updatedAt: null,
    };
  }
  return {
    isAppEnabled: doc.isAppEnabled !== false,
    maintenanceMessage:
      doc.maintenanceMessage ||
      'This application is currently unavailable. Please try again later.',
    updatedAt: doc.updatedAt ? doc.updatedAt.toISOString() : null,
  };
}

module.exports = {
  AppControl,
  ensureDefaultAppControl,
  getGlobalAppControl,
};
