import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartpayla/app.dart';
import 'package:smartpayla/data/transaction_repository.dart';
import 'package:smartpayla/state/providers.dart';

/// The demo ledger is dated relative to "now", so the month to filter on has to
/// come from the data rather than from the calendar. Reading it from the seeded
/// bill keeps this test from failing whenever the month rolls over.
void main() {
  testWidgets('bill month filter shows only that month', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final repository = LocalTransactionRepository(prefs);
    await repository.seedDemo();

    final bills = await repository.getAll();
    final target = bills.firstWhere((t) => t.customerName == 'Nur Aisyah');
    final other = bills.firstWhere((t) => t.customerName == 'Siti Nurhaliza');
    final monthShort = DateFormat('MMM').format(target.billDate);
    final monthLong = DateFormat('MMMM yyyy').format(target.billDate);
    final otherMonth = DateFormat('MMMM yyyy').format(other.billDate);
    expect(otherMonth, isNot(monthLong),
        reason: 'the two demo bills must sit in different months');

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: const SmartPayLaApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Bills'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('All bill months'), findsOneWidget);
    await tester.tap(find.text('All bill months'));
    await tester.pumpAndSettle();

    await tester.tap(find.text(monthShort));
    await tester.pumpAndSettle();

    expect(find.text(monthLong), findsOneWidget);
    expect(find.text('Nur Aisyah'), findsOneWidget);
    expect(find.text('Siti Nurhaliza'), findsNothing);
  });
}
