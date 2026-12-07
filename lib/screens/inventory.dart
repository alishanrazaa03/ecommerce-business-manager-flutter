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
  String _last = '';

  Future<void> _mark(String code) async {
    if (code.trim().isEmpty || code == _last) return;
    _last = code;
    final parcel = await widget.store.markInventoryReceived(code);
    if (!mounted) return;
    showSnack(
      context,
      parcel == null
          ? 'Parcel not found: $code'
          : 'Received in inventory: ${parcel.cn} (${parcel.courier})',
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
              'Returned parcel ka QR/barcode scan karo ya CN likho. Parcel inventory received mark ho jayega.',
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
              child: const Text('Mark Returned Parcel Received'),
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
                  return Card(
                    child: ListTile(
                      title: Text(courier),
                      subtitle: Text(
                        'Given: ${list.length} • Delivered: $delivered • Returned: $returned\nReceived back: $received • Remaining returns: ${returned - received}',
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
