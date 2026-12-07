// Couriers: live connection settings, test, manual sync, auto-sync status,
// per-courier overview and recent sync logs. Credentials are stored locally
// and sent only to the selected courier's API.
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
  bool _syncingAll = false;

  Future<void> _syncAll() async {
    setState(() => _syncingAll = true);
    final logs = await widget.store.syncAllCouriers();
    if (!mounted) return;
    setState(() => _syncingAll = false);
    if (logs.isEmpty) {
      showSnack(
        context,
        'No courier is connected yet. Save credentials for a courier first.',
        error: true,
      );
      return;
    }
    final updated = logs.fold<int>(0, (a, l) => a + l.updated);
    final imported = logs.fold<int>(0, (a, l) => a + l.imported);
    final failed = logs.fold<int>(0, (a, l) => a + l.failed);
    showSnack(
      context,
      'Sync complete: $updated updated, $imported imported, $failed failed.',
      error: failed > 0,
    );
  }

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
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Courier Sync',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppColors.cardText,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Sync updates parcel status, charges, tax and settlement where the courier API provides them. Auto-sync runs every 30 minutes while the app is open.',
                      style: TextStyle(color: AppColors.cardMuted),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      onPressed: _syncingAll ? null : _syncAll,
                      icon: _syncingAll
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.sync),
                      label: Text(
                        _syncingAll ? 'Syncing…' : 'Sync All Couriers',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: ['All', ...couriers]
                    .map(
                      (c) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(c),
                          selected: _filter == c,
                          onSelected: (_) => setState(() => _filter = c),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
            const SizedBox(height: 12),
            for (final name in cards) _CourierCard(store: store, name: name),
            if (store.syncLogs.isNotEmpty) ...[
              const SectionTitle('Recent Sync Logs'),
              Card(
                child: Column(
                  children: store.syncLogs.take(8).map((log) {
                    return ListTile(
                      leading: Icon(
                        log.success ? Icons.check_circle : Icons.error,
                        color: log.success
                            ? AppColors.success
                            : AppColors.danger,
                      ),
                      title: Text(
                        '${log.courier} • ${log.trigger}',
                        style: const TextStyle(color: AppColors.cardText),
                      ),
                      subtitle: Text(
                        '${log.timestamp.replaceFirst('T', ' ').split('.').first}\n${log.message}',
                        style: const TextStyle(color: AppColors.cardMuted),
                      ),
                      isThreeLine: true,
                    );
                  }).toList(),
                ),
              ),
            ],
            const SizedBox(height: 12),
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.info, color: AppColors.primary),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'About courier connections',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.cardText,
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 8),
                    Text(
                      'Credentials are stored only on this device and sent only to the selected courier. PostEx, Leopards and M&P can import parcels from the courier account; TCS can too with ENVIO bearer token + username + password + account/customer number. Other couriers update CNs added manually, by bulk paste or CSV upload. Delivered never automatically means paid.',
                      style: TextStyle(color: AppColors.cardMuted),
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
  late final TextEditingController _endpoint;
  late final TextEditingController _authHeader;
  late final TextEditingController _syncFrom;
  late final TextEditingController _locationId;
  bool _expanded = false;
  bool _autoSync = true;
  bool _busy = false;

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
    _endpoint = TextEditingController(text: c.trackingEndpoint);
    _authHeader = TextEditingController(text: c.authHeaderName);
    _syncFrom = TextEditingController(text: c.syncFromDate);
    _locationId = TextEditingController(text: c.locationId);
    _autoSync = c.autoSync;
  }

  @override
  void dispose() {
    for (final c in [
      _apiKey,
      _apiSecret,
      _clientId,
      _account,
      _username,
      _password,
      _endpoint,
      _authHeader,
      _syncFrom,
      _locationId,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  CourierConnection _connectionFromFields() {
    final old = widget.store.connectionFor(widget.name);
    return CourierConnection(
      courier: widget.name,
      apiKey: _apiKey.text.trim(),
      apiSecret: _apiSecret.text.trim(),
      clientId: _clientId.text.trim(),
      accountNumber: _account.text.trim(),
      username: _username.text.trim(),
      password: _password.text.trim(),
      trackingEndpoint: _endpoint.text.trim(),
      authHeaderName: _authHeader.text.trim(),
      syncFromDate: _syncFrom.text.trim(),
      locationId: _locationId.text.trim(),
      autoSync: _autoSync,
      lastSyncAt: old.lastSyncAt,
      lastSyncMessage: old.lastSyncMessage,
    );
  }

  Future<CourierConnection> _save({bool showMessage = true}) async {
    final c = _connectionFromFields();
    await widget.store.saveConnection(c);
    if (showMessage && mounted) {
      showSnack(
        context,
        c.connected
            ? '${widget.name} connection saved — Connected'
            : '${widget.name} saved. ${c.credentialHint}',
        error: !c.connected,
      );
    }
    return c;
  }

  Future<void> _test() async {
    setState(() => _busy = true);
    final c = await _save(showMessage: false);
    final msg = await widget.store.testConnection(c);
    if (!mounted) return;
    setState(() => _busy = false);
    final ok = msg.startsWith('OK');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ok ? 'Connection Check' : 'Connection Check Failed'),
        content: Text(msg),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _sync() async {
    setState(() => _busy = true);
    await _save(showMessage: false);
    final log = await widget.store.syncCourier(widget.name);
    if (!mounted) return;
    setState(() => _busy = false);
    showSnack(context, log.message, error: !log.success);
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final conn = store.connectionFor(widget.name);
    final parcels = store.parcels
        .where((p) => p.courier == widget.name)
        .toList();
    final delivered = parcels.where((p) => p.status == 'delivered').length;
    final returned = parcels.where((p) => p.status == 'returned').length;
    final cod = parcels
        .where((p) => p.status == 'delivered')
        .fold<double>(0, (a, p) => a + p.codAmount);
    final audit = store.auditFor(widget.name);
    final syncing = _busy || store.syncingCouriers.contains(widget.name);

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
                  child: Text(
                    widget.name[0],
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.name,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: AppColors.cardText,
                        ),
                      ),
                      Text(
                        conn.credentialHint,
                        style: const TextStyle(
                          color: AppColors.cardMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: conn.connected
                        ? const Color(0xFFE3F5E9)
                        : const Color(0xFFF1F3F5),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.circle,
                        size: 8,
                        color: conn.connected
                            ? AppColors.success
                            : AppColors.cardMuted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        conn.connected ? 'Connected' : 'Not Connected',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: conn.connected
                              ? AppColors.success
                              : AppColors.cardMuted,
                        ),
                      ),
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
                Text(
                  'Expected Net: ${money(audit.expectedNet)}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.cardMuted,
                  ),
                ),
                Text(
                  'Remaining: ${money(audit.outstanding)}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: audit.outstanding > 0
                        ? AppColors.danger
                        : AppColors.success,
                  ),
                ),
              ],
            ),
            if (conn.lastSyncAt != null || conn.lastSyncMessage.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                [
                  if (conn.lastSyncAt != null)
                    'Last sync: ${conn.lastSyncAt!.replaceFirst('T', ' ').split('.').first}',
                  if (conn.lastSyncMessage.isNotEmpty) conn.lastSyncMessage,
                ].join('\n'),
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.cardMuted,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: () => setState(() => _expanded = !_expanded),
                  child: Text(
                    _expanded ? 'Hide Settings' : 'Connection Settings',
                  ),
                ),
                OutlinedButton(
                  onPressed: syncing ? null : _test,
                  child: const Text('Test Connection'),
                ),
                ElevatedButton.icon(
                  onPressed: syncing ? null : _sync,
                  icon: syncing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.sync, size: 18),
                  label: Text(syncing ? 'Syncing…' : 'Sync Now'),
                ),
              ],
            ),
            if (_expanded) ...[
              const SizedBox(height: 12),
              ..._credentialFields(),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Auto-sync every 30 minutes',
                  style: TextStyle(color: AppColors.cardText),
                ),
                subtitle: const Text(
                  'While the app is open',
                  style: TextStyle(color: AppColors.cardMuted),
                ),
                value: _autoSync,
                onChanged: (v) => setState(() => _autoSync = v),
              ),
              ElevatedButton(
                onPressed: syncing ? null : () => _save(),
                child: const Text('Save Connection'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _credentialFields() {
    switch (widget.name) {
      case 'TCS':
        return [
          AppTextField(
            controller: _apiKey,
            label: 'ENVIO Bearer Token (Get Bearer Token)',
            obscure: true,
          ),
          AppTextField(
            controller: _clientId,
            label: 'Tracking Client ID (optional)',
            obscure: true,
          ),
          AppTextField(
            controller: _endpoint,
            label: 'Custom Tracking Endpoint (optional)',
            hint: 'https://…/{cn}',
          ),
          AppTextField(controller: _username, label: 'ENVIO Username'),
          AppTextField(
            controller: _password,
            label: 'ENVIO Password',
            obscure: true,
          ),
          AppTextField(
            controller: _account,
            label: 'TCS Account / Customer Number',
          ),
          AppTextField(
            controller: _locationId,
            label: 'Cost Center Code (optional)',
          ),
          DateField(
            controller: _syncFrom,
            label: 'Full History From (optional)',
            required: false,
          ),
        ];
      case 'PostEx':
        return [
          AppTextField(
            controller: _apiKey,
            label: 'Merchant API Token',
            obscure: true,
          ),
          DateField(
            controller: _syncFrom,
            label: 'Import Orders From (optional)',
            required: false,
          ),
        ];
      case 'Leopards':
        return [
          AppTextField(controller: _apiKey, label: 'API Key', obscure: true),
          AppTextField(
            controller: _password,
            label: 'API Password',
            obscure: true,
          ),
          DateField(
            controller: _syncFrom,
            label: 'Full History From (optional)',
            required: false,
          ),
        ];
      case 'M&P':
        return [
          AppTextField(controller: _username, label: 'API Username'),
          AppTextField(
            controller: _password,
            label: 'API Password',
            obscure: true,
          ),
          AppTextField(controller: _account, label: 'Account Number'),
          AppTextField(
            controller: _locationId,
            label: 'Location ID (for account parcel/payment list)',
          ),
          DateField(
            controller: _syncFrom,
            label: 'Full History From (optional)',
            required: false,
          ),
        ];
      case 'Call Courier':
        return [
          AppTextField(
            controller: _account,
            label: 'Account Number (optional)',
          ),
        ];
      case 'Pakistan Post':
        return const [
          Text(
            'No API key needed. Add parcels with their article/CN number, then Sync Now.',
            style: TextStyle(color: AppColors.cardMuted),
          ),
          SizedBox(height: 12),
        ];
      case 'Trax':
        return [
          AppTextField(
            controller: _apiKey,
            label: 'Trax/Sonic API Key',
            obscure: true,
          ),
          AppTextField(
            controller: _endpoint,
            label: 'Custom Tracking Endpoint (optional)',
            hint: 'https://…/{cn}',
          ),
        ];
      default:
        return [
          AppTextField(
            controller: _endpoint,
            label: 'Tracking API Endpoint',
            hint: 'https://api.example.com/track/{cn}',
          ),
          AppTextField(
            controller: _apiKey,
            label: 'API Key / Token',
            obscure: true,
          ),
          AppTextField(
            controller: _authHeader,
            label: 'Auth Header Name (optional)',
            hint: 'x-api-key',
          ),
          AppTextField(controller: _username, label: 'Username (optional)'),
          AppTextField(
            controller: _password,
            label: 'Password (optional)',
            obscure: true,
          ),
          AppTextField(
            controller: _account,
            label: 'Account Number (optional)',
          ),
        ];
    }
  }

  Widget _miniStat(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppColors.cardMuted),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            color: AppColors.cardText,
          ),
        ),
      ],
    );
  }
}
