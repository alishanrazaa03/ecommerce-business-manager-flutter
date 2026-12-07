// Subscription screen and admin-only customer management panel.
import 'package:material_ui/material_ui.dart';

import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

class SubscriptionScreen extends StatefulWidget {
  final AppStore store;
  const SubscriptionScreen({super.key, required this.store});
  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> {
  late Future<Map<String, dynamic>?> _future;
  @override
  void initState() {
    super.initState();
    _future = widget.store.mySubscription();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>?>(
      future: _future,
      builder: (context, snap) {
        final sub = snap.data;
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
                      'Subscription',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.cardText,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      snap.connectionState == ConnectionState.waiting
                          ? 'Loading…'
                          : 'Plan: ${sub?['plan'] ?? 'Free'}\nStatus: ${sub?['status'] ?? 'active'}\nExpiry: ${sub?['expires_at'] ?? '—'}',
                      style: const TextStyle(color: AppColors.cardMuted),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () async {
                final err = await widget.store.requestSubscription('Monthly');
                if (!context.mounted) return;
                showSnack(
                  context,
                  err ?? 'Subscription renewal request sent.',
                  error: err != null,
                );
                setState(() => _future = widget.store.mySubscription());
              },
              child: const Text('Request Monthly Renewal'),
            ),
            const SizedBox(height: 8),
            const Text(
              'Card payment will be connected later. Admin can activate or extend the subscription from the Admin Panel.',
              style: TextStyle(color: AppColors.cardMuted),
            ),
          ],
        );
      },
    );
  }
}
