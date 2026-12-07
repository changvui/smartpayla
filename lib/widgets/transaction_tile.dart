import 'package:flutter/material.dart';

import '../models/transaction.dart';
import '../theme.dart';
import 'common.dart';

class TransactionTile extends StatelessWidget {
  const TransactionTile({
    super.key,
    required this.transaction,
    this.onTap,
    this.onEdit,
    this.onDelete,
    this.compact = false,
  });

  final Transaction transaction;
  final VoidCallback? onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final bool compact;

  String get _dueLabel {
    if (transaction.isPaid) return 'Settled';
    if (transaction.isOverdue) {
      final days = transaction.daysOverdue;
      return '$days ${days == 1 ? 'day' : 'days'} overdue';
    }
    if (transaction.daysUntilDue == 0) return 'Due today';
    if (transaction.daysUntilDue <= 7) {
      final days = transaction.daysUntilDue;
      return 'Due in $days ${days == 1 ? 'day' : 'days'}';
    }
    // The year is noise on a list an agent reads every day, and dropping it is
    // what keeps the line from wrapping in the first place.
    final due = transaction.dueDate;
    return due.year == DateTime.now().year
        ? 'Due ${shortDate(due).replaceAll(' ${due.year}', '')}'
        : 'Due ${shortDate(due)}';
  }

  @override
  Widget build(BuildContext context) {
    // 👇 Dynamic Theme Colors
    final textColor = Theme.of(context).colorScheme.onSurface;
    final mutedColor = Theme.of(context).colorScheme.onSurfaceVariant;

    final dueColor = transaction.isOverdue
        ? AppColors.red
        : transaction.isPaid
            ? AppColors.green
            : transaction.daysUntilDue <= 7
                ? AppColors.amber
                : mutedColor;

    return AppCard(
      padding: EdgeInsets.fromLTRB(compact ? 14 : 16, compact ? 14 : 16,
            compact ? 10 : 12, compact ? 14 : 16),
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          CircleAvatar(
            radius: compact ? 19 : 22,
            backgroundColor: AppColors.primary.withValues(alpha: 0.10),
            child: Text(
              initials(transaction.customerName),
              style: TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.w800,
                fontSize: compact ? 12 : 14,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        transaction.customerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: compact ? 13.5 : 14.5,
                          fontWeight: FontWeight.w700,
                          color: textColor, // 👈 Fixed for Dark Mode
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusPill(
                      label: transaction.displayStatus,
                      compact: true,
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  transaction.itemDescription.isEmpty
                      ? 'No description'
                      : transaction.itemDescription,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: mutedColor), // 👈 Fixed for Dark Mode
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(
                      money(transaction.balanceDue),
                      style: TextStyle(
                        fontSize: compact ? 13 : 14,
                        fontWeight: FontWeight.w800,
                        color: textColor,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'balance',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: mutedColor,
                      ),
                    ),
                    // A fixed gap and a shrinkable label: on a phone the two
                    // used to run into each other ("RM 600.00 balanceDue 29 Dec").
                    const SizedBox(width: 12),
                    Expanded(
                      // No ellipsis: a cut-off "Due in 3 d..." reads worse than
                      // a second line, and the label is short enough that the
                      // wrap only happens on a very narrow screen.
                      child: Text(
                        _dueLabel,
                        textAlign: TextAlign.right,
                        softWrap: true,
                        maxLines: 2,
                        style: TextStyle(
                          fontSize: 10.5,
                          height: 1.25,
                          fontWeight: FontWeight.w600,
                          color: dueColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (onEdit != null || onDelete != null) ...[
            const SizedBox(width: 2),
            PopupMenuButton<String>(
              tooltip: 'More',
              icon: Icon(Icons.more_vert, size: 19, color: mutedColor),
              onSelected: (value) {
                if (value == 'edit') onEdit?.call();
                if (value == 'delete') onDelete?.call();
              },
              itemBuilder: (context) => const [
                PopupMenuItem(
                  value: 'edit',
                  child: Text('Edit'),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: Text('Delete'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}