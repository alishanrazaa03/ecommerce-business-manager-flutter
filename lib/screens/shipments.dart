// Shipments (parcels): list with status filter + counts, add/edit form,
// CSV import (duplicate CNs skipped, status normalized), export.
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

class ShipmentsScreen extends StatefulWidget {
  final AppStore store;
  const ShipmentsScreen({super.key, required this.store});

  @override
  State<ShipmentsScreen> createState() => _ShipmentsScreenState();
}

class _ShipmentsScreenState extends State<ShipmentsScreen> {
  String _query = '';
  String _statusFilter = 'All';
  bool _importing = false;

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        var list = store.parcels.toList()
          ..sort((a, b) => b.bookingDate.compareTo(a.bookingDate));
        final counts = <String, int>{};
        for (final p in store.parcels) {
          counts[p.status] = (counts[p.status] ?? 0) + 1;
        }
        final stuck = store.parcels.where((p) {
          if (p.status != 'in_transit') return false;
          return DateTime.now().difference(parseDate(p.bookingDate)).inDays > 7;
        }).length;
        if (_statusFilter == 'Stuck') {
          list = list
              .where(
                (p) =>
                    p.status == 'in_transit' &&
                    DateTime.now().difference(parseDate(p.bookingDate)).inDays >
                        7,
              )
              .toList();
        } else if (_statusFilter != 'All') {
          list = list.where((p) => p.status == _statusFilter).toList();
        }
        if (_query.isNotEmpty) {
          final q = _query.toLowerCase();
          list = list
              .where(
                (p) =>
                    p.cn.toLowerCase().contains(q) ||
                    p.consignee.toLowerCase().contains(q) ||
                    p.orderRef.toLowerCase().contains(q) ||
                    p.city.toLowerCase().contains(q) ||
                    p.phone.contains(q) ||
                    p.address.toLowerCase().contains(q),
              )
              .toList();
        }
        final filters = [
          'All',
          'booked',
          'in_transit',
          'out_for_delivery',
          'delivery_attempted',
          'delivered',
          'return_in_transit',
          'returned',
          'Stuck',
        ];
        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _openForm(context, null),
            icon: const Icon(Icons.add),
            label: const Text('Add Parcel'),
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        decoration: const InputDecoration(
                          hintText: 'Search CN, customer, city…',
                          prefixIcon: Icon(Icons.search),
                        ),
                        onChanged: (v) => setState(() => _query = v),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Sync all couriers',
                      onPressed: _importing ? null : _syncAll,
                      icon: const Icon(Icons.sync),
                    ),
                    IconButton(
                      tooltip: 'Bulk add CNs',
                      onPressed: _importing ? null : _bulkCns,
                      icon: const Icon(Icons.playlist_add),
                    ),
                    IconButton(
                      tooltip: 'Manual upload parcels/report CSV',
                      onPressed: _importing ? null : _importCsv,
                      icon: const Icon(Icons.upload_file),
                    ),
                    IconButton(
                      tooltip: 'Export parcels CSV',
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
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: filters
                        .map(
                          (s) => Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(
                                s == 'All'
                                    ? 'All (${store.parcels.length})'
                                    : s == 'Stuck'
                                    ? 'Stuck ($stuck)'
                                    : '${statusLabels[s] ?? s} (${counts[s] ?? 0})',
                              ),
                              selected: _statusFilter == s,
                              onSelected: (_) =>
                                  setState(() => _statusFilter = s),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: list.isEmpty
                    ? EmptyState(
                        icon: Icons.local_shipping,
                        title: 'No parcels yet',
                        message: store.parcels.isEmpty
                            ? 'Sync a connected courier, add CNs in bulk, add a parcel manually, or upload a courier report CSV.'
                            : 'No parcels match this search or filter.',
                        buttonLabel: store.parcels.isEmpty
                            ? 'Import parcels CSV'
                            : null,
                        onButton: store.parcels.isEmpty ? _importCsv : null,
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                        itemCount: list.length,
                        itemBuilder: (context, i) {
                          final p = list[i];
                          final isStuck =
                              p.status == 'in_transit' &&
                              DateTime.now()
                                      .difference(parseDate(p.bookingDate))
                                      .inDays >
                                  7;
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: p.status == 'delivered'
                                    ? const Color(0xFFE3F5E9)
                                    : p.status == 'returned'
                                    ? const Color(0xFFFDECEA)
                                    : const Color(0xFFE8F0FE),
                                child: Icon(
                                  p.status == 'delivered'
                                      ? Icons.check
                                      : p.status == 'returned'
                                      ? Icons.undo
                                      : Icons.local_shipping,
                                  color: p.status == 'delivered'
                                      ? AppColors.success
                                      : p.status == 'returned'
                                      ? AppColors.danger
                                      : AppColors.primary,
                                ),
                              ),
                              title: Text(
                                '${p.courier} • ${p.cn}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.cardText,
                                ),
                              ),
                              subtitle: Text(
                                [
                                  '${p.consignee} • ${p.phone} • ${p.city} • ${p.bookingDate}${isStuck ? ' • STUCK >7 days' : ''}',
                                  if (p.rawStatus.isNotEmpty)
                                    'Courier: ${p.rawStatus}',
                                  if (p.productName.isNotEmpty)
                                    'Product: ${p.productName} × ${p.productQuantity} • Cost ${money((p.productCost + p.packingCost) * p.productQuantity, store.settings.currency)}',
                                  'Payment: ${p.paymentStatus}${p.settlementReference.isEmpty ? '' : ' • ${p.settlementReference}'}',
                                  if (p.lastSyncedAt != null)
                                    'Synced: ${p.lastSyncedAt!.replaceFirst('T', ' ').split('.').first}',
                                ].join('\n'),
                                style: const TextStyle(
                                  color: AppColors.cardMuted,
                                ),
                              ),
                              trailing: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    money(p.codAmount, store.settings.currency),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.cardText,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  statusChip(p.status),
                                ],
                              ),
                              onTap: () => _openForm(context, p),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _openForm(BuildContext context, Parcel? existing) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            ParcelFormScreen(store: widget.store, existing: existing),
      ),
    );
  }

  Future<void> _syncAll() async {
    setState(() => _importing = true);
    final logs = await widget.store.syncAllCouriers();
    if (!mounted) return;
    setState(() => _importing = false);
    if (logs.isEmpty) {
      showSnack(
        context,
        'Connect a courier first in More → Courier Connect.',
        error: true,
      );
      return;
    }
    final updated = logs.fold<int>(0, (a, l) => a + l.updated);
    final imported = logs.fold<int>(0, (a, l) => a + l.imported);
    final failed = logs.fold<int>(0, (a, l) => a + l.failed);
    showSnack(
      context,
      'Courier sync complete: $imported imported, $updated updated, $failed failed.',
      error: failed > 0,
    );
  }

  Future<void> _bulkCns() async {
    var courier = 'TCS';
    final controller = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Bulk Add CNs'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: courier,
                  decoration: const InputDecoration(labelText: 'Courier'),
                  items: couriers
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) => setDialogState(() => courier = v ?? 'TCS'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: controller,
                  minLines: 5,
                  maxLines: 10,
                  decoration: const InputDecoration(
                    labelText: 'Paste CNs (one per line)',
                    alignLabelWithHint: true,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Add & Sync'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) {
      controller.dispose();
      return;
    }
    setState(() => _importing = true);
    final (added, skipped) = await widget.store.addBulkCns(
      courier,
      controller.text,
    );
    controller.dispose();
    final log = await widget.store.syncCourier(courier);
    if (!mounted) return;
    setState(() => _importing = false);
    showSnack(
      context,
      '$added CN(s) added, $skipped already existed. ${log.message}',
      error: !log.success,
    );
  }

  Future<void> _importCsv() async {
    final text = await pickCsvText();
    if (text == null) return;
    setState(() => _importing = true);
    final (added, updated) = await widget.store.importParcelsCsv(text);
    setState(() => _importing = false);
    if (!mounted) return;
    showSnack(
      context,
      'Manual upload complete: $added added, $updated updated.',
    );
  }
}

class ParcelFormScreen extends StatefulWidget {
  final AppStore store;
  final Parcel? existing;
  const ParcelFormScreen({super.key, required this.store, this.existing});

  @override
  State<ParcelFormScreen> createState() => _ParcelFormScreenState();
}

class _ParcelFormScreenState extends State<ParcelFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _cn;
  late final TextEditingController _orderRef;
  late final TextEditingController _date;
  late final TextEditingController _consignee;
  late final TextEditingController _phone;
  late final TextEditingController _address;
  late final TextEditingController _city;
  late final TextEditingController _cod;
  late final TextEditingController _deliveryCharges;
  late final TextEditingController _returnCharges;
  late final TextEditingController _tax;
  late final TextEditingController _deliveryDate;
  late final TextEditingController _returnDate;
  late final TextEditingController _estCharges;
  late final TextEditingController _actualCharges;
  String _courier = 'TCS';
  String _status = 'booked';
  String _paymentStatus = 'pending';
  String _productId = '';
  late final TextEditingController _productQty;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _cn = TextEditingController(text: e?.cn ?? '');
    _orderRef = TextEditingController(text: e?.orderRef ?? '');
    _date = TextEditingController(
      text: e?.bookingDate ?? dateKey(DateTime.now()),
    );
    _consignee = TextEditingController(text: e?.consignee ?? '');
    _phone = TextEditingController(text: e?.phone ?? '');
    _address = TextEditingController(text: e?.address ?? '');
    _city = TextEditingController(text: e?.city ?? '');
    _cod = TextEditingController(
      text: e == null ? '' : e.codAmount.toStringAsFixed(0),
    );
    _deliveryCharges = TextEditingController(
      text: e == null ? '0' : e.deliveryCharges.toStringAsFixed(0),
    );
    _returnCharges = TextEditingController(
      text: e == null ? '0' : e.returnCharges.toStringAsFixed(0),
    );
    _tax = TextEditingController(
      text: e == null ? '0' : e.tax.toStringAsFixed(0),
    );
    _deliveryDate = TextEditingController(text: e?.deliveryDate ?? '');
    _returnDate = TextEditingController(text: e?.returnDate ?? '');
    _estCharges = TextEditingController(
      text: e == null ? '0' : e.estimatedCharges.toStringAsFixed(0),
    );
    _actualCharges = TextEditingController(
      text: e == null ? '0' : e.actualCharges.toStringAsFixed(0),
    );
    _courier = e?.courier ?? 'TCS';
    _status = e?.status ?? 'booked';
    _paymentStatus = e?.paymentStatus ?? 'pending';
    _productId = e?.productId ?? '';
    _productQty = TextEditingController(text: '${e?.productQuantity ?? 1}');
  }

  @override
  void dispose() {
    for (final c in [
      _cn,
      _orderRef,
      _date,
      _consignee,
      _phone,
      _address,
      _city,
      _cod,
      _deliveryCharges,
      _returnCharges,
      _tax,
      _deliveryDate,
      _returnDate,
      _estCharges,
      _actualCharges,
      _productQty,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final p = Parcel(
      id: widget.existing?.id ?? uid(),
      cn: _cn.text.trim(),
      orderRef: _orderRef.text.trim(),
      bookingDate: _date.text,
      consignee: _consignee.text.trim(),
      phone: _phone.text.trim(),
      address: _address.text.trim(),
      city: _city.text.trim(),
      courier: _courier,
      status: _status,
      codAmount: double.tryParse(_cod.text) ?? 0,
      deliveryCharges: double.tryParse(_deliveryCharges.text) ?? 0,
      returnCharges: double.tryParse(_returnCharges.text) ?? 0,
      tax: double.tryParse(_tax.text) ?? 0,
      deliveryDate: _deliveryDate.text.isEmpty ? null : _deliveryDate.text,
      returnDate: _returnDate.text.isEmpty ? null : _returnDate.text,
      paymentStatus: _paymentStatus,
      estimatedCharges: double.tryParse(_estCharges.text) ?? 0,
      actualCharges: double.tryParse(_actualCharges.text) ?? 0,
      rawStatus: widget.existing?.rawStatus ?? '',
      lastSyncedAt: widget.existing?.lastSyncedAt,
      trackingHistory: widget.existing?.trackingHistory ?? [],
      settlementAmount: widget.existing?.settlementAmount ?? 0,
      settlementDate: widget.existing?.settlementDate,
      settlementReference: widget.existing?.settlementReference ?? '',
      productId: _productId,
      productName:
          widget.store.products
              .where((x) => x.id == _productId)
              .map((x) => x.name)
              .firstOrNull ??
          '',
      productQuantity: int.tryParse(_productQty.text) ?? 1,
      productCost:
          widget.store.products
              .where((x) => x.id == _productId)
              .map((x) => x.purchaseCost + x.otherExpenses)
              .firstOrNull ??
          0,
      packingCost:
          widget.store.products
              .where((x) => x.id == _productId)
              .map((x) => x.packingCost)
              .firstOrNull ??
          0,
    );
    await widget.store.saveParcel(p);
    if (!mounted) return;
    showSnack(
      context,
      widget.existing == null ? 'Parcel saved' : 'Parcel updated',
    );
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final ok = await confirmDialog(
      context,
      'Delete parcel',
      'Delete parcel ${_cn.text}?',
    );
    if (!ok) return;
    await widget.store.deleteParcel(widget.existing!.id);
    if (!mounted) return;
    showSnack(context, 'Parcel deleted');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'Add Parcel' : 'Edit Parcel'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            AppTextField(
              controller: _cn,
              label: 'Consignment Number (CN)',
              validator: (v) => requiredValidator(v, 'CN'),
            ),
            AppTextField(controller: _orderRef, label: 'Order Ref'),
            DropdownButtonFormField<String>(
              initialValue: _productId,
              decoration: const InputDecoration(
                labelText: 'Product Sent in This Order',
              ),
              items: [
                const DropdownMenuItem(
                  value: '',
                  child: Text('Auto / Not selected'),
                ),
                ...widget.store.products.map(
                  (product) => DropdownMenuItem(
                    value: product.id,
                    child: Text(product.name),
                  ),
                ),
              ],
              onChanged: (v) => setState(() => _productId = v ?? ''),
            ),
            const SizedBox(height: 12),
            AppTextField(
              controller: _productQty,
              label: 'Product Quantity',
              keyboardType: TextInputType.number,
            ),
            DateField(controller: _date, label: 'Booking Date'),
            AppTextField(
              controller: _consignee,
              label: 'Consignee Name',
              validator: (v) => requiredValidator(v, 'Consignee'),
            ),
            AppTextField(
              controller: _phone,
              label: 'Consignee Phone',
              keyboardType: TextInputType.phone,
            ),
            AppTextField(controller: _address, label: 'Customer Address'),
            AppTextField(
              controller: _city,
              label: 'Destination City',
              validator: (v) => requiredValidator(v, 'City'),
            ),
            DropdownButtonFormField<String>(
              initialValue: _courier,
              decoration: const InputDecoration(labelText: 'Courier'),
              items: couriers
                  .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                  .toList(),
              onChanged: (v) => setState(() => _courier = v ?? 'TCS'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _status,
              decoration: const InputDecoration(labelText: 'Status'),
              items: parcelStatuses
                  .map(
                    (s) => DropdownMenuItem(
                      value: s,
                      child: Text(statusLabels[s] ?? s),
                    ),
                  )
                  .toList(),
              onChanged: (v) => setState(() => _status = v ?? 'booked'),
            ),
            const SizedBox(height: 12),
            AppTextField(
              controller: _cod,
              label: 'COD Amount (PKR)',
              keyboardType: TextInputType.number,
              validator: (v) => numberValidator(v, 'COD amount'),
            ),
            AppTextField(
              controller: _deliveryCharges,
              label: 'Delivery Charges (PKR)',
              keyboardType: TextInputType.number,
              validator: (v) => numberValidator(v, 'Delivery charges'),
            ),
            AppTextField(
              controller: _returnCharges,
              label: 'Return Charges (PKR)',
              keyboardType: TextInputType.number,
            ),
            AppTextField(
              controller: _tax,
              label: 'Tax (PKR)',
              keyboardType: TextInputType.number,
            ),
            DateField(
              controller: _deliveryDate,
              label: 'Delivery Date (optional)',
              required: false,
            ),
            DateField(
              controller: _returnDate,
              label: 'Return Date (optional)',
              required: false,
            ),
            DropdownButtonFormField<String>(
              initialValue: _paymentStatus,
              decoration: const InputDecoration(labelText: 'Payment Status'),
              items: const [
                DropdownMenuItem(value: 'pending', child: Text('Pending')),
                DropdownMenuItem(value: 'settled', child: Text('Settled')),
              ],
              onChanged: (v) => setState(() => _paymentStatus = v ?? 'pending'),
            ),
            const SizedBox(height: 12),
            AppTextField(
              controller: _estCharges,
              label: 'Estimated Charges (PKR)',
              keyboardType: TextInputType.number,
            ),
            AppTextField(
              controller: _actualCharges,
              label: 'Actual Charges (PKR)',
              keyboardType: TextInputType.number,
            ),
            if (widget.existing != null &&
                (widget.existing!.rawStatus.isNotEmpty ||
                    widget.existing!.trackingHistory.isNotEmpty ||
                    widget.existing!.settlementReference.isNotEmpty)) ...[
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Courier Details',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.cardText,
                        ),
                      ),
                      if (widget.existing!.rawStatus.isNotEmpty)
                        Text('Status: ${widget.existing!.rawStatus}'),
                      if (widget.existing!.settlementReference.isNotEmpty)
                        Text(
                          'Payment ref: ${widget.existing!.settlementReference}',
                        ),
                      if (widget.existing!.settlementAmount != 0)
                        Text(
                          'Settlement: ${money(widget.existing!.settlementAmount)}',
                        ),
                      for (final event in widget.existing!.trackingHistory)
                        Text(
                          '• $event',
                          style: const TextStyle(
                            color: AppColors.cardMuted,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _save, child: const Text('Save Parcel')),
            if (widget.existing != null) ...[
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: _delete,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.danger,
                  side: const BorderSide(color: AppColors.danger),
                ),
                child: const Text('Delete Parcel'),
              ),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
