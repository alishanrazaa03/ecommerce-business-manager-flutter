// Detail opened by tapping any Dashboard block. Uses the Dashboard date and
// courier filters, so All shows every courier and a selected courier shows
// only that courier's parcels/payment rows.
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'products.dart';

class DashboardDetailScreen extends StatelessWidget {
  final AppStore store;
  final String title;
  final String mode;
  const DashboardDetailScreen({
    super.key,
    required this.store,
    required this.title,
    required this.mode,
  });

  List<Parcel> _parcels() {
    final all = store.filteredParcels.toList()
      ..sort((a, b) => b.bookingDate.compareTo(a.bookingDate));
    return switch (mode) {
      'delivered' => all.where((p) => p.status == 'delivered').toList(),
      'returned' =>
        all
            .where(
              (p) => p.status == 'returned' || p.status == 'return_in_transit',
            )
            .toList(),
      'pending' => all.where((p) => p.status == 'booked').toList(),
      'in_transit' => all.where((p) => p.status == 'in_transit').toList(),
      'total_cod' => all,
      'payment_received' =>
        all
            .where(
              (p) =>
                  (p.status == 'delivered' &&
                      (p.paymentStatus == 'settled' ||
                          p.settlementAmount > 0)) ||
                  p.status == 'returned',
            )
            .toList(),
      'payment_remaining' =>
        all
            .where(
              (p) => p.status == 'delivered' && p.paymentStatus != 'settled',
            )
            .toList(),
      'courier_charges' => all.where((p) => p.deliveryCharges > 0).toList(),
      'return_charges' => all.where((p) => p.returnCharges > 0).toList(),
      'net_profit' =>
        all
            .where((p) => p.status == 'delivered' || p.status == 'returned')
            .toList(),
      _ => all,
    };
  }

  double _sum(List<Parcel> ps, double Function(Parcel) f) =>
      ps.fold(0, (a, p) => a + f(p));

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final currency = store.settings.currency;
        final parcels = _parcels();
        final orders = store.filteredOrders
            .where((o) => o.status == 'delivered')
            .toList();
        final expenses = store.filteredExpenses.toList()
          ..sort((a, b) => b.date.compareTo(a.date));
        final stats = store.stats;
        return Scaffold(
          appBar: AppBar(title: Text(title)),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                '${store.dateFilterLabel} • Courier: ${store.courierFilter}',
                style: const TextStyle(color: AppColors.cardMuted),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      if (mode == 'product_cost') ...[
                        MoneyRow('Delivered orders', orders.length.toDouble()),
                        MoneyRow(
                          'Product + packing cost',
                          stats.productCost,
                          bold: true,
                        ),
                      ] else if (mode == 'ad_expenses') ...[
                        MoneyRow('Expense records', expenses.length.toDouble()),
                        MoneyRow(
                          'Total ad expenses',
                          stats.adExpenses,
                          bold: true,
                        ),
                      ] else ...[
                        MoneyRow('Parcels', parcels.length.toDouble()),
                        MoneyRow(
                          'Total COD',
                          _sum(parcels, (p) => p.codAmount),
                        ),
                        MoneyRow(
                          'Delivery charges',
                          -_sum(parcels, (p) => p.deliveryCharges),
                        ),
                        MoneyRow(
                          'Return charges',
                          -_sum(parcels, (p) => p.returnCharges),
                        ),
                        MoneyRow('Tax', -_sum(parcels, (p) => p.tax)),
                        MoneyRow(
                          'Net payable',
                          _sum(
                            parcels,
                            (p) =>
                                (p.status == 'delivered' ? p.codAmount : 0) -
                                p.deliveryCharges -
                                p.returnCharges -
                                p.tax,
                          ),
                          bold: true,
                        ),
                        MoneyRow(
                          'Settlement received',
                          _sum(parcels, store.parcelNetReceived),
                        ),
                      ],
                      if (mode == 'net_profit') ...[
                        const Divider(),
                        MoneyRow('Gross profit', stats.grossProfit),
                        MoneyRow('Product cost', -stats.productCost),
                        MoneyRow('Ad expenses', -stats.adExpenses),
                        MoneyRow('Net profit', stats.netProfit, bold: true),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () =>
                    saveTextFile('ecom-audit-parcels.csv', store.parcelsCsv()),
                icon: const Icon(Icons.table_view),
                label: const Text('Download Excel Sheet (CSV)'),
              ),
              if (mode == 'payment_received' ||
                  mode == 'payment_remaining') ...[
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: () => mode == 'payment_received'
                      ? _addManualPayment(context)
                      : _removePending(context),
                  icon: Icon(
                    mode == 'payment_received' ? Icons.add : Icons.remove,
                  ),
                  label: Text(
                    mode == 'payment_received'
                        ? 'Add Manual Payment Received'
                        : 'Edit Pending Amount',
                  ),
                ),
              ],
              if (mode == 'ad_expenses' || mode == 'product_cost') ...[
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: () => mode == 'ad_expenses'
                      ? _addExpense(context)
                      : Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => Scaffold(
                              appBar: AppBar(title: const Text('Products')),
                              body: ProductsScreen(store: store),
                            ),
                          ),
                        ),
                  icon: const Icon(Icons.add),
                  label: Text(
                    mode == 'ad_expenses'
                        ? 'Add Ad Expense'
                        : 'Add Product / Product Cost',
                  ),
                ),
              ],
              if (mode == 'payment_received') ...[
                const SectionTitle('Manual Payments Received'),
                for (final payment in store.payments.where(
                  (p) => p.note == 'Manual received',
                ))
                  Card(
                    child: ListTile(
                      title: Text(
                        '${payment.courier} — ${money(payment.amount, currency)}',
                      ),
                      subtitle: Text(payment.date),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.edit),
                            onPressed: () =>
                                _editManualPayment(context, payment),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.delete,
                              color: AppColors.danger,
                            ),
                            onPressed: () => store.deletePayment(payment.id),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
              if (mode == 'payment_remaining') ...[
                const SectionTitle('Pending Amount Edits'),
                for (final adjustment in store.adjustments)
                  Card(
                    child: ListTile(
                      title: Text(
                        '${adjustment.courier} — ${money(adjustment.amount, currency)}',
                      ),
                      subtitle: Text(
                        '${adjustment.date} • ${adjustment.reason}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.edit),
                            onPressed: () =>
                                _editAdjustment(context, adjustment),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.delete,
                              color: AppColors.danger,
                            ),
                            onPressed: () =>
                                store.deleteAdjustment(adjustment.id),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 14),
              if (mode == 'product_cost') ...[
                ElevatedButton.icon(
                  onPressed: () => _addManualProductCost(context),
                  icon: const Icon(Icons.add),
                  label: const Text('Add Manual Product + Packaging Cost'),
                ),
                const SectionTitle('Added Products'),
                if (store.products.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('No products added yet.'),
                    ),
                  )
                else
                  for (final product in store.products)
                    Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        title: Text(product.name),
                        subtitle: Text(
                          'SKU: ${product.sku} • Cost: ${money(product.totalCost, currency)} • Prices: ${product.allSellingPrices.map((e) => money(e, currency)).join(', ')}',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.edit),
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => Scaffold(
                                    appBar: AppBar(
                                      title: const Text('Edit Product'),
                                    ),
                                    body: ProductFormScreen(
                                      store: store,
                                      existing: product,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.delete,
                                color: AppColors.danger,
                              ),
                              onPressed: () => store.deleteProduct(product.id),
                            ),
                          ],
                        ),
                      ),
                    ),
                const SectionTitle('Delivered Parcel Product Cost'),
                for (final parcel in store.filteredParcels.where(
                  (p) => p.status == 'delivered',
                ))
                  Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      title: Text(
                        parcel.productName.isEmpty
                            ? 'Product not matched'
                            : '${parcel.productName} × ${parcel.productQuantity}',
                      ),
                      subtitle: Text(
                        '${parcel.courier} • ${parcel.cn} • COD ${money(parcel.codAmount, currency)}',
                      ),
                      trailing: Text(
                        money(
                          (parcel.productCost + parcel.packingCost) *
                              parcel.productQuantity,
                          currency,
                        ),
                      ),
                    ),
                  ),
                const SectionTitle('Delivered Orders'),
                if (orders.isEmpty)
                  const EmptyState(
                    icon: Icons.shopping_bag,
                    title: 'No delivered orders',
                    message: 'No product cost in the selected period.',
                  )
                else
                  for (final o in orders)
                    Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        title: Text(
                          o.customerName.isEmpty ? o.orderId : o.customerName,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.cardText,
                          ),
                        ),
                        subtitle: Text(
                          '${o.productName} × ${o.quantity}\nBooked with ${o.courier} • ${o.trackingNumber}\nProduct: ${money(o.productCost * o.quantity, currency)} • Packing: ${money(o.packingCost * o.quantity, currency)}',
                          style: const TextStyle(color: AppColors.cardMuted),
                        ),
                        trailing: Text(
                          money(
                            (o.productCost + o.packingCost) * o.quantity,
                            currency,
                          ),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: AppColors.cardText,
                          ),
                        ),
                      ),
                    ),
              ] else if (mode == 'ad_expenses')
                if (expenses.isEmpty)
                  const EmptyState(
                    icon: Icons.campaign,
                    title: 'No ad expenses',
                    message: 'No ad expense in the selected period.',
                  )
                else
                  for (final e in expenses)
                    Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        title: Text(
                          e.type,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.cardText,
                          ),
                        ),
                        subtitle: Text(
                          '${e.date}${e.note.isEmpty ? '' : ' • ${e.note}'}',
                          style: const TextStyle(color: AppColors.cardMuted),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(money(e.amount, currency)),
                            IconButton(
                              icon: const Icon(Icons.edit),
                              onPressed: () => _editExpense(context, e),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.delete,
                                color: AppColors.danger,
                              ),
                              onPressed: () => store.deleteExpense(e.id),
                            ),
                          ],
                        ),
                      ),
                    )
              else if (parcels.isEmpty)
                const EmptyState(
                  icon: Icons.local_shipping,
                  title: 'No parcels',
                  message: 'No parcel matches this section and filters.',
                )
              else
                for (final p in parcels) _parcelCard(p, currency),
            ],
          ),
        );
      },
    );
  }

  Future<void> _addManualProductCost(BuildContext context) async {
    final name = TextEditingController();
    final sku = TextEditingController();
    final cost = TextEditingController();
    final packing = TextEditingController();
    final price = TextEditingController();
    final altPrices = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Manual Product Cost'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Product name'),
              ),
              TextField(
                controller: sku,
                decoration: const InputDecoration(labelText: 'Shopify SKU'),
              ),
              TextField(
                controller: cost,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Product cost (PKR)',
                ),
              ),
              TextField(
                controller: packing,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Packaging cost (PKR)',
                ),
              ),
              TextField(
                controller: price,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Selling price / COD (PKR)',
                ),
              ),
              TextField(
                controller: altPrices,
                decoration: const InputDecoration(
                  labelText: 'Other COD amounts (comma separated)',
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
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    await store.saveProduct(
      Product(
        id: uid(),
        name: name.text.trim(),
        sku: sku.text.trim(),
        purchaseCost: double.tryParse(cost.text) ?? 0,
        packingCost: double.tryParse(packing.text) ?? 0,
        sellingPrice: double.tryParse(price.text) ?? 0,
        alternateSellingPrices: altPrices.text.trim(),
      ),
    );
  }

  Future<void> _editExpense(BuildContext context, Expense expense) async {
    final amount = TextEditingController(
      text: expense.amount.toStringAsFixed(0),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Ad Expense'),
        content: TextField(
          controller: amount,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Amount (PKR)'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    expense.amount = double.tryParse(amount.text) ?? expense.amount;
    await store.saveExpense(expense);
  }

  Future<void> _editManualPayment(BuildContext context, Payment payment) async {
    final amount = TextEditingController(
      text: payment.amount.toStringAsFixed(0),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Manual Payment Received'),
        content: TextField(
          controller: amount,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Amount (PKR)'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    payment.amount = double.tryParse(amount.text) ?? payment.amount;
    await store.savePayment(payment);
  }

  Future<void> _editAdjustment(
    BuildContext context,
    Adjustment adjustment,
  ) async {
    final amount = TextEditingController(
      text: adjustment.amount.toStringAsFixed(0),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Pending Removal'),
        content: TextField(
          controller: amount,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Amount (PKR)'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    adjustment.amount = double.tryParse(amount.text) ?? adjustment.amount;
    await store.saveAdjustment(adjustment);
  }

  Future<void> _addManualPayment(BuildContext context) async {
    final amount = TextEditingController();
    var courier = store.courierFilter == 'All' ? 'TCS' : store.courierFilter;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Add Manual Payment Received'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: courier,
                decoration: const InputDecoration(labelText: 'Courier'),
                items: couriers
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: (v) => setState(() => courier = v ?? 'TCS'),
              ),
              TextField(
                controller: amount,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Amount received in account (PKR)',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final value = double.tryParse(amount.text) ?? 0;
    if (value <= 0) return;
    await store.savePayment(
      Payment(
        id: uid(),
        courier: courier,
        amount: value,
        note: 'Manual received',
      ),
    );
    if (context.mounted) showSnack(context, 'Manual payment received added');
  }

  Future<void> _removePending(BuildContext context) async {
    final amount = TextEditingController();
    final reason = TextEditingController(text: 'Pending amount edit');
    var courier = store.courierFilter == 'All' ? 'TCS' : store.courierFilter;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Edit Pending Amount'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: courier,
                decoration: const InputDecoration(labelText: 'Courier'),
                items: couriers
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: (v) => setState(() => courier = v ?? 'TCS'),
              ),
              TextField(
                controller: amount,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Correct pending amount (PKR)',
                ),
              ),
              TextField(
                controller: reason,
                decoration: const InputDecoration(labelText: 'Reason'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Remove'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final desired = double.tryParse(amount.text) ?? 0;
    final value = store.stats.codPending - desired;
    await store.saveAdjustment(
      Adjustment(
        id: uid(),
        courier: courier,
        amount: value,
        reason: reason.text.trim().isEmpty
            ? 'Manual pending removal'
            : reason.text.trim(),
      ),
    );
    if (context.mounted) showSnack(context, 'Pending amount removed');
  }

  Widget _parcelCard(Parcel p, String currency) {
    final linkedOrders = store.orders.where(
      (o) =>
          o.trackingNumber.trim().toLowerCase() == p.cn.trim().toLowerCase() &&
          o.trackingNumber.trim().isNotEmpty,
    );
    final linked = linkedOrders.isEmpty ? null : linkedOrders.first;
    final customerName = p.consignee.isNotEmpty
        ? p.consignee
        : (linked?.customerName ?? '');
    final orderNumber = p.orderRef.isNotEmpty
        ? p.orderRef
        : (linked?.orderId ?? '');
    final phone = p.phone.isNotEmpty ? p.phone : (linked?.customerPhone ?? '');
    final net =
        (p.status == 'delivered' ? p.codAmount : 0) -
        p.deliveryCharges -
        p.returnCharges -
        p.tax;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    customerName.isEmpty
                        ? 'Customer name not fetched'
                        : customerName,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.cardText,
                    ),
                  ),
                ),
                statusChip(p.status),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'CN: ${p.cn} • Order Number: ${orderNumber.isEmpty ? 'Not fetched' : orderNumber}',
              style: const TextStyle(color: AppColors.cardMuted),
            ),
            Text(
              'Booked with ${p.courier}',
              style: const TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (phone.isNotEmpty || p.city.isNotEmpty)
              Text(
                [if (phone.isNotEmpty) 'Phone: $phone', p.city].join(' • '),
                style: const TextStyle(color: AppColors.cardMuted),
              ),
            if (p.address.isNotEmpty)
              Text(
                p.address,
                style: const TextStyle(color: AppColors.cardMuted),
              ),
            Text(
              'Booked: ${p.bookingDate}'
              '${p.deliveryDate == null ? '' : ' • Delivered: ${p.deliveryDate}'}'
              '${p.returnDate == null ? '' : ' • Returned: ${p.returnDate}'}',
              style: const TextStyle(color: AppColors.cardMuted),
            ),
            if (p.rawStatus.isNotEmpty)
              Text(
                'Courier status: ${p.rawStatus}',
                style: const TextStyle(color: AppColors.cardMuted),
              ),
            const Divider(),
            MoneyRow('COD amount', p.codAmount),
            MoneyRow('Delivery charges', -p.deliveryCharges),
            MoneyRow('Return charges', -p.returnCharges),
            MoneyRow('Tax', -p.tax),
            MoneyRow('Amount pending / net payable', net, bold: true),
            MoneyRow('Amount received in account', store.parcelNetReceived(p)),
            Text(
              'Payment: ${p.paymentStatus}'
              '${p.settlementDate == null ? '' : ' • ${p.settlementDate}'}'
              '${p.settlementReference.isEmpty ? '' : ' • Ref: ${p.settlementReference}'}',
              style: const TextStyle(color: AppColors.cardMuted),
            ),
          ],
        ),
      ),
    );
  }
}

extension _AddExpense on DashboardDetailScreen {
  Future<void> _addExpense(BuildContext context) async {
    final amount = TextEditingController();
    final note = TextEditingController();
    var type = 'Meta';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Add Ad Expense'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: type,
                decoration: const InputDecoration(labelText: 'Platform'),
                items: const ['Meta', 'Instagram', 'TikTok', 'Google', 'Other']
                    .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                    .toList(),
                onChanged: (v) => setState(() => type = v ?? 'Meta'),
              ),
              TextField(
                controller: amount,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Amount'),
              ),
              TextField(
                controller: note,
                decoration: const InputDecoration(labelText: 'Note'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    final value = double.tryParse(amount.text.trim()) ?? 0;
    if (ok == true && value > 0) {
      await store.saveExpense(
        Expense(id: uid(), type: type, amount: value, note: note.text.trim()),
      );
    }
  }
}
