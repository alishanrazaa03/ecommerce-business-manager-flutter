import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tracking.dart';

void main() => runApp(const CourierInventoryApp());

const couriers = ['TCS', 'Leopards', 'PostEx', 'Other'];
const statuses = ['Pending', 'Delivered', 'Returned'];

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
  });
  final String id;
  String courier;
  String status;
  final DateTime givenAt;
  DateTime statusAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'courier': courier,
        'status': status,
        'givenAt': givenAt.toIso8601String(),
        'statusAt': statusAt.toIso8601String(),
      };

  factory Parcel.fromJson(Map<String, dynamic> j) => Parcel(
        id: j['id'] as String,
        courier: j['courier'] as String,
        status: j['status'] as String,
        givenAt: DateTime.parse(j['givenAt'] as String),
        statusAt: DateTime.parse(j['statusAt'] as String),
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

  Future<void> _save() async {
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

  Future<void> add(String id, String courier) async {
    final now = DateTime.now();
    parcels.add(Parcel(
        id: id.trim(),
        courier: courier,
        status: 'Pending',
        givenAt: now,
        statusAt: now));
    await _save();
  }

  Future<void> setStatus(Parcel p, String status, {String? courier}) async {
    p.status = status;
    if (courier != null) p.courier = courier;
    p.statusAt = DateTime.now();
    await _save();
  }

  Future<void> remove(Parcel p) async {
    parcels.remove(p);
    await _save();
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

class CourierInventoryApp extends StatelessWidget {
  const CourierInventoryApp({super.key});

  @override
  Widget build(BuildContext context) {
    const orange = Color(0xFFFF6A00);
    return MaterialApp(
      title: 'Courier Inventory',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: const ColorScheme.light(
          primary: orange,
          onPrimary: Colors.white,
          surface: Colors.white,
          onSurface: Colors.black,
        ),
        scaffoldBackgroundColor: Colors.white,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.black,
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

  @override
  void initState() {
    super.initState();
    store.load();
    settings.load();
  }

  Future<void> _handleCode(String code, ScanMode mode) async {
    final existing = store.byId(code);
    final guessed = existing?.courier ?? detectCourier(code);
    if (!mounted) return;
    final courier = await showDialog<String>(
      context: context,
      builder: (_) => _ConfirmDialog(
        code: code,
        mode: mode,
        initialCourier: guessed,
        existing: existing,
      ),
    );
    if (courier == null || !mounted) return;
    String msg;
    if (existing == null) {
      await store.add(code, courier);
      if (mode != ScanMode.given) {
        await store.setStatus(store.byId(code)!, mode.status);
      }
      msg = '$code $courier mein add ho gaya (${mode.status})';
    } else {
      await store.setStatus(existing, mode.status, courier: courier);
      msg = '$code ab ${mode.status} hai ($courier)';
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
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
              labelText: 'Consignment number likho',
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
        buf.writeln('- ${p.id}');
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
        final st = await fetchTrackingStatus(p.courier, p.id, settings);
        if (st != null) {
          await store.setStatus(p, st);
          updated++;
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

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final total = countsFor(store.parcels, null, range);
        return Scaffold(
          appBar: AppBar(title: const Text('Courier Inventory'), actions: [
            IconButton(
              icon: const Icon(Icons.sync),
              tooltip: 'Tracking Sync',
              onPressed: _syncTracking,
            ),
            IconButton(
              icon: const Icon(Icons.calendar_month),
              tooltip: 'Roz Ka Hisab',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => HistoryScreen(store: store)),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.settings),
              tooltip: 'Tracking API Settings',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => SettingsScreen(settings: settings)),
              ),
            ),
          ]),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Wrap(spacing: 8, children: [
                for (final r in DateRange.values)
                  ChoiceChip(
                    label: Text(r.label),
                    selected: range == r,
                    onSelected: (_) => setState(() => range = r),
                  ),
              ]),
              const SizedBox(height: 12),
              _CountsCard(title: 'TOTAL (Sab Couriers)', counts: total, dark: true),
              const SizedBox(height: 12),
              for (final c in couriers) ...[
                _CountsCard(
                  title: c,
                  counts: countsFor(store.parcels, c, range),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) =>
                            ParcelListScreen(store: store, courier: c)),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              const SizedBox(height: 4),
              FilledButton.icon(
                onPressed: () => _scan(ScanMode.given),
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text('Scan Karo — Parcel Courier Ko Diya'),
                style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16)),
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
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: TextButton.icon(
                    onPressed: () => _manual(ScanMode.given),
                    icon: const Icon(Icons.keyboard),
                    label: const Text('Number Khud Likho'),
                  ),
                ),
                Expanded(
                  child: TextButton.icon(
                    onPressed: _loadsheet,
                    icon: const Icon(Icons.list_alt),
                    label: const Text('Aaj ki Loadsheet'),
                  ),
                ),
              ]),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => ParcelListScreen(store: store)),
                ),
                icon: const Icon(Icons.inventory_2_outlined),
                label: const Text('Sab Parcels Dekho'),
              ),
            ],
          ),
        );
      },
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
    final fg = dark ? Colors.white : Colors.black;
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
      color: dark ? Colors.black : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: dark ? Colors.black : Colors.black12),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: dark ? const Color(0xFFFF6A00) : Colors.black)),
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

class _ConfirmDialog extends StatefulWidget {
  const _ConfirmDialog({
    required this.code,
    required this.mode,
    required this.initialCourier,
    required this.existing,
  });
  final String code;
  final ScanMode mode;
  final String initialCourier;
  final Parcel? existing;

  @override
  State<_ConfirmDialog> createState() => _ConfirmDialogState();
}

class _ConfirmDialogState extends State<_ConfirmDialog> {
  late String courier = widget.initialCourier;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.mode.label),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableText(widget.code,
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text(widget.existing == null
              ? 'Ye naya parcel hai. Courier confirm karo:'
              : 'Ye parcel pehle se hai (${widget.existing!.status}). Courier confirm karo:'),
          const SizedBox(height: 12),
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
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
            onPressed: () => Navigator.pop(context, courier),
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
            child: Text('Parcel ke barcode par camera rakho',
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

class ParcelListScreen extends StatefulWidget {
  const ParcelListScreen({super.key, required this.store, this.courier});
  final ParcelStore store;
  final String? courier;
  @override
  State<ParcelListScreen> createState() => _ParcelListScreenState();
}

class _ParcelListScreenState extends State<ParcelListScreen> {
  String? statusFilter;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        var list = widget.store.parcels
            .where((p) =>
                (widget.courier == null || p.courier == widget.courier) &&
                (statusFilter == null || p.status == statusFilter))
            .toList()
          ..sort((a, b) => b.givenAt.compareTo(a.givenAt));
        return Scaffold(
          appBar: AppBar(
              title: Text(widget.courier == null
                  ? 'Sab Parcels'
                  : '${widget.courier} Parcels')),
          body: Column(children: [
            Padding(
              padding: const EdgeInsets.all(12),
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
                      itemCount: list.length,
                      itemBuilder: (context, i) {
                        final p = list[i];
                        return ListTile(
                          leading: Icon(
                            p.status == 'Delivered'
                                ? Icons.check_circle
                                : p.status == 'Returned'
                                    ? Icons.assignment_return
                                    : Icons.schedule,
                            color: p.status == 'Pending'
                                ? const Color(0xFFFF6A00)
                                : Colors.black,
                          ),
                          title: Text(p.id),
                          subtitle: Text(
                              '${p.courier} • ${p.status} • Diya: ${_fmt(p.givenAt)}'),
                          onTap: () => _changeStatus(p),
                        );
                      },
                    ),
            ),
          ]),
        );
      },
    );
  }

  String _fmt(DateTime d) =>
      '${d.day}/${d.month}/${d.year} ${d.hour}:${d.minute.toString().padLeft(2, '0')}';

  Future<void> _changeStatus(Parcel p) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
              title: Text(p.id,
                  style: const TextStyle(fontWeight: FontWeight.bold))),
          for (final s in statuses)
            ListTile(
              leading: const Icon(Icons.label_outline),
              title: Text(s),
              trailing: p.status == s ? const Icon(Icons.check) : null,
              onTap: () => Navigator.pop(ctx, s),
            ),
          ListTile(
            leading: const Icon(Icons.delete_outline, color: Colors.red),
            title:
                const Text('Delete Karo', style: TextStyle(color: Colors.red)),
            onTap: () => Navigator.pop(ctx, 'DELETE'),
          ),
        ]),
      ),
    );
    if (choice == null) return;
    if (choice == 'DELETE') {
      await widget.store.remove(p);
    } else {
      await widget.store.setStatus(p, choice);
    }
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
              labelText: label, hintText: hint, border: const OutlineInputBorder()),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tracking API Settings')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text(
            'API keys sirf is phone mein save hoti hain. Key na ho to bhi manual Delivered/Return mark hamesha chalega.'),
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
