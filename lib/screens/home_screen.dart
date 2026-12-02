import 'dart:convert';

import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/transaction.dart';
import '../services/reminder_service.dart';
import '../state/providers.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/sync_badge.dart';
import '../widgets/transaction_tile.dart';
import 'claims_screen.dart';
import 'commission_screen.dart';
import 'transaction_detail_screen.dart';
import 'transaction_form_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({
    super.key,
    this.onOpenTransactions,
    this.onOpenReminders,
  });

  final VoidCallback? onOpenTransactions;
  final VoidCallback? onOpenReminders;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncTransactions = ref.watch(transactionsProvider);
    final settings = ref.watch(settingsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            _LogoMark(),
            SizedBox(width: 10),
            Text('SmartPayLA'),
          ],
        ),
        actions: [
          const SyncBadge(),
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => ref.read(transactionsProvider.notifier).refresh(),
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: asyncTransactions.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Could not load your ledger',
          message: '$error',
          action: FilledButton(
            onPressed: () => ref.read(transactionsProvider.notifier).refresh(),
            child: const Text('Try again'),
          ),
        ),
        data: (transactions) => _HomeContent(
          transactions: transactions,
          commissionRate: settings.commissionRate,
          onRefresh: () => ref.read(transactionsProvider.notifier).refresh(),
          onOpenTransactions: onOpenTransactions,
          onOpenReminders: onOpenReminders,
        ),
      ),
    );
  }
}

class _HomeContent extends ConsumerWidget {
  const _HomeContent({
    required this.transactions,
    required this.commissionRate,
    required this.onRefresh,
    this.onOpenTransactions,
    this.onOpenReminders,
  });

  final List<Transaction> transactions;
  final double commissionRate;
  final Future<void> Function() onRefresh;
  final VoidCallback? onOpenTransactions;
  final VoidCallback? onOpenReminders;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = ref.watch(dashboardMonthProvider);

    // Outstanding is a stock: it does not belong to a month, so it always covers
    // every open bill. Collected and commission are flows, so they follow the
    // selected period.
    final open = transactions.where((t) => t.isOpen).toList();
    final inPeriod = transactions.where((t) {
      if (month == null) return true;
      final bill = t.billDate;
      return bill.year == month.year && bill.month == month.month;
    }).toList();
    final paid = inPeriod.where((t) => t.isPaid).toList();

    final outstanding = open.fold<double>(0, (sum, t) => sum + t.balanceDue);
    final collected = paid.fold<double>(0, (sum, t) => sum + t.totalAmount);
    final commission =
        paid.fold<double>(0, (sum, t) => sum + t.totalAmount * commissionRate);

    final aging = <AgingBucket, double>{
      AgingBucket.current: 0,
      AgingBucket.days31to60: 0,
      AgingBucket.days60plus: 0,
    };
    for (final t in open) {
      aging[t.agingBucket] = (aging[t.agingBucket] ?? 0) + t.balanceDue;
    }

    // "Recent" is not a flow measure: it means the bills touched last, so it
    // must not disappear when the month selector points at an empty month.
    final recent = (List<Transaction>.from(transactions)
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt)))
        .take(3)
        .toList();
    final monthLabel =
        month == null ? null : DateFormat('MMMM yyyy').format(month);

    return PageWidth(
      child: RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            const _Greeting(),
            const SizedBox(height: 12),
            _MonthBar(
              month: month,
              onTap: () => _pickMonth(context, ref),
            ),
            const SizedBox(height: 14),
            _OutstandingCard(
              amount: outstanding,
              openCount: open.length,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _StatCard(
                    label: 'Commission earned',
                    value: money(commission),
                    hint: month == null
                        ? '${percent(commissionRate)} on paid sales, all time'
                        : '${percent(commissionRate)} on ${_monthName(month)} sales',
                    icon: Icons.percent_rounded,
                    accent: AppColors.green,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const CommissionScreen(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatCard(
                    label: 'Collected',
                    value: money(collected),
                    hint: month == null
                        ? '${paid.length} paid transactions, all time'
                        : '${paid.length} paid in ${_monthName(month)}',
                    icon: Icons.check_circle_outline_rounded,
                    accent: AppColors.blue,
                    onTap: () => _pickMonth(context, ref),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            const SectionHeader(title: 'Debt aging'),
            _AgingCard(aging: aging, total: outstanding),
            const SizedBox(height: 22),
            _AiInsightCard(transactions: transactions),
            const _PendingClaimsBanner(),
            const SectionHeader(title: 'Quick actions'),
            
            Row(
              children: [
                Expanded(
                  child: _QuickAction(
                    icon: Icons.add_rounded,
                    label: 'New transaction',
                    filled: true,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const TransactionFormScreen(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _QuickAction(
                    icon: Icons.auto_awesome_rounded,
                    label: 'AI reminder',
                    onTap: onOpenReminders ?? () {},
                  ),
                ),
              ],
            ),
            
            const SizedBox(height: 22),
            if (monthLabel != null &&
                inPeriod.isEmpty &&
                transactions.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'No bills dated $monthLabel. The collected and '
                        'commission figures above follow that month; the list '
                        'below is the latest bills from every month.',
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.35,
                          color: Theme.of(context)
                              .colorScheme
                              .onSurfaceVariant,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => ref
                          .read(dashboardMonthProvider.notifier)
                          .state = null,
                      child: const Text('All months',
                          style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            SectionHeader(
              title: 'Recent transactions',
              actionLabel: transactions.isEmpty ? null : 'See all',
              onAction: onOpenTransactions ??
                  () => ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                              'Open the Transactions tab to see the full list.'),
                        ),
                      ),
            ),
            if (recent.isEmpty)
              AppCard(
                child: Column(
                  children: [
                    Icon(
                      Icons.receipt_long_outlined,
                      size: 34,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'No transactions yet',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Add your first cash bill to start tracking balances. A '
                      'new customer has to exist on the Customers page first, '
                      'because the bill, the statement link and the payment '
                      'claim all point at that profile.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 12.5,
                          color: Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 14),
                    FilledButton.tonal(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const TransactionFormScreen(),
                        ),
                      ),
                      child: const Text('Add transaction'),
                    ),
                    // Without this the empty ledger is a dead end on a fresh
                    // account: the form refuses a sale whose customer does not
                    // exist yet, so nothing appears to happen.
                    TextButton(
                      onPressed: () async {
                        final added = await ref
                            .read(transactionsProvider.notifier)
                            .seedDemo();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              added
                                  ? 'Demo transactions loaded.'
                                  : 'You already have transactions - demo data '
                                      'was not added.',
                            ),
                          ),
                        );
                      },
                      child: const Text('Load demo data'),
                    ),
                  ],
                ),
              )
            else
              ...recent.map(
                (t) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: TransactionTile(
                    transaction: t,
                    compact: true,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => TransactionDetailScreen(
                          transactionId: t.id,
                          initial: t,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _LogoMark extends StatelessWidget {
  const _LogoMark();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Icon(
        Icons.account_balance_wallet_rounded,
        size: 19,
        color: Colors.white,
      ),
    );
  }
}

class _Greeting extends StatelessWidget {
  const _Greeting();

  @override
  Widget build(BuildContext context) {
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? 'Good morning'
        : hour < 18
            ? 'Good afternoon'
            : 'Good evening';

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                greeting,
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                'Your field ledger',
                style: TextStyle(
                  fontSize: 24,
                  height: 1.15,
                  fontWeight: FontWeight.w800,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ],
          ),
        ),
        const UserAvatar(radius: 21),
      ],
    );
  }
}

class _OutstandingCard extends StatelessWidget {
  const _OutstandingCard({required this.amount, required this.openCount});

  final double amount;
  final int openCount;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          colors: [AppColors.primaryDark, AppColors.primary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.20),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'TOTAL OUTSTANDING',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 10.5,
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  'MYR',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              money(amount),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 38,
                height: 1,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.8,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(
                Icons.receipt_long_rounded,
                size: 15,
                color: Colors.white70,
              ),
              const SizedBox(width: 6),
              Text(
                '$openCount open ${openCount == 1 ? 'transaction' : 'transactions'}',
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.hint,
    required this.icon,
    required this.accent,
    this.onTap,
  });

  final String label;
  final String value;
  final String hint;
  final IconData icon;
  final Color accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            hint,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: 10.5,
                color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _AgingCard extends StatelessWidget {
  const _AgingCard({required this.aging, required this.total});

  final Map<AgingBucket, double> aging;
  final double total;

  @override
  Widget build(BuildContext context) {
    final entries = [
      (AgingBucket.current, AppColors.green),
      (AgingBucket.days31to60, AppColors.amber),
      (AgingBucket.days60plus, AppColors.red),
    ];

    final hasBalance = total > 0;
    return AppCard(
      child: Column(
        children: [
          if (hasBalance) ...[
            SizedBox(
              height: 190,
              child: _AgingDonut(
                aging: aging,
                total: total,
                entries: entries,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${_percent(aging[AgingBucket.days60plus] ?? 0, total)} of the '
              'outstanding amount is more than 60 days old',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            Divider(color: Theme.of(context).dividerColor),
            const SizedBox(height: 16),
          ],
          for (var i = 0; i < entries.length; i++) ...[
            _AgingRow(
              label: entries[i].$1.label,
              amount: aging[entries[i].$1] ?? 0,
              total: total,
              color: entries[i].$2,
            ),
            if (i != entries.length - 1) const SizedBox(height: 12),
          ],
          if (total == 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'No outstanding balance — nice work.',
                  style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

String _percent(double value, double total) {
  if (total <= 0) return '0%';
  return '${(value / total * 100).round()}%';
}

/// Debt aging distribution as a donut. Total outstanding sits in the middle so
/// the chart answers "how much, and how old" in one glance.
class _AgingDonut extends StatelessWidget {
  const _AgingDonut({
    required this.aging,
    required this.total,
    required this.entries,
  });

  final Map<AgingBucket, double> aging;
  final double total;
  final List<(AgingBucket, Color)> entries;

  @override
  Widget build(BuildContext context) {
    final textColor = Theme.of(context).colorScheme.onSurface;
    final mutedColor = Theme.of(context).colorScheme.onSurfaceVariant;

    final sections = <PieChartSectionData>[];
    for (final entry in entries) {
      final amount = aging[entry.$1] ?? 0;
      if (amount <= 0) continue;
      sections.add(
        PieChartSectionData(
          value: amount,
          color: entry.$2,
          radius: 16,
          showTitle: false,
        ),
      );
    }

    return Stack(
      alignment: Alignment.center,
      children: [
        PieChart(
          PieChartData(
            sections: sections,
            sectionsSpace: 2,
            centerSpaceRadius: 56,
            startDegreeOffset: -90,
            pieTouchData: PieTouchData(enabled: false),
          ),
        ),
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'TOTAL',
              style: TextStyle(
                fontSize: 9.5,
                letterSpacing: 1.2,
                fontWeight: FontWeight.w700,
                color: mutedColor,
              ),
            ),
            Text(
              money(total),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: textColor,
                height: 1.15,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _AgingRow extends StatelessWidget {
  const _AgingRow({
    required this.label,
    required this.amount,
    required this.total,
    required this.color,
  });

  final String label;
  final double amount;
  final double total;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final fraction = total <= 0 ? 0.0 : (amount / total).clamp(0.0, 1.0);
    return Column(
      children: [
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  color: Theme.of(context).colorScheme.onSurface,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              money(amount),
              style: TextStyle(
                fontSize: 12.5,
                color: Theme.of(context).colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: fraction,
            minHeight: 6,
            backgroundColor: color.withValues(alpha: 0.10),
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.filled = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final child = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 18),
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
          ),
        ),
      ],
    );

    if (filled) {
      return FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: child,
      );
    }

    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 14),
        side: BorderSide(color: Theme.of(context).dividerColor),
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
      child: child,
    );
  }
}
/// Surfaces customer payment claims on the dashboard, so a confirmation is
/// never more than one tap away.

// ---------------------------------------------------------------------------
// AI insight card (partner module)
// ---------------------------------------------------------------------------

/// Asks the Worker for a short action plan based on the current debt. The text
/// is advisory: if the model is unavailable the card degrades to a plain
/// message and the dashboard is unaffected.
class _AiInsightCard extends ConsumerStatefulWidget {
  const _AiInsightCard({required this.transactions});

  final List<Transaction> transactions;

  @override
  ConsumerState<_AiInsightCard> createState() => _AiInsightCardState();
}

class _AiInsightCardState extends ConsumerState<_AiInsightCard> {
  bool _loading = true;
  String _text = '';
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _generate();
  }

  Future<void> _generate() async {
    setState(() {
      _loading = true;
      _text = '';
      _failed = false;
    });

    final base = ReminderService.defaultProxyUrl
        .trim()
        .replaceAll(RegExp(r'/+$'), '');
    if (base.isEmpty) {
      setState(() {
        _loading = false;
        _failed = true;
        _text = 'AI is not configured for this build.';
      });
      return;
    }

    final open = widget.transactions.where((t) => t.isOpen).toList();
    if (open.isEmpty) {
      setState(() {
        _loading = false;
        _text = 'No outstanding debt — nothing to chase today.';
      });
      return;
    }

    final total = open.fold<double>(0, (sum, t) => sum + t.balanceDue);
    final lines = open
        .map(
          (t) =>
              '${t.customerName} owes RM ${t.balanceDue.toStringAsFixed(2)} '
              '(${t.daysOverdue} days overdue)',
        )
        .join('; ');

    final prompt =
        'Act as a practical credit-control assistant for a Malaysian sales '
        'agent. Total outstanding RM ${total.toStringAsFixed(2)}. '
        'Debts: $lines. '
        'Give a three-sentence action plan: who to chase first and why. '
        'Be direct and professional, no headings.';

    try {
      final response = await http
          .post(
            Uri.parse('$base/chat'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'prompt': prompt}),
          )
          .timeout(const Duration(seconds: 25));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final text = data is Map ? data['text']?.toString() : null;
        setState(() {
          _loading = false;
          _text = (text == null || text.trim().isEmpty)
              ? 'The assistant returned an empty answer.'
              : text.trim();
        });
      } else {
        setState(() {
          _loading = false;
          _failed = true;
          _text = response.statusCode == 429
              ? 'The AI quota for today is used up.'
              : 'The assistant is unavailable (${response.statusCode}).';
        });
      }
    } catch (error) {
      setState(() {
        _loading = false;
        _failed = true;
        _text = 'Could not reach the assistant.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final background = isDark ? const Color(0xFF232B3A) : const Color(0xFFEEF4FF);
    final ink = isDark ? Colors.white : const Color(0xFF10233F);
    final accent = _failed
        ? AppColors.red
        : (isDark ? const Color(0xFF8FB4FF) : const Color(0xFF1D4ED8));

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, size: 18, color: accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'AI action plan',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: ink,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Regenerate',
                visualDensity: VisualDensity.compact,
                onPressed: _loading ? null : _generate,
                icon: Icon(Icons.refresh_rounded, size: 18, color: accent),
              ),
            ],
          ),
          if (_loading)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  SizedBox(
                    height: 14,
                    width: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: accent,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Reading your ledger…',
                    style: TextStyle(fontSize: 12, color: ink),
                  ),
                ],
              ),
            )
          else
            Text(
              _text,
              style: TextStyle(fontSize: 12.5, height: 1.45, color: ink),
            ),
        ],
      ),
    );
  }
}


String _monthName(DateTime month) =>
    DateFormat.MMMM().format(month);

/// Opens the period picker. `null` inside the result means "all time"; a null
/// result from the dialog means the agent cancelled.
Future<void> _pickMonth(BuildContext context, WidgetRef ref) async {
  final current = ref.read(dashboardMonthProvider);
  final result = await showDialog<_MonthResult>(
    context: context,
    builder: (_) => _MonthPickerDialog(initial: current),
  );
  if (result == null) return;
  ref.read(dashboardMonthProvider.notifier).state = result.month;
}

class _MonthResult {
  const _MonthResult(this.month);
  final DateTime? month;
}

class _MonthBar extends StatelessWidget {
  const _MonthBar({required this.month, required this.onTap});

  final DateTime? month;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      children: [
        Text(
          month == null ? 'All time' : 'Overview',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: muted,
          ),
        ),
        const Spacer(),
        InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Theme.of(context).dividerColor),
            ),
            child: Row(
              children: [
                const Icon(Icons.calendar_month_rounded, size: 15),
                const SizedBox(width: 6),
                Text(
                  month == null ? 'All time' : DateFormat('MMMM yyyy').format(month!),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Icon(Icons.expand_more_rounded, size: 16),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _MonthPickerDialog extends StatefulWidget {
  const _MonthPickerDialog({required this.initial});

  final DateTime? initial;

  @override
  State<_MonthPickerDialog> createState() => _MonthPickerDialogState();
}

class _MonthPickerDialogState extends State<_MonthPickerDialog> {
  late int _year;
  late int _month;
  bool _allTime = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _year = widget.initial?.year ?? now.year;
    _month = widget.initial?.month ?? now.month;
    _allTime = widget.initial == null;
  }

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return AlertDialog(
      title: const Text('Report period'),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  onPressed: () => setState(() {
                    _year -= 1;
                    _allTime = false;
                  }),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Text(
                  '$_year',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                IconButton(
                  onPressed: () => setState(() {
                    _year += 1;
                    _allTime = false;
                  }),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var m = 1; m <= 12; m++)
                  ChoiceChip(
                    label: Text(
                      DateFormat('MMM').format(DateTime(_year, m)),
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    selected: !_allTime && _month == m,
                    onSelected: (_) => setState(() {
                      _month = m;
                      _allTime = false;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => _allTime = true),
                icon: Icon(
                  _allTime
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 17,
                ),
                label: Text(
                  'All time',
                  style: TextStyle(fontSize: 12.5, color: muted),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(
            _MonthResult(_allTime ? null : DateTime(_year, _month)),
          ),
          child: const Text('Apply'),
        ),
      ],
    );
  }
}

class _PendingClaimsBanner extends ConsumerWidget {
  const _PendingClaimsBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(pendingClaimsProvider);
    if (async.hasError) {
      // Never hide a broken stream behind an empty banner: a failed query looks
      // exactly like "no claims", which is the worst possible feedback.
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          children: [
            const Icon(Icons.error_outline_rounded,
                size: 16, color: AppColors.red),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Could not load payment claims: ${async.error}',
                style: const TextStyle(fontSize: 11.5, color: AppColors.red),
              ),
            ),
          ],
        ),
      );
    }
    final claims = async.valueOrNull ?? const [];
    if (claims.isEmpty) return const SizedBox.shrink();

    final total = claims.fold<double>(
      0,
      (sum, claim) => sum + ((claim['amount'] as num?)?.toDouble() ?? 0),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const ClaimsScreen()),
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: AppColors.primary.withValues(alpha: 0.25),
            ),
          ),
          child: Row(
            children: [
              const Icon(Icons.price_check_rounded, color: AppColors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      claims.length == 1
                          ? '1 payment to confirm'
                          : '${claims.length} payments to confirm',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Declared by customers · RM '
                      '${total.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}