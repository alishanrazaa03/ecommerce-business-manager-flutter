// Central app state: all data, persistence (SharedPreferences JSON — works
// on Android and web), and every business calculation in one place so the
// screens stay thin and the tests can exercise the math directly.
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'models.dart';

/// A date-range filter used by Dashboard and Reports.
class DateFilter {
  final String label;
  final DateTime? from;
  final DateTime? to;
  const DateFilter(this.label, this.from, this.to);

  static DateFilter preset(String label, DateTime now) {
    DateTime d(int y, int m, int day) => DateTime(y, m, day);
    switch (label) {
      case 'Today':
        return DateFilter(label, d(now.year, now.month, now.day),
            d(now.year, now.month, now.day));
      case 'Yesterday':
        final y = now.subtract(const Duration(days: 1));
        return DateFilter(label, d(y.year, y.month, y.day),
            d(y.year, y.month, y.day));
      case 'Last 7 Days':
        final f = now.subtract(const Duration(days: 6));
        return DateFilter(label, d(f.year, f.month, f.day),
            d(now.year, now.month, now.day));
      case 'Last 30 Days':
        final f = now.subtract(const Duration(days: 29));
        return DateFilter(label, d(f.year, f.month, f.day),
            d(now.year, now.month, now.day));
      case 'This Month':
        return DateFilter(label, d(now.year, now.month, 1),
            d(now.year, now.month, now.day));
      case 'Previous Month':
        final p = DateTime(now.year, now.month - 1, 1);
        final end = DateTime(now.year, now.month, 0);
        return DateFilter(label, p, end);
      default:
        return const DateFilter('All Time', null, null);
    }
  }

  bool includes(String dateStr) {
    if (from == null || to == null) return true;
    final d = parseDate(dateStr);
    final day = DateTime(d.year, d.month, d.day);
    return !day.isBefore(from!) && !day.isAfter(to!);
  }
}

class DashboardStats {
  final int totalBooked;
  final int delivered;
  final int returned;
  final int inTransit;
  final int pending;
  final double totalCod;
  final double codReceived;
  final double codPending;
  final double courierCharges;
  final double returnCharges;
  final double productCost;
  final double adExpenses;
  final double tax;
  final double netProfit;
  final double grossProfit;

  const DashboardStats({
    this.totalBooked = 0,
    this.delivered = 0,
    this.returned = 0,
    this.inTransit = 0,
    this.pending = 0,
    this.totalCod = 0,
    this.codReceived = 0,
    this.codPending = 0,
    this.courierCharges = 0,
    this.returnCharges = 0,
    this.productCost = 0,
    this.adExpenses = 0,
    this.tax = 0,
    this.netProfit = 0,
    this.grossProfit = 0,
  });
}

class CourierAudit {
  final String courier;
  final double expectedCod;
  final double deliveryCharges;
  final double otherDeductions;
  final double expectedNet;
  final double received;
  final double outstanding;
  final int deliveredCount;
  final int totalCount;

  const CourierAudit({
    required this.courier,
    this.expectedCod = 0,
    this.deliveryCharges = 0,
    this.otherDeductions = 0,
    this.expectedNet = 0,
    this.received = 0,
    this.outstanding = 0,
    this.deliveredCount = 0,
    this.totalCount = 0,
  });
}

class AppStore extends ChangeNotifier {
  final SharedPreferences prefs;

  AppStore(this.prefs) {
    _load();
  }

  static Future<AppStore> create() async {
    final prefs = await SharedPreferences.getInstance();
    return AppStore(prefs);
  }

  // ---- data ----
  List<Order> orders = [];
  List<Parcel> parcels = [];
  List<Product> products = [];
  List<Payment> payments = [];
  List<BankAccount> bankAccounts = [];
  List<Expense> expenses = [];
  List<Adjustment> adjustments = [];
  List<AuditEntry> auditTrail = [];
  List<CourierConnection> courierConnections = [];
  AppSettings settings = AppSettings();

  // ---- filters (dashboard / reports) ----
  String dateFilterLabel = 'This Month';
  String courierFilter = 'All';
  DateTime? customFrom;
  DateTime? customTo;

  DateFilter get activeDateFilter {
    if (dateFilterLabel == 'Custom Range' &&
        customFrom != null &&
        customTo != null) {
      return DateFilter('Custom Range', customFrom, customTo);
    }
    return DateFilter.preset(dateFilterLabel, DateTime.now());
  }

  // ---- persistence ----
  void _load() {
    List<T> read<T>(String key, T Function(Map<String, dynamic>) f) {
      final raw = prefs.getString(key);
      if (raw == null) return <T>[];
      try {
        return (jsonDecode(raw) as List)
            .map((e) => f(e as Map<String, dynamic>))
            .toList();
      } catch (_) {
        return <T>[];
      }
    }

    orders = read<Order>('ecom_orders', Order.fromJson);
    parcels = read<Parcel>('ecom_parcels', Parcel.fromJson);
    products = read<Product>('ecom_products', Product.fromJson);
    payments = read<Payment>('ecom_payments', Payment.fromJson);
    bankAccounts = read<BankAccount>('ecom_banks', BankAccount.fromJson);
    expenses = read<Expense>('ecom_expenses', Expense.fromJson);
    adjustments = read<Adjustment>('ecom_adjustments', Adjustment.fromJson);
    auditTrail = read<AuditEntry>('ecom_audit', AuditEntry.fromJson);
    courierConnections =
        read<CourierConnection>('ecom_couriers', CourierConnection.fromJson);
    final s = prefs.getString('ecom_settings');
    if (s != null) {
      try {
        settings = AppSettings.fromJson(jsonDecode(s));
      } catch (_) {}
    }
    // Ensure every courier has a connection record.
    for (final c in couriers) {
      if (!courierConnections.any((x) => x.courier == c)) {
        courierConnections.add(CourierConnection(courier: c));
      }
    }
    for (final c in couriers) {
      settings.courierRates.putIfAbsent(c, () => CourierRate());
    }
  }

  Future<void> _save() async {
    Future<void> w(String k, List<Map<String, dynamic>> v) =>
        prefs.setString(k, jsonEncode(v));
    await w('ecom_orders', orders.map((e) => e.toJson()).toList());
    await w('ecom_parcels', parcels.map((e) => e.toJson()).toList());
    await w('ecom_products', products.map((e) => e.toJson()).toList());
    await w('ecom_payments', payments.map((e) => e.toJson()).toList());
    await w('ecom_banks', bankAccounts.map((e) => e.toJson()).toList());
    await w('ecom_expenses', expenses.map((e) => e.toJson()).toList());
    await w('ecom_adjustments', adjustments.map((e) => e.toJson()).toList());
    await w('ecom_audit', auditTrail.map((e) => e.toJson()).toList());
    await w('ecom_couriers',
        courierConnections.map((e) => e.toJson()).toList());
    await prefs.setString('ecom_settings', jsonEncode(settings.toJson()));
  }

  Future<void> persist() async {
    await _save();
    notifyListeners();
  }

  void _audit(String action, String detail) {
    auditTrail.insert(
        0,
        AuditEntry(
          id: uid(),
          timestamp: DateTime.now().toIso8601String(),
          action: action,
          detail: detail,
        ));
    if (auditTrail.length > 500) auditTrail = auditTrail.sublist(0, 500);
  }

  // ---- filtering helpers ----
  bool _inScope(String dateStr, String courier) {
    if (courierFilter != 'All' && courier != courierFilter) return false;
    return activeDateFilter.includes(dateStr);
  }

  List<Parcel> get filteredParcels =>
      parcels.where((p) => _inScope(p.bookingDate, p.courier)).toList();
  List<Order> get filteredOrders =>
      orders.where((o) => _inScope(o.bookingDate, o.courier)).toList();
  List<Payment> get filteredPayments => payments
      .where((p) => _inScope(p.date, p.courier))
      .toList();
  List<Expense> get filteredExpenses =>
      expenses.where((e) => activeDateFilter.includes(e.date)).toList();

  // ---- dashboard stats ----
  DashboardStats get stats {
    final ps = filteredParcels;
    final os = filteredOrders;
    final pays = filteredPayments;
    final exps = filteredExpenses;

    int count(String s) => ps.where((p) => p.status == s).length;
    final delivered = count('delivered');
    final returned = count('returned');
    final inTransit = ps
        .where((p) =>
            p.status == 'in_transit' ||
            p.status == 'out_for_delivery' ||
            p.status == 'picked_up' ||
            p.status == 'return_in_transit')
        .length;
    final pending = ps
        .where((p) => p.status == 'booked' || p.status == 'delivery_attempted')
        .length;

    double sum(Iterable<double> xs) => xs.fold(0.0, (a, b) => a + b);
    final deliveredParcels = ps.where((p) => p.status == 'delivered');
    final totalCod = sum(deliveredParcels.map((p) => p.codAmount));
    final codReceived = sum(pays.map((p) => p.amount));
    final courierCharges = sum(ps.map((p) => p.deliveryCharges));
    final returnCharges = sum(ps.map((p) => p.returnCharges));
    final tax = sum(ps.map((p) => p.tax)) +
        sum(os.where((o) => o.status == 'delivered').map((o) => o.tax));
    final productCost = sum(os
        .where((o) => o.status == 'delivered')
        .map((o) => o.productCost * o.quantity + o.packingCost * o.quantity));
    final adExpenses = sum(exps.map((e) => e.amount));
    final grossProfit = totalCod - productCost;
    final netProfit =
        totalCod - courierCharges - returnCharges - productCost - tax - adExpenses;

    return DashboardStats(
      totalBooked: ps.length,
      delivered: delivered,
      returned: returned,
      inTransit: inTransit,
      pending: pending,
      totalCod: totalCod,
      codReceived: codReceived,
      codPending: totalCod - codReceived,
      courierCharges: courierCharges,
      returnCharges: returnCharges,
      productCost: productCost,
      adExpenses: adExpenses,
      tax: tax,
      netProfit: netProfit,
      grossProfit: grossProfit,
    );
  }

  /// Profit over time (per day) for the line chart, within the active filter.
  List<MapEntry<String, double>> profitSeries() {
    final map = <String, double>{};
    for (final o in filteredOrders) {
      if (o.status != 'delivered' && o.status != 'returned') continue;
      map[o.bookingDate] = (map[o.bookingDate] ?? 0) + o.profit;
    }
    final keys = map.keys.toList()..sort();
    return keys.map((k) => MapEntry(k, map[k]!)).toList();
  }

  /// Delivered vs returned counts per courier (for charts/reports).
  Map<String, Map<String, int>> courierBreakdown() {
    final out = <String, Map<String, int>>{};
    for (final p in filteredParcels) {
      out.putIfAbsent(p.courier, () => {'total': 0, 'delivered': 0, 'returned': 0});
      out[p.courier]!['total'] = out[p.courier]!['total']! + 1;
      if (p.status == 'delivered') {
        out[p.courier]!['delivered'] = out[p.courier]!['delivered']! + 1;
      }
      if (p.status == 'returned') {
        out[p.courier]!['returned'] = out[p.courier]!['returned']! + 1;
      }
    }
    return out;
  }

  // ---- CRUD: orders ----
  String nextOrderId() {
    final n = orders.length + 1;
    return 'ORD-${n.toString().padLeft(4, '0')}';
  }

  Future<void> saveOrder(Order o) async {
    final i = orders.indexWhere((e) => e.id == o.id);
    if (i >= 0) {
      orders[i] = o;
      _audit('Order updated', '${o.orderId} — ${o.customerName}');
    } else {
      orders.add(o);
      _audit('Order added', '${o.orderId} — ${o.customerName}');
    }
    await persist();
  }

  Future<void> deleteOrder(String id) async {
    orders.removeWhere((e) => e.id == id);
    await persist();
  }

  // ---- CRUD: parcels ----
  Future<void> saveParcel(Parcel p) async {
    final i = parcels.indexWhere((e) => e.id == p.id);
    if (i >= 0) {
      parcels[i] = p;
      _audit('Parcel updated', 'CN ${p.cn} → ${statusLabels[p.status]}');
    } else {
      parcels.add(p);
      _audit('Parcel added', 'CN ${p.cn} (${p.courier})');
    }
    await persist();
  }

  Future<void> deleteParcel(String id) async {
    parcels.removeWhere((e) => e.id == id);
    await persist();
  }

  /// CSV import for parcels. Returns (added, skipped-duplicate).
  /// Expected header (case-insensitive): CN, ref, booking_date, consignee,
  /// city, status, COD, shipping_charge, tax (extra columns ignored).
  Future<(int, int)> importParcelsCsv(String csvText) async {
    final rows = parseCsv(csvText);
    if (rows.isEmpty) return (0, 0);
    final header = rows.first.map((h) => h.toLowerCase()).toList();
    int col(String name) => header.indexOf(name);
    final cnI = col('cn') == -1 ? 0 : col('cn');
    final refI = col('ref');
    final dateI = col('booking_date');
    final consigneeI = col('consignee');
    final cityI = col('city');
    final statusI = col('status');
    final codI = col('cod');
    final shipI = col('shipping_charge');
    final taxI = col('tax');
    final courierI = col('courier');
    String cell(List<String> r, int i) =>
        i >= 0 && i < r.length ? r[i] : '';

    var added = 0;
    var skipped = 0;
    final existing = parcels.map((p) => p.cn.toLowerCase()).toSet();
    for (final row in rows.skip(1)) {
      final cn = cell(row, cnI);
      if (cn.isEmpty) continue;
      if (existing.contains(cn.toLowerCase())) {
        skipped++;
        continue;
      }
      parcels.add(Parcel(
        id: uid() + added.toString(),
        cn: cn,
        orderRef: cell(row, refI),
        bookingDate: cell(row, dateI).isEmpty
            ? dateKey(DateTime.now())
            : cell(row, dateI),
        consignee: cell(row, consigneeI),
        city: cell(row, cityI),
        courier:
            cell(row, courierI).isEmpty ? 'TCS' : cell(row, courierI),
        status: normalizeStatus(cell(row, statusI)),
        codAmount: toDouble(cell(row, codI)),
        deliveryCharges: toDouble(cell(row, shipI)),
        tax: toDouble(cell(row, taxI)),
      ));
      existing.add(cn.toLowerCase());
      added++;
    }
    if (added > 0) {
      _audit('CSV import', '$added parcels imported, $skipped duplicates skipped');
    }
    await persist();
    return (added, skipped);
  }

  /// Settlement CSV import: rows with a CN column (and optional amount).
  /// Matching parcels are marked Settled. Returns (matched, unmatched CNs).
  Future<(int, List<String>)> importSettlementCsv(String csvText) async {
    final rows = parseCsv(csvText);
    if (rows.isEmpty) return (0, <String>[]);
    final header = rows.first.map((h) => h.toLowerCase()).toList();
    final cnI = header.contains('cn') ? header.indexOf('cn') : 0;
    final unmatched = <String>[];
    var matched = 0;
    for (final row in rows.skip(1)) {
      final cn = cnI < row.length ? row[cnI].trim() : '';
      if (cn.isEmpty) continue;
      final i = parcels.indexWhere(
          (p) => p.cn.toLowerCase() == cn.toLowerCase());
      if (i >= 0) {
        parcels[i].paymentStatus = 'settled';
        matched++;
      } else {
        unmatched.add(cn);
      }
    }
    if (matched > 0) {
      _audit('Settlement import', '$matched parcels marked Settled');
    }
    await persist();
    return (matched, unmatched);
  }

  // ---- CRUD: products ----
  Future<void> saveProduct(Product p, {bool costChanged = false}) async {
    final i = products.indexWhere((e) => e.id == p.id);
    if (i >= 0) {
      if (costChanged) {
        p.costHistory.insert(
            0,
            CostHistoryEntry(
                date: dateKey(DateTime.now()),
                cost: p.totalCost,
                note: 'Cost updated'));
      }
      products[i] = p;
      _audit('Product updated', p.name);
    } else {
      p.costHistory.insert(
          0,
          CostHistoryEntry(
              date: dateKey(DateTime.now()),
              cost: p.totalCost,
              note: 'Initial cost'));
      products.add(p);
      _audit('Product added', p.name);
    }
    await persist();
  }

  Future<void> deleteProduct(String id) async {
    products.removeWhere((e) => e.id == id);
    await persist();
  }

  // ---- payments ----
  bool transactionIdExists(String txId, [String? exceptId]) =>
      payments.any((p) =>
          p.transactionId.trim().toLowerCase() ==
              txId.trim().toLowerCase() &&
          p.id != exceptId);

  /// Returns an error message if the payment cannot be saved, else null.
  Future<String?> savePayment(Payment p) async {
    if (p.transactionId.trim().isNotEmpty &&
        transactionIdExists(p.transactionId, p.id)) {
      return 'This Transaction ID is already recorded. Duplicate payments are not allowed.';
    }
    final i = payments.indexWhere((e) => e.id == p.id);
    if (i >= 0) {
      payments[i] = p;
      _audit('Payment updated', '${p.courier} — ${p.transactionId}');
    } else {
      payments.add(p);
      _audit('Payment recorded',
          '${p.courier} — ${p.transactionId} — ${p.amount}');
    }
    await persist();
    return null;
  }

  Future<void> deletePayment(String id) async {
    payments.removeWhere((e) => e.id == id);
    await persist();
  }

  Future<void> saveBank(BankAccount b) async {
    final i = bankAccounts.indexWhere((e) => e.id == b.id);
    if (i >= 0) {
      bankAccounts[i] = b;
    } else {
      bankAccounts.add(b);
    }
    await persist();
  }

  Future<void> deleteBank(String id) async {
    bankAccounts.removeWhere((e) => e.id == id);
    await persist();
  }

  Future<void> saveAdjustment(Adjustment a) async {
    adjustments.insert(0, a);
    _audit('Manual adjustment',
        '${a.courier} — ${a.amount} — ${a.reason}');
    await persist();
  }

  Future<void> saveExpense(Expense e) async {
    final i = expenses.indexWhere((x) => x.id == e.id);
    if (i >= 0) {
      expenses[i] = e;
    } else {
      expenses.add(e);
    }
    await persist();
  }

  Future<void> deleteExpense(String id) async {
    expenses.removeWhere((e) => e.id == id);
    await persist();
  }

  // ---- couriers ----
  CourierConnection connectionFor(String courier) =>
      courierConnections.firstWhere((c) => c.courier == courier,
          orElse: () => CourierConnection(courier: courier));

  Future<void> saveConnection(CourierConnection c) async {
    final i = courierConnections.indexWhere((e) => e.courier == c.courier);
    if (i >= 0) {
      courierConnections[i] = c;
    } else {
      courierConnections.add(c);
    }
    await persist();
  }

  /// Local validation only — no live API call in Phase 1.
  String testConnection(CourierConnection c) {
    if (c.courier == 'TCS') {
      if (c.clientId.trim().isEmpty) {
        return 'TCS Client ID is missing. Enter the Client ID from the TCS Developer Portal (API Keys page) and save first.';
      }
      return 'OK — Client ID format looks valid. Live tracking is not enabled yet (Phase 2); the app will validate against the TCS API once your subscription is approved.';
    }
    final hasSomething = c.apiKey.trim().isNotEmpty ||
        c.clientId.trim().isNotEmpty ||
        c.username.trim().isNotEmpty ||
        c.accountNumber.trim().isNotEmpty;
    if (!hasSomething) {
      return 'No credentials saved for ${c.courier} yet. Enter at least one credential field and save first.';
    }
    return 'OK — credentials saved locally. Live API checks for ${c.courier} come in Phase 2.';
  }

  // ---- audit ----
  CourierAudit auditFor(String courier) {
    final ps = parcels.where((p) => p.courier == courier);
    final delivered = ps.where((p) => p.status == 'delivered');
    final expectedCod =
        delivered.fold<double>(0, (a, p) => a + p.codAmount);
    final charges = ps.fold<double>(0, (a, p) => a + p.deliveryCharges);
    final other = ps.fold<double>(
        0, (a, p) => a + p.returnCharges + p.tax);
    final expectedNet = expectedCod - charges - other;
    final received = payments
        .where((p) => p.courier == courier)
        .fold<double>(0, (a, p) => a + p.amount);
    final adj = adjustments
        .where((a) => a.courier == courier)
        .fold<double>(0, (a, x) => a + x.amount);
    return CourierAudit(
      courier: courier,
      expectedCod: expectedCod,
      deliveryCharges: charges,
      otherDeductions: other,
      expectedNet: expectedNet,
      received: received + adj,
      outstanding: expectedNet - (received + adj),
      deliveredCount: delivered.length,
      totalCount: ps.length,
    );
  }

  /// Delivered parcels that have not been settled yet.
  List<Parcel> get deliveredNotSettled => parcels
      .where((p) => p.status == 'delivered' && p.paymentStatus != 'settled')
      .toList();

  /// Delivered more than 7 days ago and still not settled.
  List<Parcel> get delayedSettlements {
    final now = DateTime.now();
    return deliveredNotSettled.where((p) {
      final d = parseDate(p.deliveryDate ?? p.bookingDate);
      return now.difference(d).inDays > 7;
    }).toList();
  }

  // ---- settings ----
  Future<void> saveSettings(AppSettings s) async {
    settings = s;
    await persist();
  }

  /// In-app alerts computed from current data (shown on Dashboard).
  List<String> get alerts {
    final out = <String>[];
    if (!settings.notifications['outstanding']!) {
      return out;
    }
    for (final c in couriers) {
      final a = auditFor(c);
      if (a.outstanding > 0) {
        out.add('$c owes ${a.outstanding.toStringAsFixed(0)} outstanding COD.');
      }
    }
    if (settings.notifications['shipment_delayed']! &&
        delayedSettlements.isNotEmpty) {
      out.add(
          '${delayedSettlements.length} delivered parcel(s) unsettled for over 7 days.');
    }
    if (settings.notifications['parcel_returned']!) {
      final r = parcels.where((p) => p.status == 'returned').length;
      if (r > 0) out.add('$r parcel(s) returned.');
    }
    return out;
  }

  Future<void> clearAllData() async {
    orders = [];
    parcels = [];
    products = [];
    payments = [];
    bankAccounts = [];
    expenses = [];
    adjustments = [];
    auditTrail = [];
    await _save();
    notifyListeners();
  }

  String exportAllJson() {
    final data = {
      'settings': settings.toJson(),
      'orders': orders.map((e) => e.toJson()).toList(),
      'parcels': parcels.map((e) => e.toJson()).toList(),
      'products': products.map((e) => e.toJson()).toList(),
      'payments': payments.map((e) => e.toJson()).toList(),
      'bankAccounts': bankAccounts.map((e) => e.toJson()).toList(),
      'expenses': expenses.map((e) => e.toJson()).toList(),
      'adjustments': adjustments.map((e) => e.toJson()).toList(),
      'auditTrail': auditTrail.map((e) => e.toJson()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(data);
  }

  // ---- CSV exports ----
  String ordersCsv() {
    final rows = <List<String>>[
      [
        'OrderID', 'Customer', 'Phone', 'City', 'Product', 'Qty',
        'SellingPrice', 'COD', 'ProductCost', 'Courier', 'Tracking',
        'Status', 'PaymentStatus', 'BookingDate', 'Profit'
      ],
      ...orders.map((o) => [
            o.orderId,
            o.customerName,
            o.customerPhone,
            o.city,
            o.productName,
            o.quantity.toString(),
            o.sellingPrice.toStringAsFixed(0),
            o.codAmount.toStringAsFixed(0),
            o.productCost.toStringAsFixed(0),
            o.courier,
            o.trackingNumber,
            o.status,
            o.paymentStatus,
            o.bookingDate,
            o.profit.toStringAsFixed(0),
          ]),
    ];
    return toCsv(rows);
  }

  String parcelsCsv() {
    final rows = <List<String>>[
      [
        'CN', 'ref', 'booking_date', 'consignee', 'city', 'courier',
        'status', 'COD', 'shipping_charge', 'return_charge', 'tax',
        'delivery_date', 'return_date', 'payment_status'
      ],
      ...parcels.map((p) => [
            p.cn,
            p.orderRef,
            p.bookingDate,
            p.consignee,
            p.city,
            p.courier,
            p.status,
            p.codAmount.toStringAsFixed(0),
            p.deliveryCharges.toStringAsFixed(0),
            p.returnCharges.toStringAsFixed(0),
            p.tax.toStringAsFixed(0),
            p.deliveryDate ?? '',
            p.returnDate ?? '',
            p.paymentStatus,
          ]),
    ];
    return toCsv(rows);
  }

  /// ROAS = total delivered sales / total ad spend. 0 spend -> 0.
  double get roas {
    final sales = filteredOrders
        .where((o) => o.status == 'delivered')
        .fold<double>(0, (a, o) => a + o.codAmount);
    final spend = filteredExpenses.fold<double>(0, (a, e) => a + e.amount);
    if (spend <= 0) return 0;
    return sales / spend;
  }
}
