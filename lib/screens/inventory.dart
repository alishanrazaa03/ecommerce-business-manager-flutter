import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../store.dart';
import '../widgets.dart';

class InventoryScreen extends StatefulWidget {
  final AppStore store;
  const InventoryScreen({super.key, required this.store});
  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  final _code = TextEditingController();
  bool _scanning = false;
  bool _givenMode = true;
  String _last = '';

  Future<void> _mark(String code) async {
    if (code.trim().isEmpty || code == _last) return;
    _last = code;
    final parcel = _givenMode
        ? await widget.store.markInventoryGiven(code)
        : await widget.store.markInventoryReceived(code);
    if (!mounted) return;
    showSnack(
      context,
      parcel == null
          ? 'Parcel not found: $code'
          : _givenMode
          ? 'Given to courier: ${parcel.cn} (${parcel.courier})'
          : 'Returned received: ${parcel.cn} (${parcel.courier})',
      error: parcel == null,
    );
    setState(() => _scanning = false);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final parcels = widget.store.parcels;
        final couriers = parcels.map((p) => p.courier).toSet().toList()..sort();
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const SectionTitle('Inventory Management'),
            const Text(
              'Pehle mode select karo: parcel courier ko dete waqt Given scan karo, return wapas aaye to Returned Received scan karo.',
            ),
            const SizedBox(height: 12),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('Given to Courier')),
                ButtonSegment(value: false, label: Text('Returned Received')),
              ],
              selected: {_givenMode},
              onSelectionChanged: (v) => setState(() => _givenMode = v.first),
            ),
            const SizedBox(height: 12),
            if (_scanning)
              SizedBox(
                height: 300,
                child: MobileScanner(
                  onDetect: (capture) {
                    final code = capture.barcodes.firstOrNull?.rawValue;
                    if (code != null) _mark(code);
                  },
                ),
              ),
            ElevatedButton.icon(
              onPressed: () => setState(() => _scanning = !_scanning),
              icon: const Icon(Icons.qr_code_scanner),
              label: Text(_scanning ? 'Stop Scanner' : 'Scan QR / Barcode'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _code,
              decoration: const InputDecoration(
                labelText: 'CN / Tracking ID / Order ID',
              ),
              onSubmitted: _mark,
            ),
            ElevatedButton(
              onPressed: () => _mark(_code.text),
              child: Text(
                _givenMode
                    ? 'Mark Given to Courier'
                    : 'Mark Returned Parcel Received',
              ),
            ),
            const SectionTitle('Courier Inventory Summary'),
            for (final courier in couriers)
              Builder(
                builder: (_) {
                  final list = parcels.where((p) => p.courier == courier);
                  final delivered = list
                      .where((p) => p.status == 'delivered')
                      .length;
                  final returned = list
                      .where(
                        (p) =>
                            p.status == 'returned' ||
                            p.status == 'return_in_transit',
                      )
                      .length;
                  final received = list
                      .where((p) => p.inventoryReceived)
                      .length;
                  final given = list.where((p) => p.inventoryGiven).length;
                  return Card(
                    child: ListTile(
                      title: Text(courier),
                      subtitle: Text(
                        'Given Parcels: $given • Delivered: $delivered • Returned: $returned\nReturned Received: $received • Remaining: ${returned - received}',
                      ),
                    ),
                  );
                },
              ),
            const SectionTitle('Received Back Parcels'),
            for (final p in parcels.where((p) => p.inventoryReceived))
              Card(
                child: ListTile(
                  title: Text('${p.cn} • ${p.courier}'),
                  subtitle: Text(
                    '${p.consignee} • ${p.phone} • Received: ${p.inventoryReceivedDate ?? ''}',
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
