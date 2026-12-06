const mongoose = require('mongoose');

const cloudBackupSchema = new mongoose.Schema(
  {
    userId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'User',
      required: true,
      unique: true,
      index: true,
    },
    uploadedAt: {
      type: Date,
      required: true,
      default: Date.now,
    },
    summary: {
      booksCount: { type: Number, default: 0 },
      accountsCount: { type: Number, default: 0 },
      ledgersCount: { type: Number, default: 0 },
      transactionsCount: { type: Number, default: 0 },
      budgetsCount: { type: Number, default: 0 },
      contactsCount: { type: Number, default: 0 },
      recurringRulesCount: { type: Number, default: 0 },
      accountingEntriesCount: { type: Number, default: 0 },
    },
    payload: {
      type: mongoose.Schema.Types.Mixed,
      required: true,
    },
  },
  {
    timestamps: true,
  },
);

const CloudBackup = mongoose.model('CloudBackup', cloudBackupSchema);
module.exports = { CloudBackup };
