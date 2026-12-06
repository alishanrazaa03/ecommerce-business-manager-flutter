// Couriers: per-courier cards with credentials (stored locally only),
// Connected status, local Test Connection, and per-courier parcel overview.
import 'package:material_ui/material_ui.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

class CouriersScreen extends StatefulWidget {
  final AppStore store;
  const CouriersScreen({super.key, required this.store});

  @override
  State<CouriersScreen> createState() => _CouriersScreenState();
}

class _CouriersScreenState extends State<CouriersScreen> {
  String _filter = 'All';

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final cards = couriers
            .where((c) => _filter == 'All' || c == _filter)
            .toList();
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: ['All', ...couriers]
                    .map((c) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(c),
                            selected: _filter == c,
                            onSelected: (_) => setState(() => _filter = c),
                          ),
                        ))
                    .toList(),
              ),
            ),
            const SizedBox(height: 12),
            for (final name in cards) _CourierCard(store: store, name: name),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.info, color: AppColors.primary),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text('About courier connections',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.cardText)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text(
                        'Credentials are stored only on this device — they are never sent to any server. TCS uses a Client ID (X-IBM-Client-Id) from the TCS Developer Portal, not a bearer token. Live tracking sync arrives in Phase 2; until then parcels are entered manually or by CSV import.',
                        style: TextStyle(color: AppColors.cardMuted)),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () {
                        showDialog(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('How to get a TCS Client ID'),
                            content: const Text(
                                '1. Open the TCS Developer Portal and sign in.\n'
                                '2. Go to the API Keys page.\n'
                                '3. Find your registered "Tracking App" and copy its Client ID.\n'
                                '4. Paste it in the TCS card above and press Save.\n'
                                'Approval of the Tracking API subscription can take up to 3 business days.'),
                            actions: [
                              TextButton(
                                  onPressed: () => Navigator.pop(ctx),
                                  child: const Text('Got it')),
                            ],
                          ),
                        );
                      },
                      child: const Text('How to get a TCS Client ID'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _CourierCard extends StatefulWidget {
  final AppStore store;
  final String name;
  const _CourierCard({required this.store, required this.name});

  @override
  State<_CourierCard> createState() => _CourierCardState();
}

class _CourierCardState extends State<_CourierCard> {
  late final TextEditingController _apiKey;
  late final TextEditingController _apiSecret;
  late final TextEditingController _clientId;
  late final TextEditingController _account;
  late final TextEditingController _username;
  late final TextEditingController _password;
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    final c = widget.store.connectionFor(widget.name);
    _apiKey = TextEditingController(text: c.apiKey);
    _apiSecret = TextEditingController(text: c.apiSecret);
    _clientId = TextEditingController(text: c.clientId);
    _account = TextEditingController(text: c.accountNumber);
    _username = TextEditingController(text: c.username);
    _password = TextEditingController(text: c.password);
  }

  @override
  void dispose() {
    for (final c in [
      _apiKey, _apiSecret, _clientId, _account, _username, _password
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final conn = store.connectionFor(widget.name);
    final parcels =
        store.parcels.where((p) => p.courier == widget.name).toList();
    final delivered =
        parcels.where((p) => p.status == 'delivered').length;
    final returned = parcels.where((p) => p.status == 'returned').length;
    final cod = parcels
        .where((p) => p.status == 'delivered')
        .fold<double>(0, (a, p) => a + p.codAmount);
    final audit = store.auditFor(widget.name);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: const Color(0xFFE8F0FE),
                  child: Text(widget.name[0],
                      style: const TextStyle(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.name,
                          style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: AppColors.cardText)),
                      Text(
                          widget.name == 'TCS'
                              ? "Pakistan's No.1 Courier"
                              : widget.name == 'PostEx'
                                  ? 'Smart Delivery'
                                  : widget.name == 'Leopards'
                                      ? 'There for You'
                                      : 'Courier service',
                          style: const TextStyle(
                              color: AppColors.cardMuted, fontSize: 12)),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: conn.connected
                        ? const Color(0xFFE3F5E9)
                        : const Color(0xFFF1F3F5),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.circle,
                          size: 8,
                          color: conn.connected
                              ? AppColors.success
                              : AppColors.cardMuted),
                      const SizedBox(width: 4),
                      Text(conn.connected ? 'Connected' : 'Not Connected',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: conn.connected
                                  ? AppColors.success
                                  : AppColors.cardMuted)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _miniStat('Total Parcels', '${parcels.length}'),
                _miniStat('Delivered', '$delivered'),
                _miniStat('Returned', '$returned'),
                _miniStat('COD', money(cod)),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Expected Net: ${money(audit.expectedNet)}',
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.cardMuted)),
                Text('Outstanding: ${money(audit.outstanding)}',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: audit.outstanding > 0
                            ? AppColors.danger
                            : AppColors.success)),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => setState(() => _expanded = !_expanded),
                    child: Text(_expanded
                        ? 'Hide Connection Settings'
                        : 'Connection Settings'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      final msg = store.testConnection(conn);
                      final ok = msg.startsWith('OK');
                      showDialog(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: Text(ok
                              ? 'Connection Check'
                              : 'Connection Check Failed'),
                          content: Text(msg),
                          actions: [
                            TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: const Text('OK')),
                          ],
                        ),
                      );
                    },
                    child: const Text('Test Connection'),
                  ),
                ),
              ],
            ),
            if (_expanded) ...[
              const SizedBox(height: 12),
              if (widget.name == 'TCS')
                AppTextField(
                    controller: _clientId, label: 'Client ID (X-IBM-Client-Id)'),
              AppTextField(controller: _apiKey, label: 'API Key'),
              AppTextField(
                  controller: _apiSecret,
                  label: 'API Secret',
                  obscure: true),
              AppTextField(controller: _account, label: 'Account Number'),
              AppTextField(controller: _username, label: 'Username'),
              AppTextField(
                  controller: _password, label: 'Password', obscure: true),
              ElevatedButton(
                onPressed: () async {
                  final c = CourierConnection(
                    courier: widget.name,
                    apiKey: _apiKey.text.trim(),
                    apiSecret: _apiSecret.text.trim(),
                    clientId: _clientId.text.trim(),
                    accountNumber: _account.text.trim(),
                    username: _username.text.trim(),
                    password: _password.text.trim(),
                    connected: _clientId.text.trim().isNotEmpty ||
                        _apiKey.text.trim().isNotEmpty ||
                        _username.text.trim().isNotEmpty ||
                        _account.text.trim().isNotEmpty,
                  );
                  await store.saveConnection(c);
                  if (context.mounted) {
                    showSnack(context,
                        '${widget.name} connection saved${c.connected ? ' — Connected' : ''}');
                  }
                },
                child: const Text('Save Connection'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _miniStat(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(fontSize: 11, color: AppColors.cardMuted)),
        const SizedBox(height: 2),
        Text(value,
            style: const TextStyle(
                fontWeight: FontWeight.w700, color: AppColors.cardText)),
      ],
    );
  }
}
