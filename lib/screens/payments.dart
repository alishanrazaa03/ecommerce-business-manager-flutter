// Payments & COD reconciliation: payment records (duplicate Transaction ID
// refused), bank accounts, per-courier audit cards, delivered-but-not-settled
// list, settlement CSV import, manual adjustments with mandatory reason,
// and the full audit trail.
import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

class PaymentsScreen extends StatefulWidget {
  final AppStore store;
  const PaymentsScreen({super.key, required this.store});

  @override
  State<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends State<PaymentsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  String _auditCourier = 'TCS';

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        return Column(
          children: [
            TabBar(
              controller: _tabs,
              isScrollable: true,
              labelColor: AppColors.primary,
              unselectedLabelColor:
                  Theme.of(context).brightness == Brightness.dark
                  ? Colors.white70
                  : AppColors.cardMuted,
              indicatorColor: AppColors.primary,
              tabs: const [
                Tab(text: 'Payments'),
                Tab(text: 'COD Audit'),
                Tab(text: 'Banks'),
                Tab(text: 'Audit Trail'),
              ],
            ),
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: [
                  _paymentsTab(store),
                  _auditTab(store),
                  _banksTab(store),
                  _trailTab(store),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _paymentsTab(AppStore store) {
    final pays = store.payments.toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: _PaymentForm(store: store),
          ),
        ),
        const SectionTitle('Payment History'),
        if (pays.isEmpty)
          const EmptyState(
            icon: Icons.account_balance_wallet,
            title: 'No payments recorded yet',
            message: 'Record a courier payment above. Duplicate Transaction IDs are refused automatically.',
          )
        else
          for (final p in pays)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(Icons.payments, color: AppColors.primary),
                title: Text(
                  '${p.courier} — ${money(p.amount)}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.cardText,
                  ),
                ),
                subtitle: Text(
                  '${p.date} • ${p.method} • TX: ${p.transactionId.isEmpty ? '—' : p.transactionId}${p.bankRef.isEmpty ? '' : ' • Ref: ${p.bankRef}'}',
                  style: const TextStyle(color: AppColors.cardMuted),
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.delete, color: AppColors.danger),
                  onPressed: () async {
                    final ok = await confirmDialog(
                      context,
                      'Delete payment',
                      'Delete this payment record?',
                    );
                    if (ok) await store.deletePayment(p.id);
                  },
                ),
              ),
            ),
      ],
    );
  }

  Widget _auditTab(AppStore store) {
    final audit = store.auditFor(_auditCourier);
    final notSettled = store.deliveredNotSettled
        .where((p) => _auditCourier == 'All' || p.courier == _auditCourier)
        .toList();
    final delayed = store.delayedSettlements
        .where((p) => p.courier == _auditCourier)
        .toList();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        DropdownButtonFormField<String>(
          initialValue: _auditCourier,
          decoration: const InputDecoration(labelText: 'Courier'),
          items: couriers
              .map((c) => DropdownMenuItem(value: c, child: Text(c)))
              .toList(),
          onChanged: (v) => setState(() => _auditCourier = v ?? 'TCS'),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'COD Reconciliation — $_auditCourier',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppColors.cardText,
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 170,
                  child: Row(
                    children: [
                      Expanded(
                        child: PieChart(
                          PieChartData(
                            sectionsSpace: 2,
                            centerSpaceRadius: 34,
                            sections: [
                              PieChartSectionData(
                                value: audit.received,
                                color: AppColors.success,
                                title: '',
                                radius: 22,
                              ),
                              PieChartSectionData(
                                value: audit.outstanding > 0
                                    ? audit.outstanding
                                    : 0.001,
                                color: AppColors.danger,
                                title: '',
                                radius: 22,
                              ),
                            ],
                          ),
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '${audit.expectedNet > 0 ? ((audit.received / audit.expectedNet) * 100).clamp(0, 100).toStringAsFixed(0) : 0}% COD Received',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: AppColors.cardText,
                              ),
                            ),
                            const SizedBox(height: 8),
                            _legendDot(AppColors.success, 'Received'),
                            _legendDot(AppColors.danger, 'Outstanding'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(),
                MoneyRow('Expected COD (delivered)', audit.expectedCod),
                MoneyRow('Delivery charges', -audit.deliveryCharges),
                MoneyRow('Other deductions', -audit.otherDeductions),
                MoneyRow('Expected Net Payment', audit.expectedNet, bold: true),
                MoneyRow('Payment Received in Account', audit.received),
                MoneyRow(
                  'Remaining with Courier',
                  audit.outstanding,
                  bold: true,
                  valueColor: audit.outstanding > 0
                      ? AppColors.danger
                      : AppColors.success,
                ),
                Text(
                  'Delivered parcels: ${audit.deliveredCount} of ${audit.totalCount} total',
                  style: const TextStyle(color: AppColors.cardMuted),
                ),
              ],
            ),
          ),
        ),
        const SectionTitle('Settlement Import'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Upload a courier settlement CSV (a CN column). Matching parcels are marked Settled. Unmatched CNs are listed, never silently ignored.',
                  style: TextStyle(color: AppColors.cardMuted),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: () async {
                    final text = await pickCsvText();
                    if (text == null) return;
                    final (matched, unmatched) = await store
                        .importSettlementCsv(text);
                    if (mounted) {
                      showDialog(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Settlement import result'),
                          content: Text(
                            '$matched parcel(s) marked Settled.\n${unmatched.isEmpty ? 'No unmatched CNs.' : 'Unmatched CNs: ${unmatched.join(', ')}'}',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('OK'),
                            ),
                          ],
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.upload_file),
                  label: const Text('Import Settlement CSV'),
                ),
              ],
            ),
          ),
        ),
        const SectionTitle('Delivered but Not Settled'),
        if (notSettled.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'All delivered parcels are settled. Nice.',
                style: TextStyle(color: AppColors.cardMuted),
              ),
            ),
          )
        else
          for (final p in notSettled)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(
                  Icons.warning_amber,
                  color: AppColors.warning,
                ),
                title: Text(
                  '${p.courier} • ${p.cn}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.cardText,
                  ),
                ),
                subtitle: Text(
                  '${p.consignee} • ${p.city} • Delivered ${p.deliveryDate ?? p.bookingDate}',
                  style: const TextStyle(color: AppColors.cardMuted),
                ),
                trailing: Text(
                  money(p.codAmount),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.cardText,
                  ),
                ),
              ),
            ),
        if (delayed.isNotEmpty) ...[
          const SectionTitle('Delayed Settlements (> 7 days)'),
          for (final p in delayed)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              color: const Color(0xFFFDECEA),
              child: ListTile(
                leading: const Icon(Icons.timer_off, color: AppColors.danger),
                title: Text(
                  '${p.courier} • ${p.cn}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.cardText,
                  ),
                ),
                subtitle: Text(
                  'Delivered ${p.deliveryDate ?? p.bookingDate} — still unsettled',
                  style: const TextStyle(color: AppColors.cardMuted),
                ),
                trailing: Text(
                  money(p.codAmount),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.cardText,
                  ),
                ),
              ),
            ),
        ],
        const SectionTitle('Manual Adjustment'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: _AdjustmentForm(store: store, courier: _auditCourier),
          ),
        ),
      ],
    );
  }

  Widget _legendDot(Color color, String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(color: AppColors.cardText)),
        ],
      ),
    );
  }

  Widget _banksTab(AppStore store) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: _BankForm(store: store),
          ),
        ),
        const SectionTitle('Bank Accounts'),
        if (store.bankAccounts.isEmpty)
          const EmptyState(
            icon: Icons.account_balance,
            title: 'No bank accounts yet',
            message: 'Add the bank account where couriers send your COD settlements.',
          )
        else
          for (final b in store.bankAccounts)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(
                  Icons.account_balance,
                  color: AppColors.primary,
                ),
                title: Text(
                  b.bankName,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.cardText,
                  ),
                ),
                subtitle: Text(
                  '${b.title} • ${b.accountNumber}${b.iban.isEmpty ? '' : ' • IBAN ${b.iban}'}',
                  style: const TextStyle(color: AppColors.cardMuted),
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.delete, color: AppColors.danger),
                  onPressed: () async {
                    final ok = await confirmDialog(
                      context,
                      'Delete bank account',
                      'Delete ${b.bankName}?',
                    );
                    if (ok) await store.deleteBank(b.id);
                  },
                ),
              ),
            ),
      ],
    );
  }

  Widget _trailTab(AppStore store) {
    final trail = store.auditTrail;
    if (trail.isEmpty) {
      return const EmptyState(
        icon: Icons.history,
        title: 'Audit trail is empty',
        message: 'Every payment, adjustment and status change is recorded here automatically.',
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: trail.length,
      itemBuilder: (context, i) {
        final a = trail[i];
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: const Icon(Icons.history, color: AppColors.primary),
            title: Text(
              a.action,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: AppColors.cardText,
              ),
            ),
            subtitle: Text(
              a.detail,
              style: const TextStyle(color: AppColors.cardMuted),
            ),
            trailing: Text(
              a.timestamp.length >= 16
                  ? a.timestamp.substring(0, 16).replaceAll('T', ' ')
                  : a.timestamp,
              style: const TextStyle(fontSize: 11, color: AppColors.cardMuted),
            ),
          ),
        );
      },
    );
  }
}

class _PaymentForm extends StatefulWidget {
  final AppStore store;
  const _PaymentForm({required this.store});

  @override
  State<_PaymentForm> createState() => _PaymentFormState();
}

class _PaymentFormState extends State<_PaymentForm> {
  final _formKey = GlobalKey<FormState>();
  final _tx = TextEditingController();
  final _amount = TextEditingController();
  final _bankRef = TextEditingController();
  final _date = TextEditingController(text: dateKey(DateTime.now()));
  String _courier = 'TCS';
  String _method = 'Bank Transfer';

  @override
  void dispose() {
    _tx.dispose();
    _amount.dispose();
    _bankRef.dispose();
    _date.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Record Courier Payment',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: AppColors.cardText,
            ),
          ),
          const SizedBox(height: 12),
          DateField(controller: _date, label: 'Payment Date'),
          DropdownButtonFormField<String>(
            initialValue: _courier,
            decoration: const InputDecoration(labelText: 'Courier'),
            items: couriers
                .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                .toList(),
            onChanged: (v) => setState(() => _courier = v ?? 'TCS'),
          ),
          const SizedBox(height: 12),
          AppTextField(
            controller: _tx,
            label: 'Transaction ID',
            validator: (v) => requiredValidator(v, 'Transaction ID'),
          ),
          AppTextField(
            controller: _amount,
            label: 'Amount (PKR)',
            keyboardType: TextInputType.number,
            validator: (v) => numberValidator(v, 'Amount'),
          ),
          AppTextField(controller: _bankRef, label: 'Bank Reference'),
          DropdownButtonFormField<String>(
            initialValue: _method,
            decoration: const InputDecoration(labelText: 'Payment Method'),
            items: const [
              'Bank Transfer',
              'Cash',
              'Cheque',
            ].map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(),
            onChanged: (v) => setState(() => _method = v ?? 'Bank Transfer'),
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: () async {
              if (!_formKey.currentState!.validate()) return;
              final err = await widget.store.savePayment(
                Payment(
                  id: uid(),
                  date: _date.text,
                  courier: _courier,
                  transactionId: _tx.text.trim(),
                  amount: double.tryParse(_amount.text) ?? 0,
                  bankRef: _bankRef.text.trim(),
                  method: _method,
                ),
              );
              if (!context.mounted) return;
              if (err != null) {
                showSnack(context, err, error: true);
                return;
              }
              _tx.clear();
              _amount.clear();
              _bankRef.clear();
              showSnack(context, 'Payment recorded');
            },
            child: const Text('Save Payment'),
          ),
        ],
      ),
    );
  }
}

class _BankForm extends StatefulWidget {
  final AppStore store;
  const _BankForm({required this.store});

  @override
  State<_BankForm> createState() => _BankFormState();
}

class _BankFormState extends State<_BankForm> {
  final _formKey = GlobalKey<FormState>();
  final _bank = TextEditingController();
  final _title = TextEditingController();
  final _number = TextEditingController();
  final _iban = TextEditingController();

  @override
  void dispose() {
    _bank.dispose();
    _title.dispose();
    _number.dispose();
    _iban.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Add Bank Account',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: AppColors.cardText,
            ),
          ),
          const SizedBox(height: 12),
          AppTextField(
            controller: _bank,
            label: 'Bank Name',
            validator: (v) => requiredValidator(v, 'Bank name'),
          ),
          AppTextField(
            controller: _title,
            label: 'Account Title',
            validator: (v) => requiredValidator(v, 'Account title'),
          ),
          AppTextField(
            controller: _number,
            label: 'Account Number',
            validator: (v) => requiredValidator(v, 'Account number'),
          ),
          AppTextField(controller: _iban, label: 'IBAN (optional)'),
          ElevatedButton(
            onPressed: () async {
              if (!_formKey.currentState!.validate()) return;
              await widget.store.saveBank(
                BankAccount(
                  id: uid(),
                  bankName: _bank.text.trim(),
                  title: _title.text.trim(),
                  accountNumber: _number.text.trim(),
                  iban: _iban.text.trim(),
                ),
              );
              _bank.clear();
              _title.clear();
              _number.clear();
              _iban.clear();
              if (context.mounted) showSnack(context, 'Bank account added');
            },
            child: const Text('Add Bank Account'),
          ),
        ],
      ),
    );
  }
}

class _AdjustmentForm extends StatefulWidget {
  final AppStore store;
  final String courier;
  const _AdjustmentForm({required this.store, required this.courier});

  @override
  State<_AdjustmentForm> createState() => _AdjustmentFormState();
}

class _AdjustmentFormState extends State<_AdjustmentForm> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _reason = TextEditingController();

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        children: [
          AppTextField(
            controller: _amount,
            label: 'Adjustment Amount (PKR, use negative for deductions)',
            keyboardType: TextInputType.number,
            validator: (v) => numberValidator(v, 'Amount'),
          ),
          AppTextField(
            controller: _reason,
            label: 'Reason (required)',
            maxLines: 2,
            validator: (v) => requiredValidator(v, 'Reason'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (!_formKey.currentState!.validate()) return;
              await widget.store.saveAdjustment(
                Adjustment(
                  id: uid(),
                  courier: widget.courier,
                  amount: double.tryParse(_amount.text) ?? 0,
                  reason: _reason.text.trim(),
                ),
              );
              _amount.clear();
              _reason.clear();
              if (context.mounted) {
                showSnack(context, 'Adjustment saved to audit trail');
              }
            },
            child: const Text('Save Adjustment'),
          ),
          const SizedBox(height: 12),
          ...widget.store.adjustments
              .where((a) => a.courier == widget.courier)
              .take(5)
              .map(
                (a) => ListTile(
                  dense: true,
                  leading: const Icon(Icons.tune, color: AppColors.primary),
                  title: Text(
                    '${money(a.amount)} — ${a.reason}',
                    style: const TextStyle(color: AppColors.cardText),
                  ),
                  subtitle: Text(
                    a.date,
                    style: const TextStyle(color: AppColors.cardMuted),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
