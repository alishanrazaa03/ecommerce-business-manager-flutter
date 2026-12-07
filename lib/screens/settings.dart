// Settings: business info, currency, default packing cost, per-courier
// rates, notification preferences, theme toggle, data export / clear.
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

class SettingsScreen extends StatefulWidget {
  final AppStore store;
  const SettingsScreen({super.key, required this.store});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _business;
  late final TextEditingController _owner;
  late final TextEditingController _email;
  late final TextEditingController _phone;
  late final TextEditingController _city;
  late final TextEditingController _packing;
  String _currency = 'PKR';
  String _rateCourier = 'TCS';
  final _rateControllers = <String, TextEditingController>{};
  final _currentPassword = TextEditingController();
  final _newPassword = TextEditingController();

  static const _rateFields = [
    ('withinCityDelivery', 'Within-City Delivery (PKR)'),
    ('withinCityReturn', 'Within-City Return (PKR)'),
    ('punjabDelivery', 'Punjab Delivery (PKR)'),
    ('otherProvinceDelivery', 'Other Provinces Delivery (PKR)'),
    ('weightBased', 'Weight-Based Charge (PKR)'),
    ('extraWeight', 'Additional Weight Charge (PKR)'),
    ('fuelSurchargePct', 'Fuel Surcharge (%)'),
    ('codFee', 'COD Fee (PKR)'),
    ('taxPct', 'Tax (%)'),
    ('otherCharges', 'Other Charges (PKR)'),
  ];

  @override
  void initState() {
    super.initState();
    final s = widget.store.settings;
    _business = TextEditingController(text: s.businessName);
    _owner = TextEditingController(text: s.ownerName);
    _email = TextEditingController(text: s.email);
    _phone = TextEditingController(text: s.phone);
    _city = TextEditingController(text: s.city);
    _packing = TextEditingController(
      text: s.defaultPackingCost.toStringAsFixed(0),
    );
    _currency = s.currency;
    _loadRateControllers();
  }

  void _loadRateControllers() {
    final rate =
        widget.store.settings.courierRates[_rateCourier] ?? CourierRate();
    final values = {
      'withinCityDelivery': rate.withinCityDelivery,
      'withinCityReturn': rate.withinCityReturn,
      'punjabDelivery': rate.punjabDelivery,
      'otherProvinceDelivery': rate.otherProvinceDelivery,
      'weightBased': rate.weightBased,
      'extraWeight': rate.extraWeight,
      'fuelSurchargePct': rate.fuelSurchargePct,
      'codFee': rate.codFee,
      'taxPct': rate.taxPct,
      'otherCharges': rate.otherCharges,
    };
    for (final (key, _) in _rateFields) {
      _rateControllers[key]?.dispose();
      _rateControllers[key] = TextEditingController(
        text: (values[key] ?? 0).toStringAsFixed(0),
      );
    }
  }

  @override
  void dispose() {
    for (final c in [
      _business,
      _owner,
      _email,
      _phone,
      _city,
      _packing,
      _currentPassword,
      _newPassword,
      ..._rateControllers.values,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _saveBusiness() async {
    final s = widget.store.settings;
    s.businessName = _business.text.trim();
    s.ownerName = _owner.text.trim();
    s.email = _email.text.trim();
    s.phone = _phone.text.trim();
    s.city = _city.text.trim();
    s.currency = _currency;
    s.defaultPackingCost = double.tryParse(_packing.text) ?? 0;
    await widget.store.saveSettings(s);
    if (!mounted) return;
    showSnack(context, 'Settings saved');
  }

  Future<void> _saveRates() async {
    double v(String k) =>
        double.tryParse(_rateControllers[k]?.text ?? '0') ?? 0;
    widget.store.settings.courierRates[_rateCourier] = CourierRate(
      withinCityDelivery: v('withinCityDelivery'),
      withinCityReturn: v('withinCityReturn'),
      punjabDelivery: v('punjabDelivery'),
      otherProvinceDelivery: v('otherProvinceDelivery'),
      weightBased: v('weightBased'),
      extraWeight: v('extraWeight'),
      fuelSurchargePct: v('fuelSurchargePct'),
      codFee: v('codFee'),
      taxPct: v('taxPct'),
      otherCharges: v('otherCharges'),
    );
    await widget.store.saveSettings(widget.store.settings);
    if (!mounted) return;
    showSnack(context, '$_rateCourier rates saved');
  }

  Future<void> _changePassword() async {
    final error = await widget.store.changePassword(
      currentPassword: _currentPassword.text,
      newPassword: _newPassword.text,
    );
    if (!mounted) return;
    if (error != null) {
      showSnack(context, error, error: true);
      return;
    }
    _currentPassword.clear();
    _newPassword.clear();
    showSnack(context, 'Password changed');
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final s = store.settings;
    const notifLabels = {
      'payment_received': 'Payment received',
      'cod_delayed': 'COD payment delayed',
      'parcel_delivered': 'Parcel delivered',
      'parcel_returned': 'Parcel returned',
      'shipment_delayed': 'Shipment delayed',
      'deduction': 'Unexpected deduction',
      'payment_mismatch': 'Payment mismatch',
      'outstanding': 'Outstanding balance',
      'api_error': 'API connection error',
    };
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const SectionTitle('Business Information'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    AppTextField(controller: _business, label: 'Business Name'),
                    AppTextField(controller: _owner, label: 'Owner Name'),
                    AppTextField(
                      controller: _email,
                      label: 'Email',
                      keyboardType: TextInputType.emailAddress,
                    ),
                    AppTextField(
                      controller: _phone,
                      label: 'Phone',
                      keyboardType: TextInputType.phone,
                    ),
                    AppTextField(controller: _city, label: 'City'),
                    DropdownButtonFormField<String>(
                      initialValue: _currency,
                      decoration: const InputDecoration(labelText: 'Currency'),
                      items: const ['PKR', 'USD', 'AED', 'GBP', 'INR']
                          .map(
                            (c) => DropdownMenuItem(value: c, child: Text(c)),
                          )
                          .toList(),
                      onChanged: (v) => setState(() => _currency = v ?? 'PKR'),
                    ),
                    const SizedBox(height: 12),
                    AppTextField(
                      controller: _packing,
                      label: 'Default Packing Cost (PKR)',
                      keyboardType: TextInputType.number,
                    ),
                    ElevatedButton(
                      onPressed: _saveBusiness,
                      child: const Text('Save Business Settings'),
                    ),
                  ],
                ),
              ),
            ),
            const SectionTitle('Courier Rates'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: _rateCourier,
                      decoration: const InputDecoration(labelText: 'Courier'),
                      items: couriers
                          .map(
                            (c) => DropdownMenuItem(value: c, child: Text(c)),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() {
                          _rateCourier = v;
                          _loadRateControllers();
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    for (final (key, label) in _rateFields)
                      AppTextField(
                        controller: _rateControllers[key]!,
                        label: label,
                        keyboardType: TextInputType.number,
                      ),
                    ElevatedButton(
                      onPressed: _saveRates,
                      child: const Text('Save Courier Rates'),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Rates are used for estimates only. Actual charges from courier statements are stored separately on each parcel.',
                      style: TextStyle(
                        color: AppColors.cardMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SectionTitle('Appearance'),
            Card(
              child: SwitchListTile(
                title: const Text(
                  'Dark mode',
                  style: TextStyle(color: AppColors.cardText),
                ),
                subtitle: const Text(
                  'Dark navy theme (like the mockup)',
                  style: TextStyle(color: AppColors.cardMuted),
                ),
                value: s.darkMode,
                onChanged: (v) async {
                  s.darkMode = v;
                  await store.saveSettings(s);
                },
              ),
            ),
            const SectionTitle('Notification Preferences'),
            Card(
              child: Column(
                children: notifLabels.entries
                    .map(
                      (e) => SwitchListTile(
                        title: Text(
                          e.value,
                          style: const TextStyle(color: AppColors.cardText),
                        ),
                        value: s.notifications[e.key] ?? true,
                        onChanged: (v) async {
                          s.notifications[e.key] = v;
                          await store.saveSettings(s);
                        },
                      ),
                    )
                    .toList(),
              ),
            ),
            const SectionTitle('Account'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      store.currentUserName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.cardText,
                      ),
                    ),
                    Text(
                      store.currentUserEmail,
                      style: const TextStyle(color: AppColors.cardMuted),
                    ),
                    if (store.settings.businessName.isNotEmpty)
                      Text(
                        store.settings.businessName,
                        style: const TextStyle(color: AppColors.cardMuted),
                      ),
                    if (store.settings.phone.isNotEmpty)
                      Text(
                        store.settings.phone,
                        style: const TextStyle(color: AppColors.cardMuted),
                      ),
                    const SizedBox(height: 8),
                    Text(
                      store.isCloudLoggedIn
                          ? 'Account protected by email OTP'
                          : store.cloudConfigured
                          ? 'Local account on this device'
                          : 'Local account (cloud not configured)',
                      style: const TextStyle(color: AppColors.cardMuted),
                    ),
                    if (store.cloudStatus.isNotEmpty)
                      Text(
                        store.cloudStatus,
                        style: const TextStyle(color: AppColors.cardMuted),
                      ),
                    const SizedBox(height: 12),
                    if (store.isCloudLoggedIn) ...[
                      ElevatedButton.icon(
                        onPressed: store.cloudSyncing
                            ? null
                            : () async {
                                final error = await store.syncCloudNow();
                                if (context.mounted) {
                                  showSnack(
                                    context,
                                    error ?? 'Cloud data synced securely',
                                  );
                                }
                              },
                        icon: const Icon(Icons.cloud_sync_outlined),
                        label: Text(
                          store.cloudSyncing
                              ? 'Syncing...'
                              : 'Sync Cloud Data Now',
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Courier passwords/API keys stay on this device and are not uploaded.',
                        style: TextStyle(color: AppColors.cardMuted),
                      ),
                    ] else ...[
                      AppTextField(
                        controller: _currentPassword,
                        label: 'Current Password',
                        obscure: true,
                      ),
                      AppTextField(
                        controller: _newPassword,
                        label: 'New Password',
                        obscure: true,
                      ),
                      ElevatedButton(
                        onPressed: _changePassword,
                        child: const Text('Change Password'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SectionTitle('Data Management'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ElevatedButton.icon(
                      onPressed: () async {
                        final ok = await saveTextFile(
                          'ecom-audit-backup.json',
                          store.exportAllJson(),
                        );
                        if (context.mounted) {
                          showSnack(
                            context,
                            ok ? 'Backup saved' : 'Export cancelled',
                          );
                        }
                      },
                      icon: const Icon(Icons.backup),
                      label: const Text('Export All Data (JSON)'),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final ok = await saveTextFile(
                          'parcels.csv',
                          store.parcelsCsv(),
                        );
                        if (context.mounted) {
                          showSnack(
                            context,
                            ok ? 'Parcels CSV saved' : 'Export cancelled',
                          );
                        }
                      },
                      icon: const Icon(Icons.download),
                      label: const Text('Export Parcels (CSV)'),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final ok = await saveTextFile(
                          'orders.csv',
                          store.ordersCsv(),
                        );
                        if (context.mounted) {
                          showSnack(
                            context,
                            ok ? 'Orders CSV saved' : 'Export cancelled',
                          );
                        }
                      },
                      icon: const Icon(Icons.download),
                      label: const Text('Export Orders (CSV)'),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton(
                      onPressed: () async {
                        final ok = await confirmDialog(
                          context,
                          'Clear all data',
                          'Delete ALL orders, parcels, products, payments and expenses? This cannot be undone.',
                        );
                        if (!ok) return;
                        await store.clearAllData();
                        if (context.mounted) {
                          showSnack(context, 'All data cleared');
                        }
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.danger,
                        side: const BorderSide(color: AppColors.danger),
                      ),
                      child: const Text('Clear All Data'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Center(
              child: Text(
                'Ecom Audit v1.3.4 • Free & offline-first',
                style: TextStyle(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? Colors.white60
                      : AppColors.cardMuted,
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],
        );
      },
    );
  }
}
