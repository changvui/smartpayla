import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../models/transaction.dart';
import '../services/demo_evidence.dart';

abstract class TransactionRepository {
  Future<List<Transaction>> getAll();
  Future<void> save(Transaction transaction);
  Future<void> delete(String id);
  Future<void> clear();
  Future<bool> seedDemo();

  /// Draws the paper for demonstration bills that have no photograph.
  Future<int> attachDemoEvidence({String shopName});
}

/// Increment 1 stores data on the device. The rest of the app talks only to
/// [TransactionRepository], so Increment 2 can add a Firestore implementation
/// without changing the screens.
class LocalTransactionRepository implements TransactionRepository {
  LocalTransactionRepository(this._prefs);

  static const _storageKey = 'smartpayla_transactions_v1';
  final SharedPreferences _prefs;

  @override
  Future<List<Transaction>> getAll() async {
    final raw = _prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      final items = decoded
          .whereType<Map>()
          .map((e) => Transaction.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      items.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return items;
    } catch (_) {
      // A corrupt local cache should not brick the app.
      return [];
    }
  }

  @override
  Future<void> save(Transaction transaction) async {
    final items = await getAll();
    final index = items.indexWhere((e) => e.id == transaction.id);
    if (index >= 0) {
      items[index] = transaction;
    } else {
      items.add(transaction);
    }
    await _write(items);
  }

  @override
  Future<void> delete(String id) async {
    final items = await getAll();
    items.removeWhere((e) => e.id == id);
    await _write(items);
  }

  @override
  Future<void> clear() async {
    await _prefs.remove(_storageKey);
  }

  /// Replaces the local cache with the merged cloud/local list.
  Future<void> replaceAll(List<Transaction> items) async {
    await _write(items);
  }

  Future<void> _write(List<Transaction> items) async {
    final encoded = jsonEncode(items.map((e) => e.toJson()).toList());
    await _prefs.setString(_storageKey, encoded);
  }

  @override
  /// Five demonstration sales, one per status the app can show.
  ///
  /// Each carries what a real sale needs - customer, item, amount, a bill
  /// number, a bill date and an evidence note - so the ledger, the aging chart,
  /// the reminder list and the statement all look like a working account rather
  /// than an empty shell. Dates are relative to "today", so the statuses stay
  /// correct whenever the demo runs.
  Future<bool> seedDemo() async {
    final existing = await getAll();

    final now = DateTime.now();
    DateTime days(int offset) => now.subtract(Duration(days: offset));
    const uuid = Uuid();

    final demo = <Transaction>[
      // On time: due in three weeks, nothing paid yet.
      Transaction(
        id: uuid.v4(),
        customerName: 'Nur Aisyah',
        itemDescription: 'Seminar package - 40 pax',
        totalAmount: 600,
        advancePaid: 0,
        dueDate: now.add(const Duration(days: 21)),
        status: PaymentStatus.unpaid,
        createdAt: days(2),
        updatedAt: days(2),
        cashBillNumber: 'CB-261201-6601',
        cashBillDate: days(2),
        evidenceReason: 'Bill handed to the customer at the venue.',
      ),
      // Due soon: inside the reminder window.
      Transaction(
        id: uuid.v4(),
        customerName: 'Kerry Tan',
        itemDescription: 'Lunch catering - 30 pax',
        totalAmount: 335,
        advancePaid: 0,
        dueDate: now.add(const Duration(days: 3)),
        status: PaymentStatus.unpaid,
        createdAt: days(6),
        updatedAt: days(1),
        cashBillNumber: 'CB-261127-3350',
        cashBillDate: days(6),
        evidenceReason: 'Order taken by phone; bill sent as a photo.',
      ),
      // Partial: half paid, still inside its own due date, so the badge reads
      // Partial rather than Overdue (overdue outranks partial on purpose).
      Transaction(
        id: uuid.v4(),
        customerName: 'Ahmad Faizal',
        itemDescription: 'Catering order - 80 pax',
        totalAmount: 1200,
        advancePaid: 400,
        dueDate: now.add(const Duration(days: 10)),
        status: PaymentStatus.partial,
        createdAt: days(20),
        updatedAt: days(2),
        cashBillNumber: 'CB-261113-1200',
        cashBillDate: days(20),
        evidenceReason: 'Deposit receipt filed with the order form.',
      ),
      // Overdue and unpaid.
      Transaction(
        id: uuid.v4(),
        customerName: 'Siti Nurhaliza',
        itemDescription: 'Tupperware set - 3 boxes',
        totalAmount: 222,
        advancePaid: 0,
        dueDate: days(45),
        status: PaymentStatus.unpaid,
        createdAt: days(50),
        updatedAt: days(5),
        cashBillNumber: 'CB-261014-2220',
        cashBillDate: days(50),
        evidenceReason: 'Customer kept the paper bill.',
      ),
      // Paid in full.
      Transaction(
        id: uuid.v4(),
        customerName: 'Lim Wei Jie',
        itemDescription: 'Custom curtain - living room',
        totalAmount: 880,
        advancePaid: 880,
        dueDate: days(6),
        status: PaymentStatus.paid,
        createdAt: days(30),
        updatedAt: days(1),
        cashBillNumber: 'CB-261103-8800',
        cashBillDate: days(30),
        finishDate: days(8),
        evidenceReason: 'Signed bill collected on delivery.',
      ),
    ];

    // Appending rather than refusing: a ledger that already has bills still
    // needs the demonstration set, and the bill number makes the check stable
    // even though every run allocates new ids.
    final known = existing
        .map((t) => t.cashBillNumber)
        .whereType<String>()
        .toSet();
    final added = demo
        .where((d) => d.cashBillNumber == null || !known.contains(d.cashBillNumber))
        .toList();
    if (added.isEmpty) return false;
    await _write([...existing, ...added]);
    return true;
  }

  /// Draws the paper for demonstration bills that have no photograph.
  ///
  /// Kept out of [seedDemo] on purpose: drawing needs a real rasteriser, and a
  /// widget test that seeds the ledger must not wait on one.
  @override
  Future<int> attachDemoEvidence({String shopName = 'Kedai SmartPayLA'}) async {
    final items = await getAll();
    final updated = <Transaction>[];
    var attached = 0;
    for (final bill in items) {
      final hasPhoto = (bill.receiptImagePath ?? '').isNotEmpty;
      if (hasPhoto) {
        updated.add(bill);
        continue;
      }
      final image = await DemoEvidence.cashBill(
        shopName: shopName,
        customer: bill.customerName,
        billNo: bill.cashBillNumber ?? 'CB-DEMO',
        date: bill.cashBillDate ?? bill.createdAt,
        lines: [
          (
            bill.itemDescription.isEmpty ? 'Sale' : bill.itemDescription,
            1,
            bill.totalAmount,
          ),
        ],
        total: bill.totalAmount,
        paid: bill.advancePaid >= bill.totalAmount - 0.005,
      );
      updated.add(bill.copyWith(receiptImagePath: image));
      attached++;
    }
    if (attached > 0) await _write(updated);
    return attached;
  }
}
