// Reports: all 10 reports from the spec, with date/courier filters,
// charts where useful, and CSV export for every report.
import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

class ReportsScreen extends StatefulWidget {
  final AppStore store;
  const ReportsScreen({super.key, required this.store});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

const _reportNames = [
  'Daily Sales',
  'Monthly Sales',
  'Delivered vs Returned',
  'Product-wise Profit',
  'Courier Performance',
  'Outstanding Payments',
  'COD Reconciliation',
  'Business P&L',
  'Ad Performance',
  'Courier Charges Analysis',
];

class _ReportsScreenState extends State<ReportsScreen> {
  String _selected = 'Daily Sales';

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: DropdownButtonFormField<String>(
                initialValue: _selected,
                decoration: const InputDecoration(labelText: 'Report'),
                items: _reportNames
                    .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                    .toList(),
                onChanged: (v) =>
                    setState(() => _selected = v ?? _reportNames.first),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: store.dateFilterLabel,
                      decoration: const InputDecoration(
                        labelText: 'Date range',
                      ),
                      items:
                          const [
                                'Today',
                                'Yesterday',
                                'Last 7 Days',
                                'Last 30 Days',
                                'This Month',
                                'Previous Month',
                                'All Time',
                              ]
                              .map(
                                (o) =>
                                    DropdownMenuItem(value: o, child: Text(o)),
                              )
                              .toList(),
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() => store.dateFilterLabel = v);
                        store.persist();
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: store.courierFilter,
                      decoration: const InputDecoration(labelText: 'Courier'),
                      items: ['All', ...couriers]
                          .map(
                            (o) => DropdownMenuItem(value: o, child: Text(o)),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() => store.courierFilter = v);
                        store.persist();
                      },
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _reportBody(store, _selected),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () async {
                            final csv = _reportCsv(store, _selected);
                            final ok = await saveTextFile(
                              'report-${_selected.toLowerCase().replaceAll(' ', '-')}.csv',
                              csv,
                            );
                            if (context.mounted) {
                              showSnack(
                                context,
                                ok ? 'Report CSV saved' : 'Export cancelled',
                              );
                            }
                          },
                          icon: const Icon(Icons.download),
                          label: const Text('Export CSV'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final ok = await saveTextFile(
                              'ecom-audit-export.csv',
                              store.ordersCsv(),
                            );
                            if (context.mounted) {
                              showSnack(
                                context,
                                ok ? 'Orders CSV saved' : 'Export cancelled',
                              );
                            }
                          },
                          icon: const Icon(Icons.table_chart),
                          label: const Text('Export Orders'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _card(Widget child) => Card(
    margin: const EdgeInsets.only(bottom: 10),
    child: Padding(padding: const EdgeInsets.all(16), child: child),
  );

  Widget _kv(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: AppColors.cardMuted)),
        Text(
          value,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            color: AppColors.cardText,
          ),
        ),
      ],
    ),
  );

  Widget _reportBody(AppStore store, String name) {
    final st = store.stats;
    final cur = store.settings.currency;
    switch (name) {
      case 'Daily Sales':
        final byDay = <String, double>{};
        final byDayCount = <String, int>{};
        for (final o in store.filteredOrders) {
          if (o.status != 'delivered') continue;
          byDay[o.bookingDate] = (byDay[o.bookingDate] ?? 0) + o.codAmount;
          byDayCount[o.bookingDate] = (byDayCount[o.bookingDate] ?? 0) + 1;
        }
        final days = byDay.keys.toList()..sort();
        if (days.isEmpty) return _empty('No delivered sales in this period.');
        return Column(
          children: [
            _card(
              Column(
                children: [
                  MoneyRow('Total sales (delivered)', st.totalCod),
                  _kv('Delivered orders', '${st.delivered}'),
                ],
              ),
            ),
            for (final d in days)
              _card(
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      d,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: AppColors.cardText,
                      ),
                    ),
                    Text(
                      '${byDayCount[d]} order(s) — ${money(byDay[d]!, cur)}',
                      style: const TextStyle(color: AppColors.cardText),
                    ),
                  ],
                ),
              ),
          ],
        );
      case 'Monthly Sales':
        final byMonth = <String, double>{};
        for (final o in store.filteredOrders) {
          if (o.status != 'delivered') continue;
          final m = o.bookingDate.length >= 7
              ? o.bookingDate.substring(0, 7)
              : o.bookingDate;
          byMonth[m] = (byMonth[m] ?? 0) + o.codAmount;
        }
        final months = byMonth.keys.toList()..sort();
        if (months.isEmpty) return _empty('No delivered sales yet.');
        return Column(
          children: [
            for (final m in months)
              _card(
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      m,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: AppColors.cardText,
                      ),
                    ),
                    Text(
                      money(byMonth[m]!, cur),
                      style: const TextStyle(color: AppColors.cardText),
                    ),
                  ],
                ),
              ),
          ],
        );
      case 'Delivered vs Returned':
        final total = st.delivered + st.returned;
        final dPct = total == 0 ? 0.0 : st.delivered / total;
        return Column(
          children: [
            _card(
              Column(
                children: [
                  MoneyRow('Delivered', st.delivered.toDouble()),
                  MoneyRow('Returned', st.returned.toDouble()),
                  _kv(
                    'Return rate',
                    '${((1 - dPct) * 100).toStringAsFixed(1)}%',
                  ),
                ],
              ),
            ),
            _card(
              SizedBox(
                height: 180,
                child: PieChart(
                  PieChartData(
                    sectionsSpace: 2,
                    centerSpaceRadius: 40,
                    sections: [
                      PieChartSectionData(
                        value: st.delivered.toDouble(),
                        color: AppColors.success,
                        title: 'Delivered\n${st.delivered}',
                        titleStyle: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      PieChartSectionData(
                        value: st.returned.toDouble(),
                        color: AppColors.danger,
                        title: 'Returned\n${st.returned}',
                        titleStyle: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (st.inTransit > 0)
                        PieChartSectionData(
                          value: st.inTransit.toDouble(),
                          color: AppColors.primary,
                          title: 'In Transit\n${st.inTransit}',
                          titleStyle: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      case 'Product-wise Profit':
        final byProduct = <String, double>{};
        for (final o in store.filteredOrders) {
          if (o.status != 'delivered' && o.status != 'returned') continue;
          final k = o.productName.isEmpty ? 'Unknown' : o.productName;
          byProduct[k] = (byProduct[k] ?? 0) + o.profit;
        }
        if (byProduct.isEmpty) return _empty('No profit data yet.');
        return Column(
          children: byProduct.entries
              .map(
                (e) => _card(
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        e.key,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: AppColors.cardText,
                        ),
                      ),
                      Text(
                        money(e.value, cur),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: e.value >= 0
                              ? AppColors.success
                              : AppColors.danger,
                        ),
                      ),
                    ],
                  ),
                ),
              )
              .toList(),
        );
      case 'Courier Performance':
        final bd = store.courierBreakdown();
        if (bd.isEmpty) return _empty('No parcels in this period.');
        return Column(
          children: bd.entries
              .map(
                (e) => _card(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.key,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.cardText,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Total ${e.value['total']} • Delivered ${e.value['delivered']} • Returned ${e.value['returned']}',
                        style: const TextStyle(color: AppColors.cardMuted),
                      ),
                      const SizedBox(height: 6),
                      LinearProgressIndicator(
                        value: (e.value['total'] ?? 0) == 0
                            ? 0
                            : (e.value['delivered'] ?? 0) /
                                  (e.value['total'] ?? 1),
                        color: AppColors.primary,
                        backgroundColor: const Color(0xFFE8EEF7),
                        minHeight: 8,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ],
                  ),
                ),
              )
              .toList(),
        );
      case 'Outstanding Payments':
        final rows = couriers
            .map((c) => store.auditFor(c))
            .where((a) => a.totalCount > 0)
            .toList();
        if (rows.isEmpty) return _empty('No courier data yet.');
        return Column(
          children: rows
              .map(
                (a) => _card(
                  Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            a.courier,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.cardText,
                            ),
                          ),
                          Text(
                            money(a.outstanding, cur),
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: a.outstanding > 0
                                  ? AppColors.danger
                                  : AppColors.success,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Expected Net ${money(a.expectedNet, cur)} • Received ${money(a.received, cur)}',
                        style: const TextStyle(color: AppColors.cardMuted),
                      ),
                    ],
                  ),
                ),
              )
              .toList(),
        );
      case 'COD Reconciliation':
        final rows = couriers
            .map((c) => store.auditFor(c))
            .where((a) => a.totalCount > 0)
            .toList();
        if (rows.isEmpty) return _empty('No courier data yet.');
        return Column(
          children: rows
              .map(
                (a) => _card(
                  Column(
                    children: [
                      Text(
                        a.courier,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.cardText,
                        ),
                      ),
                      const SizedBox(height: 8),
                      MoneyRow('Expected COD', a.expectedCod),
                      MoneyRow('Delivery charges', -a.deliveryCharges),
                      MoneyRow('Other deductions', -a.otherDeductions),
                      MoneyRow('Expected Net', a.expectedNet, bold: true),
                      MoneyRow('Received', a.received),
                      MoneyRow(
                        'Outstanding',
                        a.outstanding,
                        bold: true,
                        valueColor: a.outstanding > 0
                            ? AppColors.danger
                            : AppColors.success,
                      ),
                    ],
                  ),
                ),
              )
              .toList(),
        );
      case 'Business P&L':
        return _card(
          Column(
            children: [
              MoneyRow('Total sales (delivered COD)', st.totalCod),
              MoneyRow('Product cost', -st.productCost),
              MoneyRow('Courier charges', -st.courierCharges),
              MoneyRow('Return charges', -st.returnCharges),
              MoneyRow('Tax', -st.tax),
              MoneyRow('Ad expenses', -st.adExpenses),
              const Divider(),
              MoneyRow('Gross profit', st.grossProfit, bold: true),
              MoneyRow(
                'Net profit',
                st.netProfit,
                bold: true,
                valueColor: st.netProfit >= 0
                    ? AppColors.success
                    : AppColors.danger,
              ),
            ],
          ),
        );
      case 'Ad Performance':
        final spend = store.filteredExpenses.fold<double>(
          0,
          (a, e) => a + e.amount,
        );
        final sales = st.totalCod;
        final byType = <String, double>{};
        for (final e in store.filteredExpenses) {
          byType[e.type] = (byType[e.type] ?? 0) + e.amount;
        }
        return Column(
          children: [
            _card(
              Column(
                children: [
                  MoneyRow('Total ad spend', spend),
                  MoneyRow('Total sales', sales),
                  _kv('ROAS', '${store.roas.toStringAsFixed(2)}x'),
                  MoneyRow(
                    'Cost per order',
                    store.orders.isEmpty ? 0 : spend / store.orders.length,
                  ),
                  MoneyRow(
                    'Cost per delivered order',
                    st.delivered == 0 ? 0 : spend / st.delivered,
                  ),
                ],
              ),
            ),
            if (byType.isEmpty)
              _empty('No ad expenses recorded in this period.')
            else
              for (final e in byType.entries)
                _card(
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        e.key,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: AppColors.cardText,
                        ),
                      ),
                      Text(money(e.value, cur)),
                    ],
                  ),
                ),
          ],
        );
      case 'Courier Charges Analysis':
        final byCourier = <String, double>{};
        final byCourierRet = <String, double>{};
        final byCourierTax = <String, double>{};
        for (final p in store.filteredParcels) {
          byCourier[p.courier] =
              (byCourier[p.courier] ?? 0) + p.deliveryCharges;
          byCourierRet[p.courier] =
              (byCourierRet[p.courier] ?? 0) + p.returnCharges;
          byCourierTax[p.courier] = (byCourierTax[p.courier] ?? 0) + p.tax;
        }
        if (byCourier.isEmpty) return _empty('No parcels in this period.');
        return Column(
          children: byCourier.keys
              .map(
                (c) => _card(
                  Column(
                    children: [
                      Text(
                        c,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.cardText,
                        ),
                      ),
                      const SizedBox(height: 6),
                      MoneyRow('Delivery charges', byCourier[c] ?? 0),
                      MoneyRow('Return charges', byCourierRet[c] ?? 0),
                      MoneyRow('Tax', byCourierTax[c] ?? 0),
                      MoneyRow(
                        'Total charges',
                        (byCourier[c] ?? 0) +
                            (byCourierRet[c] ?? 0) +
                            (byCourierTax[c] ?? 0),
                        bold: true,
                      ),
                    ],
                  ),
                ),
              )
              .toList(),
        );
      default:
        return _empty('Select a report.');
    }
  }

  Widget _empty(String msg) => EmptyState(
    icon: Icons.assessment,
    title: 'Nothing to show',
    message: msg,
  );

  String _reportCsv(AppStore store, String name) {
    final st = store.stats;
    final cur = store.settings.currency;
    switch (name) {
      case 'Business P&L':
        return toCsv([
          ['Item', 'Amount ($cur)'],
          ['Total sales (delivered COD)', st.totalCod.toStringAsFixed(0)],
          ['Product cost', (-st.productCost).toStringAsFixed(0)],
          ['Courier charges', (-st.courierCharges).toStringAsFixed(0)],
          ['Return charges', (-st.returnCharges).toStringAsFixed(0)],
          ['Tax', (-st.tax).toStringAsFixed(0)],
          ['Ad expenses', (-st.adExpenses).toStringAsFixed(0)],
          ['Gross profit', st.grossProfit.toStringAsFixed(0)],
          ['Net profit', st.netProfit.toStringAsFixed(0)],
        ]);
      case 'Outstanding Payments':
      case 'COD Reconciliation':
        final rows = <List<String>>[
          [
            'Courier',
            'Expected COD',
            'Delivery Charges',
            'Other Deductions',
            'Expected Net',
            'Received',
            'Outstanding',
          ],
          ...couriers.map((c) {
            final a = store.auditFor(c);
            return [
              c,
              a.expectedCod.toStringAsFixed(0),
              a.deliveryCharges.toStringAsFixed(0),
              a.otherDeductions.toStringAsFixed(0),
              a.expectedNet.toStringAsFixed(0),
              a.received.toStringAsFixed(0),
              a.outstanding.toStringAsFixed(0),
            ];
          }),
        ];
        return toCsv(rows);
      case 'Courier Performance':
        final rows = <List<String>>[
          ['Courier', 'Total', 'Delivered', 'Returned'],
          ...store.courierBreakdown().entries.map(
            (e) => [
              e.key,
              '${e.value['total']}',
              '${e.value['delivered']}',
              '${e.value['returned']}',
            ],
          ),
        ];
        return toCsv(rows);
      case 'Product-wise Profit':
        final byProduct = <String, double>{};
        for (final o in store.filteredOrders) {
          if (o.status != 'delivered' && o.status != 'returned') continue;
          final k = o.productName.isEmpty ? 'Unknown' : o.productName;
          byProduct[k] = (byProduct[k] ?? 0) + o.profit;
        }
        return toCsv([
          ['Product', 'Profit ($cur)'],
          ...byProduct.entries.map((e) => [e.key, e.value.toStringAsFixed(0)]),
        ]);
      case 'Daily Sales':
        final byDay = <String, double>{};
        for (final o in store.filteredOrders) {
          if (o.status != 'delivered') continue;
          byDay[o.bookingDate] = (byDay[o.bookingDate] ?? 0) + o.codAmount;
        }
        final days = byDay.keys.toList()..sort();
        return toCsv([
          ['Date', 'Sales ($cur)'],
          ...days.map((d) => [d, byDay[d]!.toStringAsFixed(0)]),
        ]);
      case 'Monthly Sales':
        final byMonth = <String, double>{};
        for (final o in store.filteredOrders) {
          if (o.status != 'delivered') continue;
          final m = o.bookingDate.length >= 7
              ? o.bookingDate.substring(0, 7)
              : o.bookingDate;
          byMonth[m] = (byMonth[m] ?? 0) + o.codAmount;
        }
        final months = byMonth.keys.toList()..sort();
        return toCsv([
          ['Month', 'Sales ($cur)'],
          ...months.map((m) => [m, byMonth[m]!.toStringAsFixed(0)]),
        ]);
      case 'Delivered vs Returned':
        return toCsv([
          ['Status', 'Count'],
          ['Delivered', '${st.delivered}'],
          ['Returned', '${st.returned}'],
          ['In Transit', '${st.inTransit}'],
          ['Pending', '${st.pending}'],
        ]);
      case 'Ad Performance':
        return toCsv([
          ['Metric', 'Value'],
          [
            'Total ad spend',
            store.filteredExpenses
                .fold<double>(0, (a, e) => a + e.amount)
                .toStringAsFixed(0),
          ],
          ['Total sales', st.totalCod.toStringAsFixed(0)],
          ['ROAS', store.roas.toStringAsFixed(2)],
          [
            'Cost per delivered order',
            st.delivered == 0
                ? '0'
                : (store.filteredExpenses.fold<double>(
                            0,
                            (a, e) => a + e.amount,
                          ) /
                          st.delivered)
                      .toStringAsFixed(0),
          ],
        ]);
      case 'Courier Charges Analysis':
        final byCourier = <String, double>{};
        final byCourierRet = <String, double>{};
        final byCourierTax = <String, double>{};
        for (final p in store.filteredParcels) {
          byCourier[p.courier] =
              (byCourier[p.courier] ?? 0) + p.deliveryCharges;
          byCourierRet[p.courier] =
              (byCourierRet[p.courier] ?? 0) + p.returnCharges;
          byCourierTax[p.courier] = (byCourierTax[p.courier] ?? 0) + p.tax;
        }
        return toCsv([
          ['Courier', 'Delivery Charges', 'Return Charges', 'Tax'],
          ...byCourier.keys.map(
            (c) => [
              c,
              (byCourier[c] ?? 0).toStringAsFixed(0),
              (byCourierRet[c] ?? 0).toStringAsFixed(0),
              (byCourierTax[c] ?? 0).toStringAsFixed(0),
            ],
          ),
        ]);
      default:
        return toCsv([
          ['Report', name],
        ]);
    }
  }
}
