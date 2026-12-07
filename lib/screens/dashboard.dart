// Dashboard: 13 stat cards, date + courier filters, profit-over-time chart.
import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'dashboard_detail.dart';

class DashboardScreen extends StatefulWidget {
  final AppStore store;
  final VoidCallback onAddOrder;
  final VoidCallback onNewParcel;
  const DashboardScreen({
    super.key,
    required this.store,
    required this.onAddOrder,
    required this.onNewParcel,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  static const dateOptions = [
    'Today',
    'Yesterday',
    'Last 7 Days',
    'Last 30 Days',
    'This Month',
    'Previous Month',
    'Custom Range',
    'All Time',
  ];

  void _openDetail(BuildContext context, String title, String mode) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DashboardDetailScreen(
          store: widget.store,
          title: title,
          mode: mode,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final dark = Theme.of(context).brightness == Brightness.dark;

    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final st = store.stats;
        final sr = store.profitSeries();
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Text(
              'Ecom Audit Dashboard',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: dark ? Colors.white : AppColors.cardText,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              store.settings.businessName.isEmpty
                  ? 'Track • Audit • Grow'
                  : store.settings.businessName,
              style: TextStyle(
                color: dark ? Colors.white70 : AppColors.cardMuted,
              ),
            ),
            const SizedBox(height: 14),
            // Filters
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: store.dateFilterLabel,
                    decoration: const InputDecoration(labelText: 'Date'),
                    items: dateOptions
                        .map((o) => DropdownMenuItem(value: o, child: Text(o)))
                        .toList(),
                    onChanged: (v) {
                      if (v == null) return;
                      setState(() => store.dateFilterLabel = v);
                      if (v != 'Custom Range') store.persist();
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: store.courierFilter,
                    decoration: const InputDecoration(labelText: 'Courier'),
                    items: ['All', ...couriers]
                        .map((o) => DropdownMenuItem(value: o, child: Text(o)))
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
            if (store.dateFilterLabel == 'Custom Range')
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: _CustomDateButton(
                        label: store.customFrom == null
                            ? 'From date'
                            : dateKey(store.customFrom!),
                        onTap: () async {
                          final p = await showDatePicker(
                            context: context,
                            initialDate: store.customFrom ?? DateTime.now(),
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2100),
                          );
                          if (p != null) {
                            setState(() => store.customFrom = p);
                            store.persist();
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _CustomDateButton(
                        label: store.customTo == null
                            ? 'To date'
                            : dateKey(store.customTo!),
                        onTap: () async {
                          final p = await showDatePicker(
                            context: context,
                            initialDate: store.customTo ?? DateTime.now(),
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2100),
                          );
                          if (p != null) {
                            setState(() => store.customTo = p);
                            store.persist();
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
            const SectionTitle('Business Overview'),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.55,
              children: [
                StatCard(
                  label: 'Total Parcels Booked',
                  onTap: () =>
                      _openDetail(context, 'Total Parcels Booked', 'total'),
                  value: '${st.totalBooked}',
                  icon: Icons.inventory_2,
                  backgroundColor: const Color(0xFFE8F0FE),
                ),
                StatCard(
                  label: 'Delivered Parcels',
                  onTap: () =>
                      _openDetail(context, 'Delivered Parcels', 'delivered'),
                  value: '${st.delivered}',
                  icon: Icons.check_circle,
                  valueColor: AppColors.success,
                  backgroundColor: const Color(0xFFE3F5E9),
                ),
                StatCard(
                  label: 'Returned Parcels',
                  onTap: () =>
                      _openDetail(context, 'Returned Parcels', 'returned'),
                  value: '${st.returned}',
                  icon: Icons.keyboard_return,
                  valueColor: AppColors.danger,
                  backgroundColor: const Color(0xFFFDECEA),
                ),
                StatCard(
                  label: 'Booked Parcels',
                  onTap: () => _openDetail(context, 'Booked Parcels', 'booked'),
                  value: '${st.pending}',
                  icon: Icons.hourglass_empty,
                  backgroundColor: const Color(0xFFFFF4E5),
                ),
                StatCard(
                  label: 'Total COD',
                  onTap: () => _openDetail(context, 'Total COD', 'total_cod'),
                  value: money(st.totalCod, store.settings.currency),
                  icon: Icons.payments,
                  backgroundColor: const Color(0xFFFFEDE0),
                ),
                StatCard(
                  label: 'Delivered COD',
                  onTap: () =>
                      _openDetail(context, 'Delivered COD', 'delivered'),
                  value: money(st.deliveredCod, store.settings.currency),
                  icon: Icons.check_circle,
                  valueColor: AppColors.success,
                ),
                StatCard(
                  label: 'Returned COD',
                  onTap: () => _openDetail(context, 'Returned COD', 'returned'),
                  value: money(st.returnedCod, store.settings.currency),
                  icon: Icons.undo,
                  valueColor: AppColors.danger,
                ),
                StatCard(
                  label: 'Tax (5%)',
                  onTap: () =>
                      _openDetail(context, 'Tax (5%)', 'courier_charges'),
                  value: money(st.tax, store.settings.currency),
                  icon: Icons.receipt_long,
                ),
                StatCard(
                  label: 'Payment Received',
                  onTap: () => _openDetail(
                    context,
                    'Payment Received',
                    'payment_received',
                  ),
                  value: money(st.codReceived, store.settings.currency),
                  icon: Icons.account_balance_wallet,
                  valueColor: AppColors.success,
                  backgroundColor: const Color(0xFFE3F5E9),
                ),
                StatCard(
                  label: 'In Transit',
                  onTap: () => _openDetail(context, 'In Transit', 'in_transit'),
                  value: '${st.inTransit}',
                  icon: Icons.local_shipping,
                ),
                StatCard(
                  label: 'Payment Remaining',
                  onTap: () => _openDetail(
                    context,
                    'Payment Remaining',
                    'payment_remaining',
                  ),
                  value: money(st.codPending, store.settings.currency),
                  icon: Icons.pending_actions,
                  valueColor: st.codPending > 0
                      ? AppColors.danger
                      : AppColors.success,
                ),
                StatCard(
                  label: 'Courier Charges',
                  onTap: () => _openDetail(
                    context,
                    'Courier Charges',
                    'courier_charges',
                  ),
                  value: money(st.courierCharges, store.settings.currency),
                  icon: Icons.local_shipping_outlined,
                ),
                StatCard(
                  label: 'Return Charges',
                  onTap: () =>
                      _openDetail(context, 'Return Charges', 'return_charges'),
                  value: money(st.returnCharges, store.settings.currency),
                  icon: Icons.undo,
                ),
                StatCard(
                  label: 'Product Cost',
                  onTap: () =>
                      _openDetail(context, 'Product Cost', 'product_cost'),
                  value: money(st.productCost, store.settings.currency),
                  icon: Icons.shopping_bag,
                ),
                StatCard(
                  label: 'Ad Expenses',
                  onTap: () =>
                      _openDetail(context, 'Ad Expenses', 'ad_expenses'),
                  value: money(st.adExpenses, store.settings.currency),
                  icon: Icons.campaign,
                ),
                StatCard(
                  label: 'Net Profit',
                  onTap: () => _openDetail(context, 'Net Profit', 'net_profit'),
                  value: money(st.netProfit, store.settings.currency),
                  icon: Icons.trending_up,
                  valueColor: st.netProfit >= 0
                      ? AppColors.success
                      : AppColors.danger,
                ),
              ],
            ),
            const SectionTitle('Profit Overview'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          money(st.netProfit, store.settings.currency),
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: AppColors.cardText,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE3F5E9),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            'Gross ${money(st.grossProfit, store.settings.currency)}',
                            style: const TextStyle(
                              color: AppColors.success,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SizedBox(height: 180, child: _ProfitChart(series: sr)),
                  ],
                ),
              ),
            ),
            const SectionTitle('Courier Performance'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: store.courierBreakdown().isEmpty
                    ? const Text(
                        'No parcels yet for the selected filters.',
                        style: TextStyle(color: AppColors.cardMuted),
                      )
                    : Column(
                        children: store.courierBreakdown().entries.map((e) {
                          final total = e.value['total'] ?? 0;
                          final del = e.value['delivered'] ?? 0;
                          final pct = total == 0 ? 0.0 : del / total;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      e.key,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.cardText,
                                      ),
                                    ),
                                    Text(
                                      '$del / $total delivered • ${(pct * 100).toStringAsFixed(1)}% delivery ratio',
                                      style: const TextStyle(
                                        color: AppColors.cardMuted,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                LinearProgressIndicator(
                                  value: pct,
                                  backgroundColor: const Color(0xFFE8EEF7),
                                  color: AppColors.primary,
                                  minHeight: 8,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
              ),
            ),
            if (store.parcels.isEmpty && store.orders.isEmpty) ...[
              const SizedBox(height: 16),
              EmptyState(
                icon: Icons.rocket_launch,
                title: 'No data yet',
                message: 'Add your first order or parcel and your dashboard will come alive with real numbers.',
                buttonLabel: 'Add your first order',
                onButton: widget.onAddOrder,
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: widget.onAddOrder,
                    icon: const Icon(Icons.add),
                    label: const Text('New Order'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: widget.onNewParcel,
                    icon: const Icon(Icons.local_shipping),
                    label: const Text('New Parcel'),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _CustomDateButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _CustomDateButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: Theme.of(context).brightness == Brightness.dark
              ? const Color(0xFF0F2440)
              : const Color(0xFFF8FAFC),
          border: Border.all(color: Colors.grey.shade300),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            const Icon(Icons.calendar_today, size: 18),
            const SizedBox(width: 8),
            Text(label),
          ],
        ),
      ),
    );
  }
}

class _ProfitChart extends StatelessWidget {
  final List<MapEntry<String, double>> series;
  const _ProfitChart({required this.series});

  @override
  Widget build(BuildContext context) {
    if (series.isEmpty) {
      return const Center(
        child: Text(
          'No profit data in this period yet.',
          style: TextStyle(color: AppColors.cardMuted),
        ),
      );
    }
    final spots = <FlSpot>[];
    for (var i = 0; i < series.length; i++) {
      spots.add(FlSpot(i.toDouble(), series[i].value));
    }
    double maxY = spots.map((s) => s.y).reduce((a, b) => a > b ? a : b);
    double minY = spots.map((s) => s.y).reduce((a, b) => a < b ? a : b);
    if (maxY == minY) {
      maxY += 100;
      minY -= 100;
    }
    return LineChart(
      LineChartData(
        gridData: const FlGridData(show: false),
        titlesData: FlTitlesData(
          leftTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              interval: (series.length / 5).ceilToDouble().clamp(1, 30),
              getTitlesWidget: (v, meta) {
                final i = v.toInt();
                if (i < 0 || i >= series.length) return const SizedBox();
                final d = series[i].key;
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    d.length >= 10 ? d.substring(5) : d,
                    style: const TextStyle(
                      fontSize: 10,
                      color: AppColors.cardMuted,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        borderData: FlBorderData(show: false),
        minY: minY,
        maxY: maxY,
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            color: AppColors.primary,
            barWidth: 3,
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(
              show: true,
              color: AppColors.primary.withValues(alpha: 0.15),
            ),
          ),
        ],
      ),
    );
  }
}
