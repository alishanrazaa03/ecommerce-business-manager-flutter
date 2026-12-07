// Products: searchable list, add/edit form with live total-cost preview,
// and a detail view showing the preserved cost history.
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

class ProductsScreen extends StatefulWidget {
  final AppStore store;
  const ProductsScreen({super.key, required this.store});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        var list = store.products.toList()
          ..sort((a, b) => a.name.compareTo(b.name));
        if (_query.isNotEmpty) {
          final q = _query.toLowerCase();
          list = list
              .where(
                (p) =>
                    p.name.toLowerCase().contains(q) ||
                    p.sku.toLowerCase().contains(q),
              )
              .toList();
        }
        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _openForm(context, null),
            icon: const Icon(Icons.add),
            label: const Text('Add Product'),
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Search product name or SKU…',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: list.isEmpty
                    ? EmptyState(
                        icon: Icons.inventory_2,
                        title: 'No products yet',
                        message: store.products.isEmpty
                            ? 'Add your first product with its cost and selling price — orders will use this cost automatically.'
                            : 'No products match this search.',
                        buttonLabel: store.products.isEmpty
                            ? 'Add your first product'
                            : null,
                        onButton: store.products.isEmpty
                            ? () => _openForm(context, null)
                            : null,
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                        itemCount: list.length,
                        itemBuilder: (context, i) {
                          final p = list[i];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: const Color(0xFFE8F0FE),
                                child: Text(
                                  p.name.isEmpty
                                      ? '?'
                                      : p.name[0].toUpperCase(),
                                  style: const TextStyle(
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              title: Text(
                                p.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.cardText,
                                ),
                              ),
                              subtitle: Text(
                                'SKU: ${p.sku.isEmpty ? '—' : p.sku}\nCost: ${money(p.totalCost, store.settings.currency)}  •  Price: ${money(p.sellingPrice, store.settings.currency)}  •  Stock: ${p.stock}',
                                style: const TextStyle(
                                  color: AppColors.cardMuted,
                                ),
                              ),
                              isThreeLine: true,
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: const Icon(
                                      Icons.edit,
                                      color: AppColors.primary,
                                    ),
                                    onPressed: () => _openForm(context, p),
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.delete,
                                      color: AppColors.danger,
                                    ),
                                    onPressed: () => _delete(context, p),
                                  ),
                                ],
                              ),
                              onTap: () => _openDetail(context, p),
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

  Future<void> _openForm(BuildContext context, Product? existing) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            ProductFormScreen(store: widget.store, existing: existing),
      ),
    );
  }

  Future<void> _openDetail(BuildContext context, Product p) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProductDetailScreen(store: widget.store, product: p),
      ),
    );
  }

  Future<void> _delete(BuildContext context, Product p) async {
    final ok = await confirmDialog(
      context,
      'Delete product',
      'Delete "${p.name}"? Orders already saved keep their own cost snapshot, so old orders are not affected.',
    );
    if (!ok) return;
    await widget.store.deleteProduct(p.id);
    if (context.mounted) showSnack(context, 'Product deleted');
  }
}

class ProductFormScreen extends StatefulWidget {
  final AppStore store;
  final Product? existing;
  const ProductFormScreen({super.key, required this.store, this.existing});

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _sku;
  late final TextEditingController _purchase;
  late final TextEditingController _packing;
  late final TextEditingController _other;
  late final TextEditingController _price;
  late final TextEditingController _altPrices;
  late final TextEditingController _stock;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _name = TextEditingController(text: e?.name ?? '');
    _sku = TextEditingController(text: e?.sku ?? '');
    _purchase = TextEditingController(
      text: e == null ? '' : e.purchaseCost.toStringAsFixed(0),
    );
    _packing = TextEditingController(
      text: e == null
          ? widget.store.settings.defaultPackingCost.toStringAsFixed(0)
          : e.packingCost.toStringAsFixed(0),
    );
    _other = TextEditingController(
      text: e == null ? '0' : e.otherExpenses.toStringAsFixed(0),
    );
    _price = TextEditingController(
      text: e == null ? '' : e.sellingPrice.toStringAsFixed(0),
    );
    _altPrices = TextEditingController(text: e?.alternateSellingPrices ?? '');
    _stock = TextEditingController(text: '${e?.stock ?? 0}');
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _sku,
      _purchase,
      _packing,
      _other,
      _price,
      _altPrices,
      _stock,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  double get _totalCost =>
      (double.tryParse(_purchase.text) ?? 0) +
      (double.tryParse(_packing.text) ?? 0) +
      (double.tryParse(_other.text) ?? 0);

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final e = widget.existing;
    final oldTotal = e?.totalCost ?? -1;
    final p = Product(
      id: e?.id ?? uid(),
      name: _name.text.trim(),
      sku: _sku.text.trim(),
      purchaseCost: double.tryParse(_purchase.text) ?? 0,
      packingCost: double.tryParse(_packing.text) ?? 0,
      otherExpenses: double.tryParse(_other.text) ?? 0,
      sellingPrice: double.tryParse(_price.text) ?? 0,
      alternateSellingPrices: _altPrices.text.trim(),
      stock: int.tryParse(_stock.text) ?? 0,
      costHistory: e?.costHistory ?? [],
    );
    await widget.store.saveProduct(
      p,
      costChanged: e != null && (p.totalCost - oldTotal).abs() > 0.001,
    );
    if (!mounted) return;
    showSnack(context, e == null ? 'Product saved' : 'Product updated');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'Add Product' : 'Edit Product'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            AppTextField(
              controller: _name,
              label: 'Product Name',
              validator: (v) => requiredValidator(v, 'Product name'),
            ),
            AppTextField(controller: _sku, label: 'SKU'),
            AppTextField(
              controller: _purchase,
              label: 'Purchase / Manufacturing Cost (PKR)',
              keyboardType: TextInputType.number,
              validator: (v) => numberValidator(v, 'Purchase cost'),
            ),
            AppTextField(
              controller: _packing,
              label: 'Packaging Cost (PKR)',
              keyboardType: TextInputType.number,
              validator: (v) => numberValidator(v, 'Packing cost'),
            ),
            AppTextField(
              controller: _other,
              label: 'Other Expenses (PKR)',
              keyboardType: TextInputType.number,
            ),
            Card(
              color: const Color(0xFFE8F0FE),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Total Product Cost',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.cardText,
                      ),
                    ),
                    Text(
                      money(_totalCost),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            AppTextField(
              controller: _price,
              label: 'Selling Price (PKR)',
              keyboardType: TextInputType.number,
              validator: (v) => numberValidator(v, 'Selling price'),
            ),
            AppTextField(
              controller: _altPrices,
              label: 'Other Selling Prices / COD Amounts (comma separated)',
              keyboardType: TextInputType.text,
            ),
            AppTextField(
              controller: _stock,
              label: 'Stock Available',
              keyboardType: TextInputType.number,
              validator: (v) => numberValidator(v, 'Stock'),
            ),
            const SizedBox(height: 8),
            const Text(
              'Changing a product cost never changes old orders — each order keeps the cost from the day it was saved.',
              style: TextStyle(color: AppColors.cardMuted, fontSize: 13),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () {
                setState(() {});
                _save();
              },
              child: const Text('Save Product'),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class ProductDetailScreen extends StatelessWidget {
  final AppStore store;
  final Product product;
  const ProductDetailScreen({
    super.key,
    required this.store,
    required this.product,
  });

  @override
  Widget build(BuildContext context) {
    final ordersForProduct = store.orders
        .where((o) => o.productId == product.id)
        .toList();
    final deliveredProfit = ordersForProduct
        .where((o) => o.status == 'delivered')
        .fold<double>(0, (a, o) => a + o.profit);
    return Scaffold(
      appBar: AppBar(title: Text(product.name)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _kv('SKU', product.sku.isEmpty ? '—' : product.sku),
                  _kv('Purchase cost', money(product.purchaseCost)),
                  _kv('Packing cost', money(product.packingCost)),
                  _kv('Other expenses', money(product.otherExpenses)),
                  _kv('Total cost', money(product.totalCost), bold: true),
                  _kv('Selling price', money(product.sellingPrice)),
                  _kv('Stock', '${product.stock}'),
                  _kv('Orders using it', '${ordersForProduct.length}'),
                  _kv('Delivered profit', money(deliveredProfit), bold: true),
                ],
              ),
            ),
          ),
          const SectionTitle('Cost History'),
          if (product.costHistory.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'No cost changes recorded yet.',
                  style: TextStyle(color: AppColors.cardMuted),
                ),
              ),
            )
          else
            for (final h in product.costHistory)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const Icon(Icons.history, color: AppColors.primary),
                  title: Text(
                    money(h.cost),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.cardText,
                    ),
                  ),
                  subtitle: Text(
                    h.date,
                    style: const TextStyle(color: AppColors.cardMuted),
                  ),
                  trailing: Text(
                    h.note,
                    style: const TextStyle(color: AppColors.cardMuted),
                  ),
                ),
              ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      ProductFormScreen(store: store, existing: product),
                ),
              );
            },
            icon: const Icon(Icons.edit),
            label: const Text('Edit Product'),
          ),
        ],
      ),
    );
  }

  Widget _kv(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: AppColors.cardMuted)),
          Text(
            value,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: AppColors.cardText,
            ),
          ),
        ],
      ),
    );
  }
}
