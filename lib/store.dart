// Central app state: all data, persistence (SharedPreferences JSON — works
// on Android and web), and every business calculation in one place so the
// screens stay thin and the tests can exercise the math directly.
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cloud_service.dart';
import 'courier_api.dart';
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
        return DateFilter(
          label,
          d(now.year, now.month, now.day),
          d(now.year, now.month, now.day),
        );
      case 'Yesterday':
        final y = now.subtract(const Duration(days: 1));
        return DateFilter(
          label,
          d(y.year, y.month, y.day),
          d(y.year, y.month, y.day),
        );
      case 'Last 7 Days':
        final f = now.subtract(const Duration(days: 6));
        return DateFilter(
          label,
          d(f.year, f.month, f.day),
          d(now.year, now.month, now.day),
        );
      case 'Last 30 Days':
        final f = now.subtract(const Duration(days: 29));
        return DateFilter(
          label,
          d(f.year, f.month, f.day),
          d(now.year, now.month, now.day),
        );
      case 'This Month':
        return DateFilter(
          label,
          d(now.year, now.month, 1),
          d(now.year, now.month, now.day),
        );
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
  final double deliveredCod;
  final double returnedCod;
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
    this.deliveredCod = 0,
    this.returnedCod = 0,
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
  final CourierApiService courierApi;
  final SupabaseCloudService cloud;

  AppStore(
    this.prefs, {
    CourierApiService? courierApi,
    SupabaseCloudService? cloud,
  }) : courierApi = courierApi ?? CourierApiService(),
       cloud = cloud ?? SupabaseCloudService() {
    _load();
  }

  static Future<AppStore> create() async {
    final prefs = await SharedPreferences.getInstance();
    final store = AppStore(prefs);
    await store.restoreCloudSession();
    return store;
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
  List<SyncLog> syncLogs = [];
  AuthAccount? authAccount;
  String sessionEmail = '';
  CloudSession? cloudSession;
  String cloudStatus = '';
  String pendingCloudEmail = '';
  String pendingCloudUsername = '';
  bool cloudOtpRequired = true;
  bool cloudSyncing = false;
  Timer? _cloudUploadTimer;
  bool _applyingCloudData = false;
  final Set<String> syncingCouriers = {};
  AppSettings settings = AppSettings();

  bool get hasAccount => authAccount != null || cloudSession != null;
  bool get cloudConfigured => cloud.configured;
  bool get isCloudLoggedIn => cloudSession != null;
  bool get isLoggedIn =>
      cloudSession != null ||
      (authAccount != null &&
          sessionEmail.toLowerCase() == authAccount!.email.toLowerCase());
  String get currentUserName => (cloudSession?.name.isNotEmpty ?? false)
      ? cloudSession!.name
      : authAccount?.name ?? settings.ownerName;
  String get currentUserEmail =>
      cloudSession?.email ?? authAccount?.email ?? settings.email;
  String? get currentCloudUserId => cloudSession?.userId;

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
    courierConnections = read<CourierConnection>(
      'ecom_couriers',
      CourierConnection.fromJson,
    );
    syncLogs = read<SyncLog>('ecom_sync_logs', SyncLog.fromJson);
    final authRaw = prefs.getString('ecom_auth_account');
    if (authRaw != null) {
      try {
        authAccount = AuthAccount.fromJson(
          (jsonDecode(authRaw) as Map).cast<String, dynamic>(),
        );
      } catch (_) {
        authAccount = null;
      }
    }
    sessionEmail = prefs.getString('ecom_auth_session') ?? '';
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
    await w(
      'ecom_couriers',
      courierConnections.map((e) => e.toJson()).toList(),
    );
    await w('ecom_sync_logs', syncLogs.map((e) => e.toJson()).toList());
    await prefs.setString('ecom_settings', jsonEncode(settings.toJson()));
  }

  Future<void> persist() async {
    assignProductsToParcels();
    await _save();
    notifyListeners();
    _scheduleCloudUpload();
  }

  void _scheduleCloudUpload() {
    if (cloudSession == null || _applyingCloudData) return;
    _cloudUploadTimer?.cancel();
    _cloudUploadTimer = Timer(const Duration(seconds: 2), () {
      unawaited(syncCloudNow(silent: true));
    });
  }

  Map<String, dynamic> _cloudDataMap() => {
    'version': 1,
    'settings': settings.toJson(),
    'orders': orders.map((e) => e.toJson()).toList(),
    'parcels': parcels.map((e) => e.toJson()).toList(),
    'products': products.map((e) => e.toJson()).toList(),
    'payments': payments.map((e) => e.toJson()).toList(),
    'bankAccounts': bankAccounts.map((e) => e.toJson()).toList(),
    'expenses': expenses.map((e) => e.toJson()).toList(),
    'adjustments': adjustments.map((e) => e.toJson()).toList(),
    'auditTrail': auditTrail.map((e) => e.toJson()).toList(),
    'syncLogs': syncLogs.map((e) => e.toJson()).toList(),
    // Courier credentials intentionally stay on this device only.
  };

  Future<void> _applyCloudData(Map<String, dynamic> data) async {
    List<T> read<T>(String key, T Function(Map<String, dynamic>) f) {
      final raw = data[key];
      if (raw is! List) return <T>[];
      return raw
          .whereType<Map>()
          .map((e) => f(e.cast<String, dynamic>()))
          .toList();
    }

    _applyingCloudData = true;
    try {
      if (data['settings'] is Map) {
        settings = AppSettings.fromJson(
          (data['settings'] as Map).cast<String, dynamic>(),
        );
      }
      orders = read<Order>('orders', Order.fromJson);
      parcels = read<Parcel>('parcels', Parcel.fromJson);
      products = read<Product>('products', Product.fromJson);
      payments = read<Payment>('payments', Payment.fromJson);
      bankAccounts = read<BankAccount>('bankAccounts', BankAccount.fromJson);
      expenses = read<Expense>('expenses', Expense.fromJson);
      adjustments = read<Adjustment>('adjustments', Adjustment.fromJson);
      auditTrail = read<AuditEntry>('auditTrail', AuditEntry.fromJson);
      syncLogs = read<SyncLog>('syncLogs', SyncLog.fromJson);
      await _save();
    } finally {
      _applyingCloudData = false;
    }
    notifyListeners();
  }

  // v2 intentionally ignores the old otp_verified_* value. Older builds
  // refreshed that value whenever a saved session was restored, which let
  // users keep logging in on later days without a new OTP.
  String _otpVerifiedKey(String email) =>
      'otp_verified_v2_${email.trim().toLowerCase()}';

  bool _otpVerifiedToday(String email) =>
      prefs.getString(_otpVerifiedKey(email)) == dateKey(DateTime.now());

  Future<void> _markOtpVerifiedToday(String email) =>
      prefs.setString(_otpVerifiedKey(email), dateKey(DateTime.now()));

  Future<void> restoreCloudSession() async {
    if (!cloud.configured) return;
    final restored = await cloud.restoreSession();
    if (restored == null) return;
    if (!_otpVerifiedToday(restored.email)) {
      // A saved Supabase session must not bypass the daily OTP check.
      // Force username/email + password login, followed by today's OTP.
      cloudSession = null;
      cloudOtpRequired = true;
      cloudStatus = 'Please login again. OTP verification is required today.';
      await cloud.clearSavedSession();
      notifyListeners();
      return;
    }
    cloudSession = restored;
    cloudOtpRequired = false;
    settings.ownerName = cloudSession!.name.isEmpty
        ? settings.ownerName
        : cloudSession!.name;
    settings.email = cloudSession!.email;
    cloudStatus = 'Cloud account connected';
    notifyListeners();
    unawaited(syncCloudNow(downloadFirst: true, silent: true));
  }

  Future<String?> startCloudRegister({
    required String name,
    required String username,
    required String businessName,
    required String phone,
    required String email,
    required String password,
  }) async {
    if (name.trim().isEmpty) return 'Please enter your full name.';
    if (!RegExp(r'^[a-zA-Z0-9_]{3,30}$').hasMatch(username.trim())) {
      return 'Username must be 3-30 letters, numbers or underscore.';
    }
    if (businessName.trim().isEmpty) {
      return 'Please enter your business name.';
    }
    if (phone.trim().length < 10) return 'Please enter your mobile number.';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email.trim())) {
      return 'Enter a valid email address.';
    }
    if (password.length < 6) {
      return 'Password must be at least 6 characters.';
    }
    try {
      final existing = await cloud.emailForUsername(username);
      if (existing != null &&
          existing.toLowerCase() != email.trim().toLowerCase()) {
        return 'This username is already taken.';
      }
      await cloud.registerWithPassword(
        name: name,
        username: username,
        businessName: businessName,
        phone: phone,
        email: email,
        password: password,
      );
      pendingCloudEmail = email.trim().toLowerCase();
      pendingCloudUsername = username.trim().toLowerCase();
      cloudStatus = 'OTP sent to $pendingCloudEmail';
      notifyListeners();
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> startCloudLogin({
    required String identifier,
    required String password,
  }) async {
    if (identifier.trim().isEmpty) {
      return 'Enter your username or email.';
    }
    if (password.isEmpty) return 'Enter your password.';
    try {
      var email = identifier.trim().toLowerCase();
      var username = '';
      if (!email.contains('@')) {
        username = email;
        final found = await cloud.emailForUsername(username);
        if (found == null) return 'Username or password is incorrect.';
        email = found.toLowerCase();
      }
      final session = await cloud.checkPassword(
        email: email,
        password: password,
      );
      pendingCloudEmail = email;
      pendingCloudUsername = username;
      if (_otpVerifiedToday(email)) {
        cloudSession = session;
        await cloud.saveSession(session);
        settings.email = email;
        if (username.isNotEmpty) settings.username = username;
        cloudOtpRequired = false;
        await syncCloudNow(downloadFirst: true, silent: true);
        notifyListeners();
        return null;
      }
      cloudOtpRequired = true;
      await cloud.sendEmailOtp(
        name: '',
        email: email,
        username: username,
        createUser: false,
      );
      pendingCloudEmail = email;
      pendingCloudUsername = username;
      cloudStatus = 'OTP sent to $email';
      notifyListeners();
      return null;
    } catch (e) {
      final text = e.toString().toLowerCase();
      if (text.contains('invalid') || text.contains('credentials')) {
        return 'Username/email or password is incorrect.';
      }
      return e.toString();
    }
  }

  Future<String?> startForgotPassword(String identifier) async {
    if (identifier.trim().isEmpty) return 'Enter your username or email.';
    try {
      var email = identifier.trim().toLowerCase();
      var username = '';
      if (!email.contains('@')) {
        username = email;
        final found = await cloud.emailForUsername(username);
        if (found == null) return 'No registered account found.';
        email = found.toLowerCase();
      }
      await cloud.sendEmailOtp(
        name: '',
        email: email,
        username: username,
        createUser: false,
      );
      pendingCloudEmail = email;
      pendingCloudUsername = username;
      cloudStatus = 'OTP sent to $email';
      notifyListeners();
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> resetPasswordWithOtp({
    required String code,
    required String newPassword,
  }) async {
    if (code.trim().length < 6) return 'Enter the 6-digit OTP code.';
    if (newPassword.length < 6) {
      return 'Password must be at least 6 characters.';
    }
    try {
      cloudSession = await cloud.verifyEmailOtp(
        name: settings.ownerName,
        email: pendingCloudEmail,
        code: code,
      );
      await _markOtpVerifiedToday(cloudSession!.email);
      cloudOtpRequired = false;
      await cloud.updatePassword(cloudSession!, newPassword);
      settings.email = cloudSession!.email;
      if (pendingCloudUsername.isNotEmpty) {
        settings.username = pendingCloudUsername;
      }
      await syncCloudNow(downloadFirst: true);
      settings.email = cloudSession!.email;
      if (pendingCloudUsername.isNotEmpty) {
        settings.username = pendingCloudUsername;
      }
      await _save();
      notifyListeners();
      return null;
    } catch (e) {
      cloudSession = null;
      return e.toString();
    }
  }

  Future<String?> verifyCloudOtp({
    required String name,
    required String email,
    required String code,
    String businessName = '',
    String phone = '',
    String username = '',
  }) async {
    if (code.trim().length < 6) return 'Enter the 6-digit OTP code.';
    try {
      cloudSession = await cloud.verifyEmailOtp(
        name: name,
        email: email,
        code: code,
      );
      await _markOtpVerifiedToday(cloudSession!.email);
      cloudOtpRequired = false;
      settings.ownerName = cloudSession!.name.isEmpty
          ? name.trim()
          : cloudSession!.name;
      settings.email = cloudSession!.email;
      if (businessName.trim().isNotEmpty) {
        settings.businessName = businessName.trim();
      }
      if (phone.trim().isNotEmpty) settings.phone = phone.trim();
      await syncCloudNow(downloadFirst: true);
      // Registration details must permanently remain in the cloud profile,
      // even if an older cloud copy was downloaded during login.
      settings.ownerName = name.trim().isEmpty
          ? settings.ownerName
          : name.trim();
      settings.email = cloudSession!.email;
      if (businessName.trim().isNotEmpty) {
        settings.businessName = businessName.trim();
      }
      if (phone.trim().isNotEmpty) settings.phone = phone.trim();
      if (username.trim().isNotEmpty) {
        settings.username = username.trim().toLowerCase();
      }
      await _save();
      await syncCloudNow();
      if (settings.username.isNotEmpty) {
        await cloud.saveProfile(
          cloudSession!,
          username: settings.username,
          name: settings.ownerName,
          businessName: settings.businessName,
          phone: settings.phone,
        );
      }
      notifyListeners();
      return null;
    } catch (e) {
      cloudSession = null;
      return e.toString();
    }
  }

  Future<Map<String, dynamic>?> mySubscription() async {
    if (cloudSession == null) return null;
    try {
      return await cloud.mySubscription(cloudSession!);
    } catch (_) {
      return null;
    }
  }

  Future<String?> requestSubscription(String plan) async {
    if (cloudSession == null) return 'Please login first.';
    try {
      await cloud.requestSubscription(cloudSession!, plan);
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> syncCloudNow({
    bool downloadFirst = false,
    bool silent = false,
  }) async {
    var session = cloudSession;
    if (session == null) return 'Please login to your cloud account first.';
    if (cloudSyncing) return null;
    cloudSyncing = true;
    if (!silent) {
      cloudStatus = 'Syncing cloud data...';
      notifyListeners();
    }
    try {
      if (session.isExpired) {
        session = await cloud.refresh(session);
        cloudSession = session;
      }
      if (downloadFirst) {
        final remote = await cloud.downloadData(session);
        if (remote != null) {
          await _applyCloudData(remote);
          cloudStatus = 'Cloud data downloaded securely';
          return null;
        }
      }
      await cloud.uploadData(session, _cloudDataMap());
      cloudStatus = 'Cloud data synced securely';
      return null;
    } catch (e) {
      cloudStatus = e.toString();
      return silent ? null : e.toString();
    } finally {
      cloudSyncing = false;
      notifyListeners();
    }
  }

  void _audit(String action, String detail) {
    auditTrail.insert(
      0,
      AuditEntry(
        id: uid(),
        timestamp: DateTime.now().toIso8601String(),
        action: action,
        detail: detail,
      ),
    );
    if (auditTrail.length > 500) auditTrail = auditTrail.sublist(0, 500);
  }

  // ---- local account / login ----
  String _hashPassword(String password, String salt) {
    var digest = sha256.convert(utf8.encode('$salt::$password')).bytes;
    for (var i = 0; i < 10000; i++) {
      digest = sha256.convert([...digest, ...utf8.encode(salt)]).bytes;
    }
    return base64Encode(digest);
  }

  Future<void> _saveAuth() async {
    if (authAccount == null) {
      await prefs.remove('ecom_auth_account');
    } else {
      await prefs.setString(
        'ecom_auth_account',
        jsonEncode(authAccount!.toJson()),
      );
    }
    if (sessionEmail.isEmpty) {
      await prefs.remove('ecom_auth_session');
    } else {
      await prefs.setString('ecom_auth_session', sessionEmail);
    }
  }

  Future<String?> registerAccount({
    required String name,
    required String email,
    required String password,
  }) async {
    final cleanName = name.trim();
    final cleanEmail = email.trim().toLowerCase();
    if (cleanName.isEmpty) return 'Name is required.';
    if (!cleanEmail.contains('@') || !cleanEmail.contains('.')) {
      return 'Enter a valid email address.';
    }
    if (password.length < 6) {
      return 'Password must be at least 6 characters.';
    }
    if (authAccount != null) {
      return 'An account already exists on this device. Please login.';
    }
    final random = Random.secure();
    final salt = base64Encode(
      List<int>.generate(18, (_) => random.nextInt(256)),
    );
    authAccount = AuthAccount(
      name: cleanName,
      email: cleanEmail,
      salt: salt,
      passwordHash: _hashPassword(password, salt),
      createdAt: DateTime.now().toIso8601String(),
    );
    sessionEmail = cleanEmail;
    settings.ownerName = cleanName;
    settings.email = cleanEmail;
    await _saveAuth();
    await persist();
    return null;
  }

  Future<String?> loginAccount({
    required String email,
    required String password,
  }) async {
    final account = authAccount;
    if (account == null) {
      return 'No account exists on this device yet. Please sign up first.';
    }
    if (email.trim().toLowerCase() != account.email.toLowerCase() ||
        _hashPassword(password, account.salt) != account.passwordHash) {
      return 'Email or password is incorrect.';
    }
    sessionEmail = account.email;
    settings.ownerName = account.name;
    settings.email = account.email;
    await _saveAuth();
    await persist();
    return null;
  }

  Future<void> logout() async {
    _cloudUploadTimer?.cancel();
    final session = cloudSession;
    cloudSession = null;
    cloudStatus = '';
    if (session != null) await cloud.logout(session);
    sessionEmail = '';
    await _saveAuth();
    notifyListeners();
  }

  Future<String?> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final account = authAccount;
    if (account == null || !isLoggedIn) return 'Please login first.';
    if (_hashPassword(currentPassword, account.salt) != account.passwordHash) {
      return 'Current password is incorrect.';
    }
    if (newPassword.length < 6) {
      return 'New password must be at least 6 characters.';
    }
    final random = Random.secure();
    account.salt = base64Encode(
      List<int>.generate(18, (_) => random.nextInt(256)),
    );
    account.passwordHash = _hashPassword(newPassword, account.salt);
    await _saveAuth();
    notifyListeners();
    return null;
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
  List<Payment> get filteredPayments =>
      payments.where((p) => _inScope(p.date, p.courier)).toList();
  List<Expense> get filteredExpenses =>
      expenses.where((e) => activeDateFilter.includes(e.date)).toList();

  double parcelNetReceived(Parcel p) {
    if (p.settlementAmount <= 0) return 0;
    final tax = p.tax > 0
        ? p.tax
        : (p.deliveryCharges + p.returnCharges) * 0.05;
    final net = p.codAmount - p.deliveryCharges - p.returnCharges - tax;
    // TCS payment log may report gross settled COD. Exact account amount is
    // gross minus courier charges and 5% tax.
    if (p.settlementAmount >= p.codAmount - 1) {
      return net > 0 ? net : 0;
    }
    return p.settlementAmount;
  }

  // ---- dashboard stats ----
  DashboardStats get stats {
    final ps = filteredParcels;
    final os = filteredOrders;
    final pays = filteredPayments;
    final exps = filteredExpenses;

    int count(String s) => ps.where((p) => p.status == s).length;
    final delivered = count('delivered');
    final returned = count('returned') + count('return_in_transit');
    final inTransit = count('in_transit');
    final pending = count('booked');

    double sum(Iterable<double> xs) => xs.fold(0.0, (a, b) => a + b);
    final deliveredParcels = ps.where((p) => p.status == 'delivered');
    final deliveredCod = sum(deliveredParcels.map((p) => p.codAmount));
    final totalCod = sum(ps.map((p) => p.codAmount));
    final returnedCod = sum(
      ps
          .where(
            (p) => p.status == 'returned' || p.status == 'return_in_transit',
          )
          .map((p) => p.codAmount),
    );
    final paymentRecordsTotal = sum(pays.map((p) => p.amount));
    final settledParcelTotal = sum(
      deliveredParcels
          .where((p) => p.paymentStatus == 'settled')
          .map(parcelNetReceived),
    );
    // Courier APIs may report either payment batches or settled amount per
    // parcel. Use the larger verified total so the same money is not counted
    // twice when both are available.
    final manualReceived = sum(
      pays.where((p) => p.note == 'Manual received').map((p) => p.amount),
    );
    final adjustmentTotal = sum(
      adjustments
          .where(
            (a) =>
                (courierFilter == 'All' || a.courier == courierFilter) &&
                activeDateFilter.includes(a.date),
          )
          .map((a) => a.amount),
    );
    final codReceived =
        max(paymentRecordsTotal - manualReceived, settledParcelTotal) +
        manualReceived +
        adjustmentTotal;
    final courierCharges = sum(
      ps
          .where(
            (p) => p.status != 'returned' && p.status != 'return_in_transit',
          )
          .map((p) => p.deliveryCharges),
    );
    final returnCharges = sum(
      ps.map(
        (p) =>
            p.returnCharges +
            ((p.status == 'returned' || p.status == 'return_in_transit') &&
                    p.returnCharges == 0
                ? p.deliveryCharges
                : 0),
      ),
    );
    final fetchedTax = sum(ps.map((p) => p.tax));
    final tax =
        (fetchedTax > 0
            ? fetchedTax
            : (courierCharges + returnCharges) * 0.05) +
        sum(os.where((o) => o.status == 'delivered').map((o) => o.tax));
    final parcelCns = ps.map((p) => p.cn.trim().toLowerCase()).toSet();
    final productCost =
        sum(
          deliveredParcels.map(
            (p) => (p.productCost + p.packingCost) * p.productQuantity,
          ),
        ) +
        sum(
          os
              .where(
                (o) =>
                    o.status == 'delivered' &&
                    !parcelCns.contains(
                      o.trackingNumber.trim().toLowerCase(),
                    ) &&
                    !ps.any(
                      (p) =>
                          p.courier == o.courier &&
                          p.bookingDate == o.bookingDate &&
                          (p.codAmount - o.codAmount).abs() < 1 &&
                          (o.customerName.isEmpty ||
                              p.consignee.toLowerCase() ==
                                  o.customerName.toLowerCase()),
                    ),
              )
              .map(
                (o) => o.productCost * o.quantity + o.packingCost * o.quantity,
              ),
        );
    final adExpenses = sum(exps.map((e) => e.amount));
    final grossProfit = deliveredCod - productCost;
    final netProfit =
        deliveredCod -
        courierCharges -
        returnCharges -
        productCost -
        tax -
        adExpenses;

    return DashboardStats(
      totalBooked: ps.length,
      delivered: delivered,
      returned: returned,
      inTransit: inTransit,
      pending: pending,
      totalCod: totalCod,
      deliveredCod: deliveredCod,
      returnedCod: returnedCod,
      codReceived: codReceived,
      codPending:
          deliveredCod - courierCharges - returnCharges - tax - codReceived,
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
      out.putIfAbsent(
        p.courier,
        () => {'total': 0, 'delivered': 0, 'returned': 0},
      );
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
  void assignProductsToParcels() {
    for (final parcel in parcels) {
      Product? match;
      final order = orders.where(
        (o) =>
            o.trackingNumber.trim().toLowerCase() ==
                parcel.cn.trim().toLowerCase() &&
            o.trackingNumber.trim().isNotEmpty,
      );
      if (order.isNotEmpty) {
        final o = order.first;
        parcel.productId = o.productId;
        parcel.productName = o.productName;
        parcel.productQuantity = o.quantity;
        parcel.productCost = o.productCost;
        parcel.packingCost = o.packingCost;
        continue;
      }
      String norm(String value) =>
          value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
      final ref = norm('${parcel.orderRef} ${parcel.rawStatus}');
      for (final product in products) {
        final sku = norm(product.sku);
        final name = norm(product.name);
        if ((sku.isNotEmpty && ref.contains(sku)) ||
            (name.isNotEmpty && ref.contains(name))) {
          match = product;
          break;
        }
      }
      match ??= products.length == 1 ? products.first : null;
      if (match == null) {
        final priceMatches = products
            .where(
              (product) => product.allSellingPrices.any(
                (price) => price > 0 && (parcel.codAmount - price).abs() < 1,
              ),
            )
            .toList();
        if (priceMatches.length == 1) match = priceMatches.first;
      }
      if (match == null) continue;
      var qty = parcel.productQuantity < 1 ? 1 : parcel.productQuantity;
      for (final price in match.allSellingPrices) {
        if (price <= 0 || parcel.codAmount <= 0) continue;
        final ratio = parcel.codAmount / price;
        if ((ratio - ratio.round()).abs() < 0.02 &&
            ratio.round() >= 1 &&
            ratio.round() <= 10) {
          qty = ratio.round();
          break;
        }
      }
      parcel.productId = match.id;
      parcel.productName = match.name;
      parcel.productQuantity = qty;
      parcel.productCost = match.purchaseCost + match.otherExpenses;
      parcel.packingCost = match.packingCost;
    }
  }

  Future<void> saveParcel(Parcel p) async {
    final i = parcels.indexWhere((e) => e.id == p.id);
    if (i >= 0) {
      parcels[i] = p;
      _audit('Parcel updated', 'CN ${p.cn} → ${statusLabels[p.status]}');
    } else {
      parcels.add(p);
      _audit('Parcel added', 'CN ${p.cn} (${p.courier})');
    }
    assignProductsToParcels();
    await persist();
  }

  Future<void> deleteParcel(String id) async {
    parcels.removeWhere((e) => e.id == id);
    await persist();
  }

  String _csvDate(String raw, String courier) {
    final value = raw.trim();
    if (value.isEmpty) return '';
    final iso = DateTime.tryParse(value);
    if (iso != null) return dateKey(iso);
    final m = RegExp(r'(\d{1,2})[-/](\d{1,2})[-/](\d{2,4})').firstMatch(value);
    if (m == null) return value;
    var year = int.parse(m.group(3)!);
    if (year < 100) year += 2000;
    var first = int.parse(m.group(1)!);
    var second = int.parse(m.group(2)!);
    // TCS reports use MM/DD/YYYY; Leopards uses DD/MM/YY.
    final dayFirst = courier == 'Leopards' || first > 12;
    final day = dayFirst ? first : second;
    final month = dayFirst ? second : first;
    return dateKey(DateTime(year, month, day));
  }

  /// Manual parcel/report upload. Existing CNs are updated with any new
  /// status, charges, tax and payment details instead of being skipped.
  /// Returns (added, updated).
  Future<(int, int)> importParcelsCsv(
    String csvText, {
    String defaultCourier = 'TCS',
  }) async {
    final rows = parseCsv(csvText);
    if (rows.isEmpty) return (0, 0);
    String norm(String h) =>
        h.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final header = rows.first.map(norm).toList();
    int col(List<String> names) {
      for (final name in names) {
        final i = header.indexOf(norm(name));
        if (i >= 0) return i;
      }
      return -1;
    }

    final cnI = col([
      'cn',
      'consignment number',
      'consginment number',
      'tracking number',
      'track number',
      'booked packet cn',
      'consignmentNumber',
    ]);
    final refI = col([
      'ref',
      'customer reference',
      'order ref',
      'orderRefNo',
      'booked packet order id',
      'order id',
    ]);
    final dateI = col(['booking_date', 'booking date', 'transaction date']);
    final consigneeI = col([
      'consignee',
      'consginee',
      'consignment name eng',
      'customer name',
    ]);
    final addressI = col([
      'address',
      'customer address',
      'consignee address',
      'consignment address',
    ]);
    final phoneI = col([
      'phone',
      'consignee phone',
      'customer phone',
      'consignment phone',
    ]);
    final cityI = col([
      'city',
      'destination',
      'destination city',
      'destination city name',
    ]);
    final statusI = col([
      'status',
      'delivery status',
      'booked packet status',
      'rrstatus',
      'transaction status',
    ]);
    final codI = col([
      'cod',
      'cod amount',
      'booked packet collect amount',
      'invoice payment',
      'collect amount',
    ]);
    final shipI = col([
      'shipping_charge',
      'shipping chg',
      'delivery charges',
      'shipment charges',
      'transaction fee',
    ]);
    final returnI = col(['return charges', 'reversal fee']);
    final taxI = col(['tax', 'gst amount', 'transaction tax']);
    final whGstI = col(['whgst']);
    final whItI = col(['whit']);
    final addWhItI = col(['addwhit']);
    final courierI = col(['courier']);
    final paymentStatusI = col(['payment status', 'pay status name']);
    final settlementAmountI = col([
      'balance payable',
      'amount paid',
      'settlement amount',
      'net payable',
    ]);
    final settlementDateI = col([
      'payment date',
      'invoice cheque date',
      'settlement date',
      'paid on',
    ]);
    final settlementRefI = col([
      'payment period',
      'invoice cheque no',
      'chequeno',
      'cheque no',
      'instrument number',
      'payment id',
    ]);
    String cell(List<String> r, int i) =>
        i >= 0 && i < r.length ? r[i].trim() : '';

    var added = 0;
    var updated = 0;
    for (final row in rows.skip(1)) {
      final cn = cell(row, cnI == -1 ? 0 : cnI);
      if (cn.isEmpty) continue;
      final courier = cell(row, courierI).isEmpty
          ? defaultCourier
          : cell(row, courierI);
      var index = parcels.indexWhere(
        (p) => p.courier == courier && p.cn.toLowerCase() == cn.toLowerCase(),
      );
      if (index < 0) {
        index = parcels.indexWhere(
          (p) => p.cn.toLowerCase() == cn.toLowerCase(),
        );
      }
      final isNew = index < 0;
      final parcel = isNew
          ? Parcel(
              id: uid() + cn,
              cn: cn,
              courier: courier,
              bookingDate: dateKey(DateTime.now()),
            )
          : parcels[index];
      if (isNew) parcels.add(parcel);

      parcel.courier = courier;
      if (cell(row, refI).isNotEmpty) parcel.orderRef = cell(row, refI);
      final booking = _csvDate(cell(row, dateI), courier);
      if (booking.isNotEmpty) parcel.bookingDate = booking;
      if (cell(row, consigneeI).isNotEmpty) {
        parcel.consignee = cell(row, consigneeI);
      }
      if (cell(row, phoneI).isNotEmpty) parcel.phone = cell(row, phoneI);
      if (cell(row, addressI).isNotEmpty) {
        parcel.address = cell(row, addressI);
      }
      if (cell(row, cityI).isNotEmpty) parcel.city = cell(row, cityI);
      final rawStatus = cell(row, statusI);
      if (rawStatus.isNotEmpty) {
        parcel.rawStatus = rawStatus;
        parcel.status = normalizeStatus(rawStatus);
      }
      if (toDouble(cell(row, codI)) > 0) {
        parcel.codAmount = toDouble(cell(row, codI));
      }
      if (toDouble(cell(row, shipI)) > 0) {
        parcel.deliveryCharges = toDouble(cell(row, shipI));
        parcel.actualCharges = parcel.deliveryCharges;
      }
      if (toDouble(cell(row, returnI)) > 0) {
        parcel.returnCharges = toDouble(cell(row, returnI));
      }
      final tax =
          toDouble(cell(row, taxI)) +
          toDouble(cell(row, whGstI)) +
          toDouble(cell(row, whItI)) +
          toDouble(cell(row, addWhItI));
      if (tax > 0) parcel.tax = tax;
      if (toDouble(cell(row, settlementAmountI)) != 0) {
        parcel.settlementAmount = toDouble(cell(row, settlementAmountI));
      }
      final settlementDate = _csvDate(cell(row, settlementDateI), courier);
      if (settlementDate.isNotEmpty) parcel.settlementDate = settlementDate;
      final settlementRef = cell(row, settlementRefI);
      if (settlementRef.isNotEmpty &&
          !RegExp(r'^\*+$').hasMatch(settlementRef)) {
        parcel.settlementReference = settlementRef;
      }
      final paymentStatus = cell(row, paymentStatusI).toLowerCase();
      if (paymentStatus == 'y' ||
          paymentStatus.contains('paid') && !paymentStatus.contains('unpaid') ||
          paymentStatus.contains('settled')) {
        parcel.paymentStatus = 'settled';
      }
      if (isNew) {
        added++;
      } else {
        updated++;
      }
    }
    if (added + updated > 0) {
      _audit('Manual upload', '$added parcels added, $updated updated');
    }
    await persist();
    return (added, updated);
  }

  /// Paste many CNs at once. They are saved as booked parcels, then the
  /// caller can sync the courier to fetch every available detail.
  Future<(int, int)> addBulkCns(String courier, String text) async {
    final cns = text
        .split(RegExp(r'[\s,;]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet();
    var added = 0;
    var skipped = 0;
    for (final cn in cns) {
      final exists = parcels.any(
        (p) => p.courier == courier && p.cn.toLowerCase() == cn.toLowerCase(),
      );
      if (exists) {
        skipped++;
      } else {
        parcels.add(
          Parcel(
            id: uid() + cn,
            cn: cn,
            courier: courier,
            bookingDate: dateKey(DateTime.now()),
          ),
        );
        added++;
      }
    }
    if (added > 0) _audit('Bulk CNs added', '$added $courier CNs');
    await persist();
    return (added, skipped);
  }

  /// Settlement CSV import: rows with a CN column (and optional amount/date/ref).
  /// Matching parcels are marked Settled. Returns (matched, unmatched CNs).
  Future<(int, List<String>)> importSettlementCsv(String csvText) async {
    final rows = parseCsv(csvText);
    if (rows.isEmpty) return (0, <String>[]);
    String norm(String h) =>
        h.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final header = rows.first.map(norm).toList();
    int col(List<String> names) {
      for (final name in names) {
        final i = header.indexOf(norm(name));
        if (i >= 0) return i;
      }
      return -1;
    }

    final cnI = col(['cn', 'consignment number', 'tracking number']);
    final amountI = col([
      'amount',
      'amount paid',
      'balance payable',
      'settlement amount',
      'net payable',
    ]);
    final dateI = col(['date', 'payment date', 'invoice cheque date']);
    final refI = col([
      'reference',
      'invoice cheque no',
      'chequeno',
      'instrument number',
      'payment id',
      'transaction id',
    ]);
    String cell(List<String> r, int i) =>
        i >= 0 && i < r.length ? r[i].trim() : '';
    final unmatched = <String>[];
    var matched = 0;
    for (final row in rows.skip(1)) {
      final cn = cell(row, cnI == -1 ? 0 : cnI);
      if (cn.isEmpty) continue;
      final i = parcels.indexWhere(
        (p) => p.cn.toLowerCase() == cn.toLowerCase(),
      );
      if (i >= 0) {
        parcels[i].paymentStatus = 'settled';
        if (toDouble(cell(row, amountI)) != 0) {
          parcels[i].settlementAmount = toDouble(cell(row, amountI));
        }
        final d = _csvDate(cell(row, dateI), parcels[i].courier);
        if (d.isNotEmpty) parcels[i].settlementDate = d;
        if (cell(row, refI).isNotEmpty) {
          parcels[i].settlementReference = cell(row, refI);
        }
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
            note: 'Cost updated',
          ),
        );
      }
      products[i] = p;
      _audit('Product updated', p.name);
    } else {
      p.costHistory.insert(
        0,
        CostHistoryEntry(
          date: dateKey(DateTime.now()),
          cost: p.totalCost,
          note: 'Initial cost',
        ),
      );
      products.add(p);
      _audit('Product added', p.name);
    }
    assignProductsToParcels();
    await persist();
  }

  Future<void> deleteProduct(String id) async {
    products.removeWhere((e) => e.id == id);
    await persist();
  }

  // ---- payments ----
  bool transactionIdExists(String txId, [String? exceptId]) => payments.any(
    (p) =>
        p.transactionId.trim().toLowerCase() == txId.trim().toLowerCase() &&
        p.id != exceptId,
  );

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
      _audit(
        'Payment recorded',
        '${p.courier} — ${p.transactionId} — ${p.amount}',
      );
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
    _audit('Manual adjustment', '${a.courier} — ${a.amount} — ${a.reason}');
    await persist();
  }

  Future<void> deleteAdjustment(String id) async {
    adjustments.removeWhere((a) => a.id == id);
    await persist();
  }

  Future<Parcel?> markInventoryReceived(String code) async {
    final clean = code.trim().toLowerCase();
    for (final parcel in parcels) {
      if (parcel.cn.trim().toLowerCase() == clean ||
          parcel.orderRef.trim().toLowerCase() == clean) {
        parcel.inventoryReceived = true;
        parcel.inventoryReceivedDate = dateKey(DateTime.now());
        if (parcel.status == 'return_in_transit') parcel.status = 'returned';
        await persist();
        return parcel;
      }
    }
    return null;
  }

  Future<Parcel?> markInventoryGiven(String code) async {
    final clean = code.trim().toLowerCase();
    for (final parcel in parcels) {
      if (parcel.cn.trim().toLowerCase() == clean ||
          parcel.orderRef.trim().toLowerCase() == clean) {
        parcel.inventoryGiven = true;
        parcel.inventoryGivenDate = dateKey(DateTime.now());
        await persist();
        return parcel;
      }
    }
    return null;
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
      courierConnections.firstWhere(
        (c) => c.courier == courier,
        orElse: () => CourierConnection(courier: courier),
      );

  Future<void> saveConnection(CourierConnection c) async {
    c.connected = c.hasRequiredCredentials;
    final i = courierConnections.indexWhere((e) => e.courier == c.courier);
    if (i >= 0) {
      courierConnections[i] = c;
    } else {
      courierConnections.add(c);
    }
    await persist();
  }

  Future<String> testConnection(CourierConnection c) async {
    final sample = parcels
        .where((p) => p.courier == c.courier && p.cn.trim().isNotEmpty)
        .map((p) => p.cn)
        .firstOrNull;
    try {
      final message = await courierApi.testConnection(c, sampleCn: sample);
      c.connected = c.hasRequiredCredentials;
      c.lastSyncMessage = message;
      await saveConnection(c);
      return message;
    } catch (e) {
      final message = e is CourierApiException ? e.message : e.toString();
      c.lastSyncMessage = 'Error: $message';
      await saveConnection(c);
      return message;
    }
  }

  bool get autoSyncDue {
    if (!isLoggedIn) return false;
    final now = DateTime.now();
    for (final c in courierConnections) {
      if (!c.autoSync || !c.hasRequiredCredentials) continue;
      final last = DateTime.tryParse(c.lastSyncAt ?? '');
      if (last == null || now.difference(last).inMinutes >= 30) return true;
    }
    return false;
  }

  Future<List<SyncLog>> syncAllCouriers({String trigger = 'manual'}) async {
    final logs = <SyncLog>[];
    for (final c in courierConnections) {
      if (!c.hasRequiredCredentials) continue;
      if (trigger == 'auto' && !c.autoSync) continue;
      logs.add(await syncCourier(c.courier, trigger: trigger));
    }
    return logs;
  }

  Future<SyncLog> syncCourier(
    String courier, {
    String trigger = 'manual',
  }) async {
    final conn = connectionFor(courier);
    if (syncingCouriers.contains(courier)) {
      return SyncLog(
        id: uid(),
        timestamp: DateTime.now().toIso8601String(),
        courier: courier,
        trigger: trigger,
        success: false,
        message: '$courier sync is already running.',
      );
    }
    syncingCouriers.add(courier);
    notifyListeners();
    final started = DateTime.now();
    var checked = 0;
    var updated = 0;
    var imported = 0;
    var failed = 0;
    var success = true;
    var message = '';
    try {
      if (!conn.hasRequiredCredentials) {
        throw CourierApiException(conn.credentialHint);
      }
      final courierParcels = parcels
          .where((p) => p.courier == courier)
          .toList();
      final canImportAccountHistory =
          ['PostEx', 'Leopards', 'M&P'].contains(courier) ||
          (courier == 'TCS' &&
              conn.username.trim().isNotEmpty &&
              conn.password.trim().isNotEmpty &&
              conn.accountNumber.trim().isNotEmpty);
      if (courierParcels.isEmpty && !canImportAccountHistory) {
        message = courier == 'TCS'
            ? 'Fill TCS eCom username, password and customer number for full history, or add/import a CN first.'
            : 'No $courier parcels yet. Add/import a CN first, then sync.';
      } else {
        final result = await courierApi.fetch(conn, courierParcels);
        checked = result.checked;
        failed = result.errors.length;
        for (final update in result.updates) {
          final wasImported = _applyCourierUpdate(courier, update);
          if (wasImported) {
            imported++;
          } else {
            updated++;
          }
        }
        for (final payment in result.payments) {
          final exists = payments.any(
            (p) =>
                p.courier == courier &&
                p.transactionId.toLowerCase() ==
                    payment.reference.toLowerCase(),
          );
          if (!exists) {
            payments.add(
              Payment(
                id: uid() + payment.reference,
                date: payment.date,
                courier: courier,
                transactionId: payment.reference,
                amount: payment.amount,
                bankRef: payment.reference,
                method: payment.method,
                note: payment.note,
              ),
            );
          }
        }
        success = result.errors.isEmpty;
        message = result.errors.isEmpty
            ? '$courier sync complete: $checked checked, $updated updated, $imported imported.'
            : '$courier sync finished with ${result.errors.length} error(s): ${result.errors.take(3).join(' | ')}';
      }
    } catch (e) {
      success = false;
      failed = checked == 0 ? 1 : failed;
      message = e is CourierApiException ? e.message : e.toString();
    } finally {
      syncingCouriers.remove(courier);
    }

    conn.connected = conn.hasRequiredCredentials;
    conn.lastSyncAt = started.toIso8601String();
    conn.lastSyncMessage = success ? message : 'Error: $message';
    final log = SyncLog(
      id: uid(),
      timestamp: DateTime.now().toIso8601String(),
      courier: courier,
      trigger: trigger,
      success: success,
      checked: checked,
      updated: updated,
      imported: imported,
      failed: failed,
      message: message,
    );
    syncLogs.insert(0, log);
    if (syncLogs.length > 100) syncLogs = syncLogs.sublist(0, 100);
    _audit('Courier sync', '$courier — $message');
    await persist();
    return log;
  }

  bool _applyCourierUpdate(String courier, CourierParcelUpdate update) {
    var index = parcels.indexWhere(
      (p) =>
          p.courier == courier && p.cn.toLowerCase() == update.cn.toLowerCase(),
    );
    var imported = false;
    Parcel parcel;
    if (index < 0) {
      parcel = Parcel(
        id: uid() + update.cn,
        cn: update.cn,
        courier: courier,
        bookingDate: update.bookingDate.isEmpty
            ? dateKey(DateTime.now())
            : update.bookingDate,
      );
      parcels.add(parcel);
      imported = true;
    } else {
      parcel = parcels[index];
    }

    parcel.status = update.status;
    parcel.rawStatus = update.rawStatus;
    parcel.lastSyncedAt = DateTime.now().toIso8601String();
    if (update.history.isNotEmpty) parcel.trackingHistory = update.history;
    if (update.consignee.isNotEmpty) parcel.consignee = update.consignee;
    if (update.phone.isNotEmpty) parcel.phone = update.phone;
    if (update.address.isNotEmpty) parcel.address = update.address;
    if (update.city.isNotEmpty) parcel.city = update.city;
    if (update.orderRef.isNotEmpty) parcel.orderRef = update.orderRef;
    if (update.bookingDate.isNotEmpty) parcel.bookingDate = update.bookingDate;
    if (update.deliveryDate != null) parcel.deliveryDate = update.deliveryDate;
    if (update.returnDate != null) parcel.returnDate = update.returnDate;
    if (update.codAmount > 0) parcel.codAmount = update.codAmount;
    if (update.deliveryCharges > 0) {
      parcel.deliveryCharges = update.deliveryCharges;
      parcel.actualCharges = update.deliveryCharges;
    }
    if (update.returnCharges > 0) parcel.returnCharges = update.returnCharges;
    if (update.tax > 0) parcel.tax = update.tax;
    if (update.settlementAmount != 0) {
      parcel.settlementAmount = update.settlementAmount;
    }
    if (update.settlementDate != null) {
      parcel.settlementDate = update.settlementDate;
    }
    if (update.settlementReference.isNotEmpty &&
        !RegExp(r'^\*+$').hasMatch(update.settlementReference)) {
      parcel.settlementReference = update.settlementReference;
    }
    if (update.settled == true) {
      parcel.paymentStatus = 'settled';
      if (parcel.settlementAmount == 0 && parcel.codAmount > 0) {
        final net =
            parcel.codAmount -
            parcel.deliveryCharges -
            parcel.returnCharges -
            parcel.tax;
        parcel.settlementAmount = net > 0 ? net : 0;
      }
    } else if (update.settled == false && parcel.paymentStatus != 'settled') {
      parcel.paymentStatus = 'pending';
    }

    for (final order in orders) {
      if (order.trackingNumber.toLowerCase() != update.cn.toLowerCase()) {
        continue;
      }
      if (order.courier != courier && order.courier.isNotEmpty) continue;
      order.status = update.status;
      if (update.deliveryCharges > 0) {
        order.deliveryCharges = update.deliveryCharges;
      }
      if (update.tax > 0) order.tax = update.tax;
      if (update.settled == true) order.paymentStatus = 'settled';
    }
    return imported;
  }

  // ---- audit ----
  CourierAudit auditFor(String courier) {
    final ps = parcels.where((p) => p.courier == courier);
    final delivered = ps.where((p) => p.status == 'delivered');
    final expectedCod = delivered.fold<double>(0, (a, p) => a + p.codAmount);
    final charges = ps.fold<double>(0, (a, p) => a + p.deliveryCharges);
    final other = ps.fold<double>(0, (a, p) => a + p.returnCharges + p.tax);
    final expectedNet = expectedCod - charges - other;
    final paymentRecordsTotal = payments
        .where((p) => p.courier == courier)
        .fold<double>(0, (a, p) => a + p.amount);
    final settledParcelTotal = delivered
        .where((p) => p.paymentStatus == 'settled')
        .fold<double>(0, (a, p) => a + parcelNetReceived(p));
    final manualReceived = payments
        .where((p) => p.courier == courier && p.note == 'Manual received')
        .fold<double>(0, (a, p) => a + p.amount);
    final received =
        max(paymentRecordsTotal - manualReceived, settledParcelTotal) +
        manualReceived;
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

  /// In-app alerts computed from current data (shown in Notifications).
  List<String> get alerts {
    final out = <String>[];
    if (!settings.notifications['outstanding']!) {
      return out;
    }
    for (final c in couriers) {
      final a = auditFor(c);
      if (a.outstanding > 0) {
        out.add(
          '$c payment remaining: PKR ${a.outstanding.toStringAsFixed(0)}.',
        );
      }
    }
    if (settings.notifications['shipment_delayed']! &&
        delayedSettlements.isNotEmpty) {
      out.add(
        '${delayedSettlements.length} delivered parcel(s) unsettled for over 7 days.',
      );
    }
    if (settings.notifications['api_error'] ?? true) {
      for (final c in courierConnections) {
        if (c.lastSyncMessage.startsWith('Error:')) {
          out.add('${c.courier} sync error: ${c.lastSyncMessage.substring(7)}');
        }
      }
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
    syncLogs = [];
    await _save();
    notifyListeners();
  }

  String exportAllJson() {
    return const JsonEncoder.withIndent('  ').convert(_cloudDataMap());
  }

  // ---- CSV exports ----
  String ordersCsv() {
    final rows = <List<String>>[
      [
        'OrderID',
        'Customer',
        'Phone',
        'City',
        'Product',
        'Qty',
        'SellingPrice',
        'COD',
        'ProductCost',
        'Courier',
        'Tracking',
        'Status',
        'PaymentStatus',
        'BookingDate',
        'Profit',
      ],
      ...orders.map(
        (o) => [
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
        ],
      ),
    ];
    return toCsv(rows);
  }

  String parcelsCsv() {
    final rows = <List<String>>[
      [
        'CN',
        'ref',
        'booking_date',
        'consignee',
        'phone',
        'address',
        'city',
        'courier',
        'status',
        'COD',
        'shipping_charge',
        'return_charge',
        'tax',
        'delivery_date',
        'return_date',
        'payment_status',
        'net_payable',
        'settlement_received',
        'settlement_date',
        'settlement_reference',
        'product_name',
        'product_quantity',
        'product_cost',
        'packing_cost',
      ],
      ...parcels.map(
        (p) => [
          p.cn,
          p.orderRef,
          p.bookingDate,
          p.consignee,
          p.phone,
          p.address,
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
          ((p.status == 'delivered' ? p.codAmount : 0) -
                  p.deliveryCharges -
                  p.returnCharges -
                  p.tax)
              .toStringAsFixed(0),
          p.settlementAmount.toStringAsFixed(0),
          p.settlementDate ?? '',
          p.settlementReference,
          p.productName,
          '${p.productQuantity}',
          p.productCost.toStringAsFixed(0),
          p.packingCost.toStringAsFixed(0),
        ],
      ),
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
