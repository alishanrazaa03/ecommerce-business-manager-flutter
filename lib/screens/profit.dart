// Profit: calculator (mockup style), per-order profit list, per-product
// and per-courier summaries, and ad-expense entry.
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'products.dart';

class ProfitScreen extends StatefulWidget {
  final AppStore store;
  const ProfitScreen({super.key, required this.store});

  @override
  State<ProfitScreen> createState() => _ProfitScreenState();
}

class _ProfitScreenState extends State<ProfitScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final _productCost = TextEditingController(text: '0');
  final _courierCharges = TextEditingController(text: '0');
  final _returnCharges = TextEditingController(text: '0');
  final _adExpenses = TextEditingController(text: '0');
  final _otherExpenses = TextEditingController(text: '0');
  final _tax = TextEditingController(text: '0');
  final _sellingPrice = TextEditingController(text: '0');
  double? _calcResult;
  double? _calcMargin;
  String _summaryMode = 'Product-wise';

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    for (final c in [
      _productCost,
      _courierCharges,
      _returnCharges,
      _adExpenses,
      _otherExpenses,
      _tax,
      _sellingPrice,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _calculate() {
    final price = double.tryParse(_sellingPrice.text) ?? 0;
    final cost =
        (double.tryParse(_productCost.text) ?? 0) +
        (double.tryParse(_courierCharges.text) ?? 0) +
        (double.tryParse(_returnCharges.text) ?? 0) +
        (double.tryParse(_adExpenses.text) ?? 0) +
        (double.tryParse(_otherExpenses.text) ?? 0) +
        (double.tryParse(_tax.text) ?? 0);
    setState(() {
      _calcResult = price - cost;
      _calcMargin = price > 0 ? ((price - cost) / price) * 100 : 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final orders =
            store.filteredOrders
                .where((o) => o.status == 'delivered' || o.status == 'returned')
                .toList()
              ..sort((a, b) => b.bookingDate.compareTo(a.bookingDate));
        final delivered = orders.where((o) => o.status == 'delivered').toList();
        final returned = orders.where((o) => o.status == 'returned').toList();
        final totalProfit = orders.fold<double>(0, (a, o) => a + o.profit);
        final adSpend = store.filteredExpenses.fold<double>(
          0,
          (a, e) => a + e.amount,
        );
        return Column(
          children: [
            TabBar(
              controller: _tabs,
              labelColor: AppColors.primary,
              unselectedLabelColor:
                  Theme.of(context).brightness == Brightness.dark
                  ? Colors.white70
                  : AppColors.cardMuted,
              indicatorColor: AppColors.primary,
              tabs: const [
                Tab(text: 'Calculator'),
                Tab(text: 'Per-Order Profit'),
                Tab(text: 'Summaries'),
              ],
            ),
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: [
                  _calculatorTab(store),
                  _perOrderTab(
                    store,
                    orders,
                    delivered,
                    returned,
                    totalProfit,
                    adSpend,
                  ),
                  _summariesTab(store),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _calculatorTab(AppStore store) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Profit Calculator',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppColors.cardText,
                  ),
                ),
                const SizedBox(height: 12),
                AppTextField(
                  controller: _sellingPrice,
                  label: 'Selling Price / COD (PKR)',
                  keyboardType: TextInputType.number,
                ),
                AppTextField(
                  controller: _productCost,
                  label: 'Product Cost (PKR)',
                  keyboardType: TextInputType.number,
                ),
                AppTextField(
                  controller: _courierCharges,
                  label: 'Courier Charges (PKR)',
                  keyboardType: TextInputType.number,
                ),
                AppTextField(
                  controller: _returnCharges,
                  label: 'Return Charges (PKR)',
                  keyboardType: TextInputType.number,
                ),
                AppTextField(
                  controller: _adExpenses,
                  label: 'Ad Expenses (PKR)',
                  keyboardType: TextInputType.number,
                ),
                AppTextField(
                  controller: _tax,
                  label: 'Tax (PKR)',
                  keyboardType: TextInputType.number,
                ),
                AppTextField(
                  controller: _otherExpenses,
                  label: 'Other Expenses (PKR)',
                  keyboardType: TextInputType.number,
                ),
                ElevatedButton(
                  onPressed: _calculate,
                  child: const Text('Calculate Profit'),
                ),
                if (_calcResult != null) ...[
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE3F5E9),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.trending_up, color: AppColors.success),
                            SizedBox(width: 6),
                            Text(
                              'Net Profit',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: AppColors.cardText,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          money(_calcResult!),
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            color: _calcResult! >= 0
                                ? AppColors.success
                                : AppColors.danger,
                          ),
                        ),
                        Text(
                          'Profit Margin: ${_calcMargin!.toStringAsFixed(1)}%',
                          style: const TextStyle(color: AppColors.cardMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SectionTitle('Products'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ElevatedButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ProductFormScreen(store: store),
                    ),
                  ),
                  icon: const Icon(Icons.add),
                  label: const Text('Add Product'),
                ),
                if (store.products.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: Text(
                      'No products added yet.',
                      style: TextStyle(color: AppColors.cardMuted),
                    ),
                  )
                else
                  for (final product in store.products)
                    ListTile(
                      dense: true,
                      leading: const Icon(
                        Icons.inventory_2,
                        color: AppColors.primary,
                      ),
                      title: Text(
                        product.name,
                        style: const TextStyle(color: AppColors.cardText),
                      ),
                      subtitle: Text(
                        'Cost ${money(product.totalCost)} • Price ${money(product.sellingPrice)}',
                        style: const TextStyle(color: AppColors.cardMuted),
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.edit, color: AppColors.primary),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ProductFormScreen(
                              store: store,
                              existing: product,
                            ),
                          ),
                        ),
                      ),
                    ),
              ],
            ),
          ),
        ),
        const SectionTitle('Add Ad Expense'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: _AdExpenseForm(store: store),
          ),
        ),
      ],
    );
  }

  Widget _perOrderTab(
    AppStore store,
    List<Order> orders,
    List<Order> delivered,
    List<Order> returned,
    double totalProfit,
    double adSpend,
  ) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: StatCard(
                label: 'Delivered Orders',
                value: '${delivered.length}',
                icon: Icons.check_circle,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: StatCard(
                label: 'Returned Orders',
                value: '${returned.length}',
                icon: Icons.undo,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                MoneyRow(
                  'Total profit (delivered + returned)',
                  totalProfit,
                  bold: true,
                  valueColor: totalProfit >= 0
                      ? AppColors.success
                      : AppColors.danger,
                ),
                MoneyRow('Total ad spend', adSpend),
                MoneyRow(
                  'Ad cost per delivered order',
                  delivered.isEmpty ? 0 : adSpend / delivered.length,
                ),
                MoneyRow(
                  'Net profit after ads',
                  totalProfit - adSpend,
                  bold: true,
                ),
              ],
            ),
          ),
        ),
        const SectionTitle('Per-Order Profit'),
        if (orders.isEmpty)
          const EmptyState(
            icon: Icons.calculate,
            title: 'No delivered or returned orders yet',
            message: 'Once orders are marked Delivered or Returned, their profit or loss will show up here.',
          )
        else
          for (final o in orders)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: Icon(
                  o.status == 'delivered'
                      ? Icons.trending_up
                      : Icons.trending_down,
                  color: o.status == 'delivered'
                      ? AppColors.success
                      : AppColors.danger,
                ),
                title: Text(
                  '${o.orderId} — ${o.customerName}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.cardText,
                  ),
                ),
                subtitle: Text(
                  '${o.productName} × ${o.quantity} • COD ${money(o.codAmount)} • ${statusLabels[o.status]}',
                  style: const TextStyle(color: AppColors.cardMuted),
                ),
                trailing: Text(
                  o.status == 'delivered'
                      ? money(o.profit)
                      : 'LOSS ${money(o.returnedLoss)}',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: o.status == 'delivered'
                        ? AppColors.success
                        : AppColors.danger,
                  ),
                ),
              ),
            ),
      ],
    );
  }

  Widget _summariesTab(AppStore store) {
    // Per-product profit
    final byProduct = <String, double>{};
    final byProductCount = <String, int>{};
    for (final o in store.filteredOrders) {
      if (o.status != 'delivered' && o.status != 'returned') continue;
      final key = o.productName.isEmpty ? 'Unknown' : o.productName;
      byProduct[key] = (byProduct[key] ?? 0) + o.profit;
      byProductCount[key] = (byProductCount[key] ?? 0) + 1;
    }
    final byCourier = <String, double>{};
    for (final o in store.filteredOrders) {
      if (o.status != 'delivered' && o.status != 'returned') continue;
      byCourier[o.courier] = (byCourier[o.courier] ?? 0) + o.profit;
    }
    final showProduct = _summaryMode == 'Product-wise';
    final entries = showProduct
        ? byProduct.entries.toList()
        : byCourier.entries.toList();
    entries.sort((a, b) => b.value.compareTo(a.value));
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'Product-wise', label: Text('Product-wise')),
            ButtonSegment(value: 'Courier-wise', label: Text('Courier-wise')),
          ],
          selected: {_summaryMode},
          onSelectionChanged: (s) => setState(() => _summaryMode = s.first),
        ),
        const SizedBox(height: 12),
        if (entries.isEmpty)
          const EmptyState(
            icon: Icons.bar_chart,
            title: 'No profit data yet',
            message: 'Add delivered or returned orders and the profit summary will appear here.',
          )
        else
          for (final e in entries)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(Icons.pie_chart, color: AppColors.primary),
                title: Text(
                  e.key,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.cardText,
                  ),
                ),
                subtitle: showProduct
                    ? Text(
                        '${byProductCount[e.key] ?? 0} order(s)',
                        style: const TextStyle(color: AppColors.cardMuted),
                      )
                    : null,
                trailing: Text(
                  money(e.value),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: e.value >= 0 ? AppColors.success : AppColors.danger,
                  ),
                ),
              ),
            ),
      ],
    );
  }
}

class _AdExpenseForm extends StatefulWidget {
  final AppStore store;
  const _AdExpenseForm({required this.store});

  @override
  State<_AdExpenseForm> createState() => _AdExpenseFormState();
}

class _AdExpenseFormState extends State<_AdExpenseForm> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _date = TextEditingController(text: dateKey(DateTime.now()));
  String _type = 'Meta';
  String? _editingId;

  @override
  void dispose() {
    _amount.dispose();
    _date.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        children: [
          DropdownButtonFormField<String>(
            initialValue: _type,
            decoration: const InputDecoration(labelText: 'Ad Platform'),
            items: const [
              'Meta',
              'Instagram',
              'TikTok',
              'Google',
              'Influencer',
              'Other',
            ].map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
            onChanged: (v) => setState(() => _type = v ?? 'Meta'),
          ),
          const SizedBox(height: 12),
          DateField(controller: _date, label: 'Date'),
          AppTextField(
            controller: _amount,
            label: 'Amount (PKR)',
            keyboardType: TextInputType.number,
            validator: (v) => numberValidator(v, 'Amount'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (!_formKey.currentState!.validate()) return;
              await widget.store.saveExpense(
                Expense(
                  id: _editingId ?? uid(),
                  date: _date.text,
                  type: _type,
                  amount: double.tryParse(_amount.text) ?? 0,
                ),
              );
              _amount.clear();
              setState(() => _editingId = null);
              if (context.mounted) showSnack(context, 'Ad expense saved');
            },
            child: Text(
              _editingId == null ? 'Save Ad Expense' : 'Update Ad Expense',
            ),
          ),
          const SizedBox(height: 12),
          ...widget.store.expenses.reversed
              .take(5)
              .map(
                (e) => ListTile(
                  dense: true,
                  leading: const Icon(Icons.campaign, color: AppColors.primary),
                  title: Text(
                    '${e.type} — ${money(e.amount)}',
                    style: const TextStyle(color: AppColors.cardText),
                  ),
                  subtitle: Text(
                    e.date,
                    style: const TextStyle(color: AppColors.cardMuted),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit, color: AppColors.primary),
                        onPressed: () => setState(() {
                          _editingId = e.id;
                          _type = e.type;
                          _date.text = e.date;
                          _amount.text = e.amount.toStringAsFixed(0);
                        }),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete, color: AppColors.danger),
                        onPressed: () async {
                          await widget.store.deleteExpense(e.id);
                        },
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
