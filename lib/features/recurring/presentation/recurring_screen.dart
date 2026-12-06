import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/services/recurring_calculator.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';

class RecurringScreen extends ConsumerWidget {
  const RecurringScreen({super.key});

  String _frequencyLabel(RecurringRule rule) {
    final unit = switch (rule.frequency) {
      RecurringFrequency.daily => rule.interval == 1 ? 'day' : 'days',
      RecurringFrequency.weekly => rule.interval == 1 ? 'week' : 'weeks',
      RecurringFrequency.monthly => rule.interval == 1 ? 'month' : 'months',
      RecurringFrequency.yearly => rule.interval == 1 ? 'year' : 'years',
    };
    return rule.interval == 1 ? 'Every $unit' : 'Every ${rule.interval} $unit';
  }

  AmountTone _toneForType(TransactionType type) => switch (type) {
    TransactionType.income => AmountTone.income,
    TransactionType.expense => AmountTone.expense,
    TransactionType.transfer ||
    TransactionType.adjustment => AmountTone.transfer,
  };

  Future<void> _toggleActive(
    BuildContext context,
    WidgetRef ref,
    RecurringRule rule,
  ) async {
    final updated = rule.copyWith(
      isActive: !rule.isActive,
      updatedAt: DateTime.now().toUtc(),
    );
    await ref.read(financeStateProvider.notifier).saveRecurringRule(updated);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          updated.isActive
              ? 'Recurring rule resumed.'
              : 'Recurring rule paused.',
        ),
      ),
    );
  }

  Future<void> _deleteRule(
    BuildContext context,
    WidgetRef ref,
    RecurringRule rule,
  ) async {
    final confirmed = await AppConfirmationDialog.show(
      context,
      title: 'Delete Recurring Rule?',
      message:
          'Delete "${rule.name}"? Previously recorded transactions will remain intact.',
      confirmLabel: 'Delete',
      isDestructive: true,
    );
    if (!confirmed || !context.mounted) return;
    await ref.read(financeStateProvider.notifier).deleteRecurringRule(rule.id);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final financeAsync = ref.watch(financeStateProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final dateFmt = DateFormat.yMMMd();

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Recurring Transactions'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Upcoming'),
              Tab(text: 'Rules'),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => context.push('/recurring/new'),
          icon: const Icon(Icons.repeat_rounded),
          label: const Text('New Rule'),
        ),
        body: financeAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => AppErrorState(
            title: 'Failed to load recurring rules',
            message: '$err',
            onRetry: () => ref.read(financeStateProvider.notifier).retry(),
          ),
          data: (state) {
            if (state.recurringRules.isEmpty) {
              return AppEmptyState(
                icon: Icons.event_repeat_rounded,
                title: 'No recurring rules yet',
                description:
                    'Set up salary, rent, subscriptions, or EMI payments. Recording is confirmation-based by default.',
                actionLabel: 'Create Rule',
                onAction: () => context.push('/recurring/new'),
              );
            }

            final today = RecurringCalculator.normalizeCalendarDate(
              DateTime.now().toLocal(),
            );
            final accountMap = {for (final a in state.accounts) a.id: a};
            final ledgerMap = {for (final l in state.ledgers) l.id: l};

            final dueItems = <_DueOccurrence>[];
            final upcomingItems = <_DueOccurrence>[];

            for (final rule in state.recurringRules) {
              if (!rule.isActive) continue;
              final dueDates = RecurringCalculator.dueOccurrencesAsOf(
                rule,
                asOf: today,
              );
              for (final d in dueDates) {
                dueItems.add(_DueOccurrence(rule: rule, date: d));
              }

              final upcoming = RecurringCalculator.upcomingOccurrences(
                rule,
                count: 4,
              );
              for (final d in upcoming) {
                if (d.isAfter(today)) {
                  upcomingItems.add(_DueOccurrence(rule: rule, date: d));
                }
              }
            }

            dueItems.sort((a, b) => a.date.compareTo(b.date));
            upcomingItems.sort((a, b) => a.date.compareTo(b.date));

            final sortedRules = [...state.recurringRules]
              ..sort((a, b) {
                if (a.isActive != b.isActive) return a.isActive ? -1 : 1;
                return a.nextRunDate.compareTo(b.nextRunDate);
              });

            return TabBarView(
              children: [
                // Tab 1: Upcoming & Due
                ListView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.md,
                    AppSpacing.lg,
                    AppSpacing.xxxl + AppSpacing.xl,
                  ),
                  children: [
                    Card(
                      margin: EdgeInsets.zero,
                      color: colorScheme.surfaceContainerLow,
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Row(
                          children: [
                            Icon(
                              state.settings.autoRecordRecurringOnLaunch
                                  ? Icons.bolt_rounded
                                  : Icons.fact_check_outlined,
                              color: colorScheme.primary,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                state.settings.autoRecordRecurringOnLaunch
                                    ? 'Auto-record on app launch is enabled. Background execution while closed is not guaranteed.'
                                    : 'Confirmation-based recording is active. Review and confirm due items below.',
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Due Now (${dueItems.length})',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (dueItems.length > 1)
                          TextButton(
                            onPressed: () async {
                              await ref
                                  .read(financeStateProvider.notifier)
                                  .recordAllDueRecurringOccurrences(
                                    asOf: today,
                                  );
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Recorded ${dueItems.length} due transactions.',
                                  ),
                                ),
                              );
                            },
                            child: const Text('Confirm All'),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    if (dueItems.isEmpty)
                      const Card(
                        margin: EdgeInsets.zero,
                        child: Padding(
                          padding: EdgeInsets.all(AppSpacing.lg),
                          child: Text(
                            'No due recurring transactions right now.',
                          ),
                        ),
                      )
                    else
                      for (final item in dueItems) ...[
                        _DueOccurrenceCard(
                          item: item,
                          isOverdue: item.date.isBefore(today),
                          dateText: dateFmt.format(item.date),
                          accountName:
                              accountMap[item.rule.accountId]?.name ??
                              'Account',
                          ledgerName: item.rule.ledgerId != null
                              ? ledgerMap[item.rule.ledgerId!]?.name
                              : null,
                          tone: _toneForType(item.rule.transactionType),
                          onConfirm: () async {
                            await ref
                                .read(financeStateProvider.notifier)
                                .confirmRecurringOccurrence(
                                  rule: item.rule,
                                  dueDate: item.date,
                                );
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Recorded "${item.rule.name}".'),
                              ),
                            );
                          },
                          onSkip: () async {
                            await ref
                                .read(financeStateProvider.notifier)
                                .skipRecurringOccurrence(
                                  rule: item.rule,
                                  dueDate: item.date,
                                );
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Skipped "${item.rule.name}" for ${dateFmt.format(item.date)}.',
                                ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: AppSpacing.sm),
                      ],
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      'Upcoming Scheduled (${upcomingItems.length})',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    if (upcomingItems.isEmpty)
                      const Card(
                        margin: EdgeInsets.zero,
                        child: Padding(
                          padding: EdgeInsets.all(AppSpacing.lg),
                          child: Text('No upcoming scheduled occurrences.'),
                        ),
                      )
                    else
                      Card(
                        margin: EdgeInsets.zero,
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            for (var i = 0; i < upcomingItems.length; i++) ...[
                              if (i > 0) const Divider(height: 1),
                              ListTile(
                                title: Text(upcomingItems[i].rule.name),
                                subtitle: Text(
                                  '${dateFmt.format(upcomingItems[i].date)} • '
                                  '${_frequencyLabel(upcomingItems[i].rule)}',
                                ),
                                trailing: AmountDisplay(
                                  minorUnits: upcomingItems[i].rule.amountMinor,
                                  currencyCode:
                                      upcomingItems[i].rule.currencyCode,
                                  tone: _toneForType(
                                    upcomingItems[i].rule.transactionType,
                                  ),
                                  size: AmountSize.small,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                  ],
                ),

                // Tab 2: All Rules
                ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.md,
                    AppSpacing.lg,
                    AppSpacing.xxxl + AppSpacing.xl,
                  ),
                  itemCount: sortedRules.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.sm),
                  itemBuilder: (context, index) {
                    final rule = sortedRules[index];
                    final account = accountMap[rule.accountId];
                    final destAccount = rule.destinationAccountId != null
                        ? accountMap[rule.destinationAccountId!]
                        : null;
                    final ledger = rule.ledgerId != null
                        ? ledgerMap[rule.ledgerId!]
                        : null;

                    final subtitleParts = <String>[
                      _frequencyLabel(rule),
                      'Next: ${dateFmt.format(rule.nextRunDate)}',
                      if (ledger != null) ledger.name,
                      if (account != null && destAccount != null)
                        '${account.name} → ${destAccount.name}'
                      else if (account != null)
                        account.name,
                    ];

                    return Card(
                      margin: EdgeInsets.zero,
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          rule.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                      ),
                                      const SizedBox(width: AppSpacing.xs),
                                      AppStatusBadge(
                                        label: rule.isActive
                                            ? 'Active'
                                            : 'Paused',
                                        tone: rule.isActive
                                            ? StatusTone.income
                                            : StatusTone.warning,
                                      ),
                                    ],
                                  ),
                                ),
                                AmountDisplay(
                                  minorUnits: rule.amountMinor,
                                  currencyCode: rule.currencyCode,
                                  tone: _toneForType(rule.transactionType),
                                  size: AmountSize.medium,
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              subtitleParts.join(' • '),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                TextButton.icon(
                                  onPressed: () =>
                                      _toggleActive(context, ref, rule),
                                  icon: Icon(
                                    rule.isActive
                                        ? Icons.pause_circle_outline_rounded
                                        : Icons.play_circle_outline_rounded,
                                    size: 18,
                                  ),
                                  label: Text(
                                    rule.isActive ? 'Pause' : 'Resume',
                                  ),
                                ),
                                TextButton.icon(
                                  onPressed: () => context.push(
                                    '/recurring/edit/${rule.id}',
                                  ),
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 18,
                                  ),
                                  label: const Text('Edit'),
                                ),
                                IconButton(
                                  tooltip: 'Delete rule',
                                  onPressed: () =>
                                      _deleteRule(context, ref, rule),
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    color: colorScheme.error,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DueOccurrence {
  const _DueOccurrence({required this.rule, required this.date});

  final RecurringRule rule;
  final DateTime date;
}

class _DueOccurrenceCard extends StatelessWidget {
  const _DueOccurrenceCard({
    required this.item,
    required this.isOverdue,
    required this.dateText,
    required this.accountName,
    required this.ledgerName,
    required this.tone,
    required this.onConfirm,
    required this.onSkip,
  });

  final _DueOccurrence item;
  final bool isOverdue;
  final String dateText;
  final String accountName;
  final String? ledgerName;
  final AmountTone tone;
  final VoidCallback onConfirm;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              item.rule.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          AppStatusBadge(
                            label: isOverdue ? 'Overdue' : 'Due Today',
                            tone: isOverdue
                                ? StatusTone.expense
                                : StatusTone.warning,
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [dateText, ?ledgerName, accountName].join(' • '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                AmountDisplay(
                  minorUnits: item.rule.amountMinor,
                  currencyCode: item.rule.currencyCode,
                  tone: tone,
                  size: AmountSize.medium,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(onPressed: onSkip, child: const Text('Skip')),
                const SizedBox(width: AppSpacing.xs),
                FilledButton.icon(
                  onPressed: onConfirm,
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: const Text('Confirm & Record'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
