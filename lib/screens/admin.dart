// Admin panel (same app, visible only to admin accounts) and subscription.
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

class AdminPanelScreen extends StatefulWidget {
  final AppStore store;
  const AdminPanelScreen({super.key, required this.store});
  @override
  State<AdminPanelScreen> createState() => _AdminPanelScreenState();
}

class _AdminPanelScreenState extends State<AdminPanelScreen> {
  late Future<List<Map<String, dynamic>>> _future;
  @override
  void initState() {
    super.initState();
    _future = widget.store.adminUsers();
  }

  void _reload() => setState(() => _future = widget.store.adminUsers());

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return EmptyState(
            icon: Icons.admin_panel_settings,
            title: 'Admin access required',
            message: '${snap.error}',
          );
        }
        final users = snap.data ?? [];
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Total users: ${users.length}',
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.cardText,
              ),
            ),
            const SizedBox(height: 12),
            for (final u in users)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (u['display_name'] ?? '').toString().isEmpty
                            ? (u['email'] ?? 'User').toString()
                            : u['display_name'].toString(),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppColors.cardText,
                        ),
                      ),
                      Text(
                        '${u['email'] ?? ''}\n@${u['username'] ?? ''} • ${u['business_name'] ?? ''} • ${u['phone'] ?? ''}\nPlan: ${u['plan'] ?? 'Free'} • Status: ${u['status'] ?? 'active'}\nExpiry: ${u['expires_at'] ?? '—'}',
                        style: const TextStyle(color: AppColors.cardMuted),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () async {
                                await widget.store.adminSetSubscription(
                                  u['user_id'].toString(),
                                  'Monthly',
                                  'active',
                                  30,
                                );
                                _reload();
                              },
                              child: const Text('Activate 30 Days'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () async {
                                await widget.store.adminSetSubscription(
                                  u['user_id'].toString(),
                                  (u['plan'] ?? 'Monthly').toString(),
                                  'expired',
                                  0,
                                );
                                _reload();
                              },
                              child: const Text('Expire'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
