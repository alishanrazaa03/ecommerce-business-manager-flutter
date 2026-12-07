// Orders: searchable list + add/edit form. Product cost is snapshotted
// into the order at save time so later product price changes never rewrite
// old orders.
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

class OrdersScreen extends StatefulWidget {
  final AppStore store;
  const OrdersScreen({super.key, required this.store});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  String _query = '';
  String _statusFilter = 'All';

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        var list = store.orders.toList()
          ..sort((a, b) => b.bookingDate.compareTo(a.bookingDate));
        if (_statusFilter != 'All') {
          list = list.where((o) => o.status == _statusFilter).toList();
        }
        if (_query.isNotEmpty) {
          final q = _query.toLowerCase();
          list = list
              .where(
                (o) =>
                    o.orderId.toLowerCase().contains(q) ||
                    o.customerName.toLowerCase().contains(q) ||
                    o.trackingNumber.toLowerCase().contains(q) ||
                    o.customerPhone.contains(q),
              )
              .toList();
        }
        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _openForm(context, null),
            icon: const Icon(Icons.add),
            label: const Text('Add Order'),
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Search order ID, customer, tracking…',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children:
                        [
                              'All',
                              'booked',
                              'in_transit',
                              'delivered',
                              'returned',
                              'cancelled',
                            ]
                            .map(
                              (s) => Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  label: Text(
                                    s == 'All' ? 'All' : statusLabels[s] ?? s,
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
                        icon: Icons.receipt_long,
                        title: 'No orders yet',
                        message: store.orders.isEmpty
                            ? 'Add your first order — customer, product, COD and courier — and it will show up here.'
                            : 'No orders match this search or filter.',
                        buttonLabel: store.orders.isEmpty
                            ? 'Add your first order'
                            : null,
                        onButton: store.orders.isEmpty
                            ? () => _openForm(context, null)
                            : null,
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                        itemCount: list.length,
                        itemBuilder: (context, i) {
                          final o = list[i];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: const Color(0xFFE8F0FE),
                                child: Text(
                                  o.customerName.isEmpty
                                      ? '?'
                                      : o.customerName[0].toUpperCase(),
                                  style: const TextStyle(
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              title: Text(
                                '${o.orderId} — ${o.customerName}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.cardText,
                                ),
                              ),
                              subtitle: Text(
                                '${o.productName} × ${o.quantity} • ${o.courier} • ${o.bookingDate}',
                                style: const TextStyle(
                                  color: AppColors.cardMuted,
                                ),
                              ),
                              trailing: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    money(o.codAmount, store.settings.currency),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.cardText,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  statusChip(o.status),
                                ],
                              ),
                              onTap: () => _openForm(context, o),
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

  Future<void> _openForm(BuildContext context, Order? existing) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            OrderFormScreen(store: widget.store, existing: existing),
      ),
    );
  }
}

class OrderFormScreen extends StatefulWidget {
  final AppStore store;
  final Order? existing;
  const OrderFormScreen({super.key, required this.store, this.existing});

  @override
  State<OrderFormScreen> createState() => _OrderFormScreenState();
}

class _OrderFormScreenState extends State<OrderFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _orderId;
  late final TextEditingController _customer;
  late final TextEditingController _phone;
  late final TextEditingController _city;
  late final TextEditingController _qty;
  late final TextEditingController _price;
  late final TextEditingController _cod;
  late final TextEditingController _tracking;
  late final TextEditingController _date;
  late final TextEditingController _deliveryCharges;
  late final TextEditingController _tax;
  String _productId = '';
  String _courier = 'TCS';
  String _status = 'booked';
  String _paymentStatus = 'pending';

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final store = widget.store;
    _orderId = TextEditingController(text: e?.orderId ?? store.nextOrderId());
    _customer = TextEditingController(text: e?.customerName ?? '');
    _phone = TextEditingController(text: e?.customerPhone ?? '');
    _city = TextEditingController(text: e?.city ?? '');
    _qty = TextEditingController(text: '${e?.quantity ?? 1}');
    _price = TextEditingController(
      text: e == null ? '' : e.sellingPrice.toStringAsFixed(0),
    );
    _cod = TextEditingController(
      text: e == null ? '' : e.codAmount.toStringAsFixed(0),
    );
    _tracking = TextEditingController(text: e?.trackingNumber ?? '');
    _date = TextEditingController(
      text: e?.bookingDate ?? dateKey(DateTime.now()),
    );
    _deliveryCharges = TextEditingController(
      text: e == null ? '0' : e.deliveryCharges.toStringAsFixed(0),
    );
    _tax = TextEditingController(
      text: e == null ? '0' : e.tax.toStringAsFixed(0),
    );
    _productId = e?.productId ?? '';
    _courier = e?.courier ?? 'TCS';
    _status = e?.status ?? 'booked';
    _paymentStatus = e?.paymentStatus ?? 'pending';
    if (store.products.isNotEmpty && _productId.isEmpty) {
      _productId = store.products.first.id;
      _applyProductDefaults();
    } else if (_productId.isNotEmpty) {
      _applyProductDefaults(keepPrice: true);
    }
  }

  Product? get _selectedProduct {
    try {
      return widget.store.products.firstWhere((p) => p.id == _productId);
    } catch (_) {
      return null;
    }
  }

  void _applyProductDefaults({bool keepPrice = false}) {
    final p = _selectedProduct;
    if (p == null) return;
    if (!keepPrice) {
      _price.text = p.sellingPrice.toStringAsFixed(0);
      _cod.text = p.sellingPrice.toStringAsFixed(0);
    }
  }

  @override
  void dispose() {
    for (final c in [
      _orderId,
      _customer,
      _phone,
      _city,
      _qty,
      _price,
      _cod,
      _tracking,
      _date,
      _deliveryCharges,
      _tax,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final p = _selectedProduct;
    final store = widget.store;
    final order = Order(
      id: widget.existing?.id ?? uid(),
      orderId: _orderId.text.trim(),
      customerName: _customer.text.trim(),
      customerPhone: _phone.text.trim(),
      city: _city.text.trim(),
      productId: _productId,
      productName: p?.name ?? '',
      quantity: int.tryParse(_qty.text) ?? 1,
      sellingPrice: double.tryParse(_price.text) ?? 0,
      codAmount: double.tryParse(_cod.text) ?? 0,
      // Cost snapshot: taken from the product NOW, stored on the order.
      productCost: p?.totalCost ?? 0,
      packingCost: p?.packingCost ?? store.settings.defaultPackingCost,
      courier: _courier,
      trackingNumber: _tracking.text.trim(),
      status: _status,
      paymentStatus: _paymentStatus,
      bookingDate: _date.text,
      deliveryCharges: double.tryParse(_deliveryCharges.text) ?? 0,
      tax: double.tryParse(_tax.text) ?? 0,
    );
    await store.saveOrder(order);
    if (!mounted) return;
    showSnack(
      context,
      widget.existing == null ? 'Order saved' : 'Order updated',
    );
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final ok = await confirmDialog(
      context,
      'Delete order',
      'Delete order ${_orderId.text}? This cannot be undone.',
    );
    if (!ok) return;
    await widget.store.deleteOrder(widget.existing!.id);
    if (!mounted) return;
    showSnack(context, 'Order deleted');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'Add Order' : 'Edit Order'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            AppTextField(
              controller: _orderId,
              label: 'Order ID',
              validator: (v) => requiredValidator(v, 'Order ID'),
            ),
            AppTextField(
              controller: _customer,
              label: 'Customer Name',
              validator: (v) => requiredValidator(v, 'Customer name'),
            ),
            AppTextField(
              controller: _phone,
              label: 'Customer Phone',
              keyboardType: TextInputType.phone,
            ),
            AppTextField(
              controller: _city,
              label: 'City',
              validator: (v) => requiredValidator(v, 'City'),
            ),
            DropdownButtonFormField<String>(
              initialValue: _productId.isEmpty ? null : _productId,
              decoration: const InputDecoration(labelText: 'Product'),
              items: store.products
                  .map(
                    (p) => DropdownMenuItem(
                      value: p.id,
                      child: Text(
                        '${p.name} — ${money(p.sellingPrice, store.settings.currency)}',
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (v) {
                if (v == null) return;
                setState(() => _productId = v);
                _applyProductDefaults();
              },
              validator: (v) => v == null
                  ? 'Please select a product (add one in Products first)'
                  : null,
            ),
            const SizedBox(height: 12),
            if (store.products.isEmpty)
              Card(
                color: const Color(0xFFFFF4E5),
                child: ListTile(
                  leading: const Icon(Icons.info, color: AppColors.warning),
                  title: const Text(
                    'No products yet. Add a product in the Products tab first, then come back here.',
                    style: TextStyle(fontSize: 13, color: AppColors.cardText),
                  ),
                ),
              ),
            AppTextField(
              controller: _qty,
              label: 'Quantity',
              keyboardType: TextInputType.number,
              validator: (v) => numberValidator(v, 'Quantity'),
            ),
            AppTextField(
              controller: _price,
              label: 'Selling Price (PKR)',
              keyboardType: TextInputType.number,
              validator: (v) => numberValidator(v, 'Selling price'),
            ),
            AppTextField(
              controller: _cod,
              label: 'COD Amount (PKR)',
              keyboardType: TextInputType.number,
              validator: (v) => numberValidator(v, 'COD amount'),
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
            AppTextField(controller: _tracking, label: 'Tracking Number'),
            DropdownButtonFormField<String>(
              initialValue: _status,
              decoration: const InputDecoration(labelText: 'Order Status'),
              items:
                  ['booked', 'in_transit', 'delivered', 'returned', 'cancelled']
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
            DateField(controller: _date, label: 'Booking Date'),
            AppTextField(
              controller: _deliveryCharges,
              label: 'Delivery Charges (PKR)',
              keyboardType: TextInputType.number,
              validator: (v) => numberValidator(v, 'Delivery charges'),
            ),
            AppTextField(
              controller: _tax,
              label: 'Tax (PKR)',
              keyboardType: TextInputType.number,
              validator: (v) => numberValidator(v, 'Tax'),
            ),
            if (_selectedProduct != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Cost snapshot (saved with this order)',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.cardText,
                        ),
                      ),
                      const SizedBox(height: 6),
                      MoneyRow(
                        'Product cost (each)',
                        _selectedProduct!.totalCost,
                      ),
                      MoneyRow(
                        'Packing cost (each)',
                        _selectedProduct!.packingCost,
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _save, child: const Text('Save Order')),
            if (widget.existing != null) ...[
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: _delete,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.danger,
                  side: const BorderSide(color: AppColors.danger),
                ),
                child: const Text('Delete Order'),
              ),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
