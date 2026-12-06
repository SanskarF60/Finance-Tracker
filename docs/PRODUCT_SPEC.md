# Product Specification — My Expense Book

## Overview

**My Expense Book** (temporary name) is an offline-first personal and business finance tracker for iOS and Android built with Flutter and Dart.

## Core Principles

- **Offline-first & private:** All financial data is stored in private local JSON files on-device. No backend, remote API, authentication server, analytics, telemetry, or advertisements.
- **Fast, minimal UX:** Inspired by Tappy's speed—fewer taps to log expenses, minimal required fields, optional advanced fields, no forced onboarding or account creation.
- **Strict financial correctness:**
  - Monetary amounts use integer minor currency units (no floating-point math).
  - Income increases account balance; Expense decreases account balance.
  - Transfers move money between accounts and do not count as income or expense.
  - Nested ledger spending rolls up to ancestor ledgers.
  - Each transaction is counted exactly once in reports; parent and child budgets are never double-counted.
  - Account opening balances are not income; budget allocations are not financial transactions.
  - Balance sheet figures derive from actual accounting records, not expense budgets.
  - One active currency per finance book in the initial release; historical monetary values are never silently converted.

## Functional Scope (High-Level)

- **Hierarchical Ledgers & Sub-ledgers:** Organize categories and sub-categories with rollup totals.
- **Accounts:** Track cash, bank, card, or business accounts with opening balances and transfers.
- **Transactions:** Fast entry for Income, Expense, and Transfer via quick sheet.
- **Budgets:** Period-based budget targets without double-counting nested budgets.
- **Projects:** Optional project tagging/tracking for business or personal initiatives.
- **Reports:** Cash flow, ledger breakdowns, and balance sheet derived from recorded accounting data.

## Navigation Structure

Bottom navigation tabs:
1. **Home**
2. **Activity**
3. **Add** (opens quick transaction sheet)
4. **Ledgers**
5. **Reports**
