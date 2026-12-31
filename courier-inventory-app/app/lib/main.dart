import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tracking.dart';

void main() => runApp(const CourierInventoryApp());

const couriers = ['TCS', 'Leopards', 'PostEx', 'Other'];
const statuses = ['Pending', 'Delivered', 'Returned'];

// Own branding: Courier Inventory. Dark navy + orange, style inspired by
// Ali's reference mockup only — no third-party name/logo anywhere.
const navy = Color(0xFF0A1628);
const navyCard = Color(0xFF12233D);
const orange = Color(0xFFFF6A00);
const pageBg = Color(0xFFF4F6FA);

/// Best-guess courier from a scanned consignment/barcode value.
/// Heuristic only; the user always confirms before saving.
String detectCourier(String raw) {
  final v = raw.trim().toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
  if (v.contains('TCS')) return 'TCS';
  if (v.contains('POSTEX') || v.startsWith('PX')) return 'PostEx';
  if (v.contains('LEOPARD') || v.startsWith('LCS') || v.startsWith('LEO')) {
    return 'Leopards';
  }
  if (RegExp(r'^\d{10,14}$').hasMatch(v)) return 'TCS';
  if (RegExp(r'^[A-Z]{2,4}\d{6,}$').hasMatch(v)) return 'Leopards';
  return 'Other';
}

class Parcel {
  Parcel({
    required this.id,
    required this.courier,
    required this.status,
    required this.givenAt,
    required this.statusAt,
    this.customerName = '',
    this.phone = '',
    this.city = '',
    this.address = '',
    this.rawStatus = '',
    this.history = const [],
  });
  final String id;
  String courier;
  String status;
  final DateTime givenAt;
  DateTime statusAt;
  String customerName;
  String phone;
  String city;
  String address;
  String rawStatus;
  List<String> history;

  Map<String, dynamic> toJson() => {
        'id': id,
        'courier': courier,
        'status': status,
        'givenAt': givenAt.toIso8601String(),
        'statusAt': statusAt.toIso8601String(),
        'customerName': customerName,
        'phone': phone,
        'city': city,
        'address': address,
        'rawStatus': rawStatus,
        'history': history,
      };

  factory Parcel.fromJson(Map<String, dynamic> j) => Parcel(
        id: j['id'] as String,
        courier: j['courier'] as String,
        status: j['status'] as String,
        givenAt: DateTime.parse(j['givenAt'] as String),
        statusAt: DateTime.parse(j['statusAt'] as String),
        customerName: (j['customerName'] ?? '') as String,
        phone: (j['phone'] ?? '') as String,
        city: (j['city'] ?? '') as String,
        address: (j['address'] ?? '') as String,
        rawStatus: (j['rawStatus'] ?? '') as String,
        history: ((j['history'] ?? []) as List).map((e) => '$e').toList(),
      );
}

class ParcelStore extends ChangeNotifier {
  final List<Parcel> parcels = [];

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('parcels');
    if (raw != null) {
      parcels
        ..clear()
        ..addAll((jsonDecode(raw) as List)
            .map((e) => Parcel.fromJson(e as Map<String, dynamic>)));
    }
    notifyListeners();
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        'parcels', jsonEncode(parcels.map((p) => p.toJson()).toList()));
    notifyListeners();
  }

  Parcel? byId(String id) {
    for (final p in parcels) {
      if (p.id.toUpperCase() == id.trim().toUpperCase()) return p;
    }
    return null;
  }

  Future<Parcel> add(String id, String courier) async {
    final now = DateTime.now();
    final p = Parcel(
        id: id.trim(),
        courier: courier,
        status: 'Pending',
        givenAt: now,
        statusAt: now);
    parcels.add(p);
    await save();
    return p;
  }

  Future<void> setStatus(Parcel p, String status, {String? courier}) async {
    p.status = status;
    if (courier != null) p.courier = courier;
    p.statusAt = DateTime.now();
    await save();
  }

  Future<void> applyDetails(Parcel p, ParcelDetails d) async {
    if (d.customerName.isNotEmpty) p.customerName = d.customerName;
    if (d.phone.isNotEmpty) p.phone = d.phone;
    if (d.city.isNotEmpty) p.city = d.city;
    if (d.address.isNotEmpty) p.address = d.address;
    if (d.rawStatus.isNotEmpty) p.rawStatus = d.rawStatus;
    if (d.history.isNotEmpty) p.history = d.history;
    await save();
  }

  Future<void> remove(Parcel p) async {
    parcels.remove(p);
    await save();
  }
}

bool _isToday(DateTime d) {
  final n = DateTime.now();
  return d.year == n.year && d.month == n.month && d.day == n.day;
}

enum DateRange { today, week, month, all }

extension DateRangeLabel on DateRange {
  String get label => switch (this) {
        DateRange.today => 'Aaj',
        DateRange.week => 'Is Hafta',
        DateRange.month => 'Is Mahina',
        DateRange.all => 'Sab Time',
      };
  bool contains(DateTime d) {
    final n = DateTime.now();
    final start = DateTime(n.year, n.month, n.day);
    return switch (this) {
      DateRange.today => _isToday(d),
      DateRange.week =>
        !d.isBefore(start.subtract(Duration(days: n.weekday - 1))),
      DateRange.month => d.year == n.year && d.month == n.month,
      DateRange.all => true,
    };
  }
}

class Counts {
  Counts(this.given, this.returns, this.pending, this.delivered);
  final int given, returns, pending, delivered;
}

/// Given/returns/delivered counted inside [range]; pending is always current total.
Counts countsFor(List<Parcel> all, String? courier,
    [DateRange range = DateRange.today]) {
  final list =
      courier == null ? all : all.where((p) => p.courier == courier).toList();
  return Counts(
    list.where((p) => range.contains(p.givenAt)).length,
    list
        .where((p) => p.status == 'Returned' && range.contains(p.statusAt))
        .length,
    list.where((p) => p.status == 'Pending').length,
    list
        .where((p) => p.status == 'Delivered' && range.contains(p.statusAt))
        .length,
  );
}

/// Parcels given on each of the last 7 days (oldest first), for trend chart.
List<int> last7DaysGiven(List<Parcel> all) {
  final n = DateTime.now();
  return List.generate(7, (i) {
    final day = DateTime(n.year, n.month, n.day).subtract(Duration(days: 6 - i));
    return all
        .where((p) =>
            p.givenAt.year == day.year &&
            p.givenAt.month == day.month &&
            p.givenAt.day == day.day)
        .length;
  });
}

String fmtDate(DateTime d) =>
    '${d.day}/${d.month}/${d.year} ${d.hour}:${d.minute.toString().padLeft(2, '0')}';

class CourierInventoryApp extends StatelessWidget {
  const CourierInventoryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Courier Inventory',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: const ColorScheme.light(
          primary: orange,
          onPrimary: Colors.white,
          surface: Colors.white,
          onSurface: navy,
        ),
        scaffoldBackgroundColor: pageBg,
        appBarTheme: const AppBarTheme(
          backgroundColor: navy,
          foregroundColor: Colors.white,
        ),
      ),
      home: const HomeScreen(),
    );
  }
}

enum ScanMode { given, returned, delivered }

extension ScanModeLabel on ScanMode {
  String get label => switch (this) {
        ScanMode.given => 'Parcel Diya (Scan Out)',
        ScanMode.returned => 'Return Aya (Scan In)',
        ScanMode.delivered => 'Delivered Mark Karo',
      };
  String get status => switch (this) {
        ScanMode.given => 'Pending',
        ScanMode.returned => 'Returned',
        ScanMode.delivered => 'Delivered',
      };
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final store = ParcelStore();
  final settings = TrackingSettings();
  DateRange range = DateRange.today;
  int tab = 0;

  @override
  void initState() {
    super.initState();
    store.load();
    settings.load();
  }

  /// Scan/manual flow: guess courier, try API fetch for customer detail,
  /// then confirm dialog (courier + name/phone/city, manual fallback).
  Future<void> _handleCode(String code, ScanMode mode) async {
    final existing = store.byId(code);
    final guessed = existing?.courier ?? detectCourier(code);
    ParcelDetails? fetched;
    String? fetchNote;
    if (settings.hasFor(guessed)) {
      try {
        fetched = await fetchParcelDetails(guessed, code, settings);
        fetchNote = fetched != null && fetched.hasCustomer
            ? '$guessed se customer detail aa gayi'
            : '$guessed se detail nahi mili, khud likh do';
      } catch (e) {
        fetchNote = 'Detail fetch nahi hui, khud likh do';
      }
    }
    if (!mounted) return;
    final result = await showDialog<_ConfirmResult>(
      context: context,
      builder: (_) => _ConfirmDialog(
        code: code,
        mode: mode,
        initialCourier: guessed,
        existing: existing,
        fetched: fetched,
        fetchNote: fetchNote,
      ),
    );
    if (result == null || !mounted) return;
    Parcel parcel;
    if (existing == null) {
      parcel = await store.add(code, result.courier);
    } else {
      parcel = existing;
      parcel.courier = result.courier;
    }
    parcel
      ..customerName = result.name
      ..phone = result.phone
      ..city = result.city;
    if (fetched != null) await store.applyDetails(parcel, fetched);
    // Manual fields win over fetched values if Ali edited them.
    parcel
      ..customerName = result.name
      ..phone = result.phone
      ..city = result.city;
    await store.setStatus(parcel, mode.status, courier: result.courier);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('$code ${result.courier} mein ${mode.status} hai')));
    }
  }

  Future<void> _scan(ScanMode mode) async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => ScannerScreen(title: mode.label)),
    );
    if (code != null && code.trim().isNotEmpty) {
      await _handleCode(code.trim(), mode);
    }
  }

  Future<void> _manual(ScanMode mode) async {
    final controller = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(mode.label),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
              labelText: 'Tracking / consignment number likho',
              hintText: 'Barcode wala number'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text),
              child: const Text('OK')),
        ],
      ),
    );
    if (code != null && code.trim().isNotEmpty) {
      await _handleCode(code.trim(), mode);
    }
  }

  void _loadsheet() {
    final today = store.parcels.where((p) => _isToday(p.givenAt)).toList();
    final buf = StringBuffer('Aaj ki Loadsheet\n');
    for (final c in couriers) {
      final list = today.where((p) => p.courier == c).toList();
      if (list.isEmpty) continue;
      buf.writeln('\n$c: ${list.length} parcels');
      for (final p in list) {
        final extra = [
          if (p.customerName.isNotEmpty) p.customerName,
          if (p.city.isNotEmpty) p.city,
          if (p.phone.isNotEmpty) p.phone,
        ].join(' • ');
        buf.writeln('- ${p.id}${extra.isEmpty ? '' : ' — $extra'}');
      }
    }
    if (today.isEmpty) buf.writeln('\nAaj koi parcel nahi diya.');
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Aaj ki Loadsheet'),
        content: SingleChildScrollView(child: SelectableText(buf.toString())),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Band Karo')),
          FilledButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: buf.toString()));
              if (ctx.mounted) Navigator.pop(ctx);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Loadsheet copy ho gayi')));
              }
            },
            child: const Text('Copy Karo'),
          ),
        ],
      ),
    );
  }

  Future<void> _syncTracking() async {
    if (!settings.hasAny) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Pehle Settings mein courier API key dalo. Manual mark hamesha chalega.')));
      return;
    }
    final pending =
        store.parcels.where((p) => p.status == 'Pending').toList();
    var updated = 0;
    var errors = 0;
    for (final p in pending) {
      try {
        final d = await fetchParcelDetails(p.courier, p.id, settings);
        if (d != null) {
          await store.applyDetails(p, d);
          if (d.status != null) {
            await store.setStatus(p, d.status!);
            updated++;
          }
        }
      } catch (_) {
        errors++;
      }
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              'Sync ho gaya: $updated parcels update hue, $errors error. Baqi pending hain.')));
    }
  }

  void _openDetail(Parcel p) => Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) =>
                ParcelDetailScreen(store: store, settings: settings, parcel: p)),
      );

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final pages = [
          _dashboardTab(),
          _inventoryTab(),
          ParcelListBody(store: store, onTap: _openDetail),
          _moreTab(),
        ];
        return Scaffold(
          body: pages[tab],
          bottomNavigationBar: NavigationBar(
            selectedIndex: tab,
            onDestinationSelected: (i) => setState(() => tab = i),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.home), label: 'Home'),
              NavigationDestination(
                  icon: Icon(Icons.inventory_2), label: 'Inventory'),
              NavigationDestination(
                  icon: Icon(Icons.local_shipping), label: 'Shipments'),
              NavigationDestination(icon: Icon(Icons.menu), label: 'More'),
            ],
          ),
        );
      },
    );
  }

  Widget _brandHeader() => Container(
        color: navy,
        padding: const EdgeInsets.fromLTRB(16, 48, 16, 16),
        child: Row(children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
                color: orange, borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.inventory_2, color: Colors.white),
          ),
          const SizedBox(width: 12),
          const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Courier Inventory',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold)),
            Text('Parcel hisab, asaan tareeqa',
                style: TextStyle(color: Colors.white70, fontSize: 12)),
          ]),
          const Spacer(),
          IconButton(
            icon: const Icon(Icons.sync, color: Colors.white),
            tooltip: 'Tracking Sync',
            onPressed: _syncTracking,
          ),
        ]),
      );

  Widget _dashboardTab() {
    final total = countsFor(store.parcels, null, range);
    final recent = [...store.parcels]
      ..sort((a, b) => b.givenAt.compareTo(a.givenAt));
    return ListView(padding: EdgeInsets.zero, children: [
      _brandHeader(),
      Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, children: [
            for (final r in DateRange.values)
              ChoiceChip(
                label: Text(r.label),
                selected: range == r,
                onSelected: (_) => setState(() => range = r),
              ),
          ]),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                  colors: [Color(0xFF8A3B00), orange]),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(children: [
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Total Parcels',
                    style: TextStyle(color: Colors.white70)),
                Text('${store.parcels.length}',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 40,
                        fontWeight: FontWeight.bold)),
                Text('${range.label} diye: ${total.given}',
                    style: const TextStyle(color: Colors.white)),
              ]),
              const Spacer(),
              const Icon(Icons.inventory_2,
                  color: Colors.white54, size: 72),
            ]),
          ),
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.7,
            children: [
              _StatCard('Delivered', total.delivered, Icons.check_circle,
                  Colors.green),
              _StatCard('Returns', total.returns, Icons.assignment_return,
                  Colors.red),
              _StatCard('In Transit', total.pending, Icons.local_shipping,
                  Colors.blue),
              _StatCard('Pending', total.pending, Icons.schedule, orange),
            ],
          ),
          const SizedBox(height: 14),
          Card(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Shipment Trend — Last 7 Days',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    SizedBox(
                        height: 120,
                        width: double.infinity,
                        child: CustomPaint(
                            painter:
                                _TrendPainter(last7DaysGiven(store.parcels)))),
                  ]),
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: () => _scan(ScanMode.given),
            icon: const Icon(Icons.qr_code_scanner),
            label: const Text('Scan Karo — Parcel Courier Ko Diya'),
            style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(54)),
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _scan(ScanMode.returned),
                icon: const Icon(Icons.assignment_return),
                label: const Text('Return Scan'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _scan(ScanMode.delivered),
                icon: const Icon(Icons.check_circle_outline),
                label: const Text('Delivered Scan'),
              ),
            ),
          ]),
          const SizedBox(height: 18),
          const Text('Recent Shipments',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (recent.isEmpty)
            const Text('Abhi koi parcel nahi hai. Pehla parcel scan karo.'),
          for (final p in recent.take(8)) _ParcelTile(p, () => _openDetail(p)),
        ]),
      ),
    ]);
  }

  Widget _inventoryTab() {
    return ListView(padding: EdgeInsets.zero, children: [
      _brandHeader(),
      Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Inventory — Courier Hisab',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, children: [
            for (final r in DateRange.values)
              ChoiceChip(
                label: Text(r.label),
                selected: range == r,
                onSelected: (_) => setState(() => range = r),
              ),
          ]),
          const SizedBox(height: 14),
          _CountsCard(
              title: 'TOTAL (Sab Couriers)',
              counts: countsFor(store.parcels, null, range),
              dark: true),
          const SizedBox(height: 12),
          for (final c in couriers) ...[
            _CountsCard(
              title: c,
              counts: countsFor(store.parcels, c, range),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => Scaffold(
                          appBar: AppBar(title: Text('$c Parcels')),
                          body: ParcelListBody(
                              store: store, courier: c, onTap: _openDetail),
                        )),
              ),
            ),
            const SizedBox(height: 12),
          ],
          OutlinedButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => HistoryScreen(store: store)),
            ),
            icon: const Icon(Icons.calendar_month),
            label: const Text('Roz Ka Hisab'),
          ),
        ]),
      ),
    ]);
  }

  Widget _moreTab() {
    return ListView(padding: EdgeInsets.zero, children: [
      _brandHeader(),
      ListTile(
        leading: const Icon(Icons.list_alt, color: orange),
        title: const Text('Aaj ki Loadsheet'),
        onTap: _loadsheet,
      ),
      ListTile(
        leading: const Icon(Icons.keyboard, color: orange),
        title: const Text('Number Khud Likho'),
        onTap: () => _manual(ScanMode.given),
      ),
      ListTile(
        leading: const Icon(Icons.sync, color: orange),
        title: const Text('Tracking Sync'),
        subtitle: const Text('API se status + customer detail update karo'),
        onTap: _syncTracking,
      ),
      ListTile(
        leading: const Icon(Icons.settings, color: orange),
        title: const Text('Tracking API Settings'),
        subtitle: const Text('TCS / Leopards / PostEx keys yahan dalo'),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => SettingsScreen(settings: settings)),
        ),
      ),
      ListTile(
        leading: const Icon(Icons.calendar_month, color: orange),
        title: const Text('Roz Ka Hisab'),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => HistoryScreen(store: store)),
        ),
      ),
      const Padding(
        padding: EdgeInsets.all(16),
        child: Text('Courier Inventory v2.0 — sirf counts, amount kahin nahi.',
            style: TextStyle(color: Colors.black54)),
      ),
    ]);
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard(this.label, this.value, this.icon, this.color);
  final String label;
  final int value;
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => Card(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: color),
            const Spacer(),
            Text('$value',
                style:
                    const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
            Text(label, style: const TextStyle(color: Colors.black54)),
          ]),
        ),
      );
}

class _TrendPainter extends CustomPainter {
  _TrendPainter(this.values);
  final List<int> values;
  @override
  void paint(Canvas canvas, Size size) {
    final maxV = values.fold<int>(1, (a, b) => b > a ? b : a);
    final stepX = size.width / (values.length - 1);
    final points = [
      for (var i = 0; i < values.length; i++)
        Offset(i * stepX,
            size.height - 18 - (values[i] / maxV) * (size.height - 36)),
    ];
    final fill = Path()..moveTo(points.first.dx, size.height - 14);
    for (final p in points) {
      fill.lineTo(p.dx, p.dy);
    }
    fill
      ..lineTo(points.last.dx, size.height - 14)
      ..close();
    canvas.drawPath(
        fill, Paint()..color = orange.withValues(alpha: 0.15));
    final line = Path()..moveTo(points.first.dx, points.first.dy);
    for (final p in points.skip(1)) {
      line.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
        line,
        Paint()
          ..color = orange
          ..strokeWidth = 3
          ..style = PaintingStyle.stroke);
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final now = DateTime.now();
    for (var i = 0; i < points.length; i++) {
      canvas.drawCircle(points[i], 4, Paint()..color = orange);
      final day = now.subtract(Duration(days: 6 - i));
      final tp = TextPainter(
        text: TextSpan(
            text: days[day.weekday - 1],
            style: const TextStyle(fontSize: 10, color: Colors.black54)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(points[i].dx - tp.width / 2, size.height - 13));
      final vp = TextPainter(
        text: TextSpan(
            text: '${values[i]}',
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
        textDirection: TextDirection.ltr,
      )..layout();
      vp.paint(canvas, Offset(points[i].dx - vp.width / 2, points[i].dy - 16));
    }
  }

  @override
  bool shouldRepaint(_TrendPainter old) => old.values != values;
}

class _ParcelTile extends StatelessWidget {
  const _ParcelTile(this.p, this.onTap);
  final Parcel p;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final color = switch (p.status) {
      'Delivered' => Colors.green,
      'Returned' => Colors.red,
      _ => orange,
    };
    final sub = [
      p.courier,
      if (p.customerName.isNotEmpty) p.customerName,
      if (p.city.isNotEmpty) p.city,
      fmtDate(p.givenAt),
    ].join(' • ');
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.15),
          child: Icon(
              p.status == 'Delivered'
                  ? Icons.check_circle
                  : p.status == 'Returned'
                      ? Icons.assignment_return
                      : Icons.local_shipping,
              color: color),
        ),
        title: Text(p.id, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(sub),
        trailing: Chip(
          label: Text(p.status, style: TextStyle(color: color, fontSize: 11)),
          backgroundColor: color.withValues(alpha: 0.12),
          side: BorderSide.none,
        ),
        onTap: onTap,
      ),
    );
  }
}

class _CountsCard extends StatelessWidget {
  const _CountsCard({
    required this.title,
    required this.counts,
    this.dark = false,
    this.onTap,
  });
  final String title;
  final Counts counts;
  final bool dark;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fg = dark ? Colors.white : navy;
    Widget cell(String label, int value) => Expanded(
          child: Column(children: [
            Text('$value',
                style: TextStyle(
                    fontSize: 24, fontWeight: FontWeight.bold, color: fg)),
            Text(label,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, color: fg)),
          ]),
        );
    return Card(
      color: dark ? navy : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: dark ? orange : navy)),
              const SizedBox(height: 12),
              Row(children: [
                cell('Diye Gaye', counts.given),
                cell('Returns', counts.returns),
                cell('Pending', counts.pending),
                cell('Delivered', counts.delivered),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConfirmResult {
  _ConfirmResult(this.courier, this.name, this.phone, this.city);
  final String courier, name, phone, city;
}

class _ConfirmDialog extends StatefulWidget {
  const _ConfirmDialog({
    required this.code,
    required this.mode,
    required this.initialCourier,
    required this.existing,
    this.fetched,
    this.fetchNote,
  });
  final String code;
  final ScanMode mode;
  final String initialCourier;
  final Parcel? existing;
  final ParcelDetails? fetched;
  final String? fetchNote;

  @override
  State<_ConfirmDialog> createState() => _ConfirmDialogState();
}

class _ConfirmDialogState extends State<_ConfirmDialog> {
  late String courier = widget.initialCourier;
  late final name = TextEditingController(
      text: widget.fetched?.customerName.isNotEmpty == true
          ? widget.fetched!.customerName
          : widget.existing?.customerName ?? '');
  late final phone = TextEditingController(
      text: widget.fetched?.phone.isNotEmpty == true
          ? widget.fetched!.phone
          : widget.existing?.phone ?? '');
  late final city = TextEditingController(
      text: widget.fetched?.city.isNotEmpty == true
          ? widget.fetched!.city
          : widget.existing?.city ?? '');

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    city.dispose();
    super.dispose();
  }

  Widget _field(String label, TextEditingController c, IconData icon) =>
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: TextField(
          controller: c,
          decoration: InputDecoration(
              labelText: label,
              prefixIcon: Icon(icon),
              border: const OutlineInputBorder()),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.mode.label),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText(widget.code,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text(widget.existing == null
                ? 'Naya parcel. Courier confirm karo:'
                : 'Parcel pehle se hai (${widget.existing!.status}). Courier confirm karo:'),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                for (final c in couriers)
                  ChoiceChip(
                    label: Text(c),
                    selected: courier == c,
                    onSelected: (_) => setState(() => courier = c),
                  ),
              ],
            ),
            if (widget.fetchNote != null) ...[
              const SizedBox(height: 10),
              Text(widget.fetchNote!,
                  style: const TextStyle(color: Colors.black54, fontSize: 12)),
            ],
            _field('Customer naam', name, Icons.person),
            _field('Customer phone', phone, Icons.phone),
            _field('City', city, Icons.location_city),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
            onPressed: () => Navigator.pop(
                context,
                _ConfirmResult(courier, name.text.trim(), phone.text.trim(),
                    city.text.trim())),
            child: const Text('Save Karo')),
      ],
    );
  }
}

class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key, required this.title});
  final String title;
  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  final controller = MobileScannerController();
  bool done = false;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            icon: const Icon(Icons.flashlight_on),
            onPressed: () => controller.toggleTorch(),
          ),
        ],
      ),
      body: Stack(children: [
        MobileScanner(
          controller: controller,
          onDetect: (capture) {
            if (done) return;
            for (final b in capture.barcodes) {
              final v = b.rawValue;
              if (v != null && v.trim().isNotEmpty) {
                done = true;
                Navigator.pop(context, v);
                return;
              }
            }
          },
        ),
        const Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('Parcel ke tracking barcode par camera rakho',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    shadows: [Shadow(blurRadius: 8)])),
          ),
        ),
      ]),
    );
  }
}

class ParcelListBody extends StatefulWidget {
  const ParcelListBody(
      {super.key, required this.store, this.courier, required this.onTap});
  final ParcelStore store;
  final String? courier;
  final void Function(Parcel) onTap;
  @override
  State<ParcelListBody> createState() => _ParcelListBodyState();
}

class _ParcelListBodyState extends State<ParcelListBody> {
  String? statusFilter;
  String query = '';

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final q = query.toLowerCase();
        var list = widget.store.parcels
            .where((p) =>
                (widget.courier == null || p.courier == widget.courier) &&
                (statusFilter == null || p.status == statusFilter) &&
                (q.isEmpty ||
                    p.id.toLowerCase().contains(q) ||
                    p.customerName.toLowerCase().contains(q) ||
                    p.phone.contains(q) ||
                    p.city.toLowerCase().contains(q)))
            .toList()
          ..sort((a, b) => b.givenAt.compareTo(a.givenAt));
        return Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              onChanged: (v) => setState(() => query = v),
              decoration: const InputDecoration(
                hintText: 'Tracking ID, customer ya city search karo...',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
                filled: true,
                fillColor: Colors.white,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(spacing: 8, children: [
              ChoiceChip(
                label: const Text('Sab'),
                selected: statusFilter == null,
                onSelected: (_) => setState(() => statusFilter = null),
              ),
              for (final s in statuses)
                ChoiceChip(
                  label: Text(s),
                  selected: statusFilter == s,
                  onSelected: (_) => setState(() => statusFilter = s),
                ),
            ]),
          ),
          Expanded(
            child: list.isEmpty
                ? const Center(child: Text('Koi parcel nahi hai'))
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: list.length,
                    itemBuilder: (context, i) =>
                        _ParcelTile(list[i], () => widget.onTap(list[i])),
                  ),
          ),
        ]);
      },
    );
  }
}

class ParcelDetailScreen extends StatefulWidget {
  const ParcelDetailScreen(
      {super.key,
      required this.store,
      required this.settings,
      required this.parcel});
  final ParcelStore store;
  final TrackingSettings settings;
  final Parcel parcel;
  @override
  State<ParcelDetailScreen> createState() => _ParcelDetailScreenState();
}

class _ParcelDetailScreenState extends State<ParcelDetailScreen> {
  late final name = TextEditingController(text: widget.parcel.customerName);
  late final phone = TextEditingController(text: widget.parcel.phone);
  late final city = TextEditingController(text: widget.parcel.city);
  bool fetching = false;

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    city.dispose();
    super.dispose();
  }

  Future<void> _fetch() async {
    final p = widget.parcel;
    if (!widget.settings.hasFor(p.courier)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              '${p.courier} API key Settings mein nahi hai. Detail khud likh do.')));
      return;
    }
    setState(() => fetching = true);
    try {
      final d = await fetchParcelDetails(p.courier, p.id, widget.settings);
      if (d != null) {
        await widget.store.applyDetails(p, d);
        if (d.status != null) await widget.store.setStatus(p, d.status!);
        name.text = p.customerName;
        phone.text = p.phone;
        city.text = p.city;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(d != null && d.hasCustomer
                ? 'Customer detail aa gayi'
                : 'Detail nahi mili, khud likh do')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Fetch nahi hua, khud likh do')));
      }
    } finally {
      if (mounted) setState(() => fetching = false);
    }
  }

  Widget _timelineRow(String title, String sub, bool done, bool last) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(children: [
            Icon(done ? Icons.check_circle : Icons.radio_button_unchecked,
                color: done ? Colors.green : Colors.black26),
            if (!last)
              Container(width: 2, height: 34, color: Colors.black12),
          ]),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 14),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: done ? navy : Colors.black38)),
                    if (sub.isNotEmpty)
                      Text(sub,
                          style: const TextStyle(
                              color: Colors.black54, fontSize: 12)),
                  ]),
            ),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final p = widget.parcel;
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final delivered = p.status == 'Delivered';
        final returned = p.status == 'Returned';
        return Scaffold(
          appBar: AppBar(title: const Text('Parcel Details')),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: (delivered
                        ? Colors.green
                        : returned
                            ? Colors.red
                            : orange)
                    .withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(children: [
                Icon(
                    delivered
                        ? Icons.check_circle
                        : returned
                            ? Icons.assignment_return
                            : Icons.local_shipping,
                    color: delivered
                        ? Colors.green
                        : returned
                            ? Colors.red
                            : orange,
                    size: 34),
                const SizedBox(width: 12),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.status,
                      style: const TextStyle(
                          fontSize: 20, fontWeight: FontWeight.bold)),
                  Text(fmtDate(p.statusAt),
                      style: const TextStyle(color: Colors.black54)),
                ]),
              ]),
            ),
            const SizedBox(height: 16),
            Card(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Tracking ID',
                          style: TextStyle(color: Colors.black54, fontSize: 12)),
                      SelectableText(p.id,
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 6),
                      Text('Courier: ${p.courier}'),
                      if (p.rawStatus.isNotEmpty)
                        Text('Courier status: ${p.rawStatus}'),
                      if (p.address.isNotEmpty) Text('Address: ${p.address}'),
                    ]),
              ),
            ),
            const SizedBox(height: 14),
            const Text('Customer Detail',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            TextField(
              controller: name,
              decoration: const InputDecoration(
                  labelText: 'Customer naam',
                  prefixIcon: Icon(Icons.person),
                  border: OutlineInputBorder(),
                  filled: true,
                  fillColor: Colors.white),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                  labelText: 'Customer phone',
                  prefixIcon: Icon(Icons.phone),
                  border: OutlineInputBorder(),
                  filled: true,
                  fillColor: Colors.white),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: city,
              decoration: const InputDecoration(
                  labelText: 'City',
                  prefixIcon: Icon(Icons.location_city),
                  border: OutlineInputBorder(),
                  filled: true,
                  fillColor: Colors.white),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: FilledButton(
                  onPressed: () async {
                    p
                      ..customerName = name.text.trim()
                      ..phone = phone.text.trim()
                      ..city = city.text.trim();
                    await widget.store.save();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Detail save ho gayi')));
                    }
                  },
                  child: const Text('Save Karo'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: fetching ? null : _fetch,
                  icon: const Icon(Icons.cloud_download),
                  label: Text(fetching ? 'Fetch ho raha...' : 'API Se Fetch'),
                ),
              ),
            ]),
            const SizedBox(height: 18),
            const Text('Status Timeline',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            _timelineRow('Parcel Diya (Scan Out)', fmtDate(p.givenAt), true,
                false),
            _timelineRow('In Transit / Pending',
                p.rawStatus.isEmpty ? p.courier : p.rawStatus, true, false),
            _timelineRow(
                delivered
                    ? 'Delivered'
                    : returned
                        ? 'Returned'
                        : 'Delivered / Returned',
                delivered || returned ? fmtDate(p.statusAt) : 'Abhi pending hai',
                delivered || returned,
                p.history.isEmpty),
            for (var i = 0; i < p.history.length; i++)
              _timelineRow(p.history[i], p.courier, true,
                  i == p.history.length - 1),
            const SizedBox(height: 10),
            Wrap(spacing: 8, children: [
              for (final s in statuses)
                ChoiceChip(
                  label: Text(s),
                  selected: p.status == s,
                  onSelected: (_) => widget.store.setStatus(p, s),
                ),
            ]),
            const SizedBox(height: 16),
            TextButton.icon(
              onPressed: () async {
                await widget.store.remove(p);
                if (context.mounted) Navigator.pop(context);
              },
              icon: const Icon(Icons.delete_outline, color: Colors.red),
              label: const Text('Delete Karo',
                  style: TextStyle(color: Colors.red)),
            ),
          ]),
        );
      },
    );
  }
}

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key, required this.store});
  final ParcelStore store;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final days = <DateTime>{};
        for (final p in store.parcels) {
          days.add(DateTime(p.givenAt.year, p.givenAt.month, p.givenAt.day));
          days.add(DateTime(p.statusAt.year, p.statusAt.month, p.statusAt.day));
        }
        final sorted = days.toList()..sort((a, b) => b.compareTo(a));
        return Scaffold(
          appBar: AppBar(title: const Text('Roz Ka Hisab')),
          body: sorted.isEmpty
              ? const Center(child: Text('Abhi koi parcel nahi hai'))
              : ListView.builder(
                  itemCount: sorted.length,
                  itemBuilder: (context, i) {
                    final day = sorted[i];
                    bool sameDay(DateTime d) =>
                        d.year == day.year &&
                        d.month == day.month &&
                        d.day == day.day;
                    final rows = <String>[];
                    for (final c in couriers) {
                      final given = store.parcels
                          .where((p) => p.courier == c && sameDay(p.givenAt))
                          .length;
                      final returned = store.parcels
                          .where((p) =>
                              p.courier == c &&
                              p.status == 'Returned' &&
                              sameDay(p.statusAt))
                          .length;
                      final delivered = store.parcels
                          .where((p) =>
                              p.courier == c &&
                              p.status == 'Delivered' &&
                              sameDay(p.statusAt))
                          .length;
                      if (given + returned + delivered > 0) {
                        rows.add(
                            '$c: Diye $given, Returns $returned, Delivered $delivered');
                      }
                    }
                    return Card(
                      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: ListTile(
                        title: Text('${day.day}/${day.month}/${day.year}',
                            style:
                                const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(rows.join('\n')),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.settings});
  final TrackingSettings settings;
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final tcs = TextEditingController(text: widget.settings.tcsClientId);
  late final leoKey =
      TextEditingController(text: widget.settings.leopardsApiKey);
  late final leoPass =
      TextEditingController(text: widget.settings.leopardsApiPassword);
  late final postex = TextEditingController(text: widget.settings.postexToken);

  @override
  void dispose() {
    tcs.dispose();
    leoKey.dispose();
    leoPass.dispose();
    postex.dispose();
    super.dispose();
  }

  Widget field(String label, TextEditingController c, String hint) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: TextField(
          controller: c,
          obscureText: true,
          decoration: InputDecoration(
              labelText: label,
              hintText: hint,
              border: const OutlineInputBorder(),
              filled: true,
              fillColor: Colors.white),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tracking API Settings')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text(
            'API keys sirf is phone mein save hoti hain. Scan par customer naam/phone/city fetch karne ke liye key chahiye. Key na ho to detail khud likh sakte ho, manual mark hamesha chalega.'),
        const SizedBox(height: 20),
        field('TCS Client ID (X-IBM-Client-Id)', tcs, 'TCS developer portal se'),
        field('Leopards API Key', leoKey, 'Leopards merchant account se'),
        field('Leopards API Password', leoPass, ''),
        field('PostEx Token', postex, 'PostEx merchant account se'),
        FilledButton(
          onPressed: () async {
            widget.settings
              ..tcsClientId = tcs.text.trim()
              ..leopardsApiKey = leoKey.text.trim()
              ..leopardsApiPassword = leoPass.text.trim()
              ..postexToken = postex.text.trim();
            await widget.settings.save();
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Settings save ho gayi')));
              Navigator.pop(context);
            }
          },
          child: const Text('Save Karo'),
        ),
      ]),
    );
  }
}
