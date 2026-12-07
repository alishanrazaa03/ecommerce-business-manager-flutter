// Ecom Audit — entry point, theme, splash + demo login, first-run setup
// gate, and the home shell: bottom nav (Home, Orders, Reports, More)
// matching the mockup, plus the profile menu (drawer + More screen).
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'screens/admin.dart';
import 'screens/couriers.dart';
import 'screens/dashboard.dart';
import 'screens/inventory.dart';
import 'screens/login.dart';
import 'screens/notifications.dart';
import 'screens/orders.dart';
import 'screens/payments.dart';
import 'screens/products.dart';
import 'screens/profit.dart';
import 'screens/reports.dart';
import 'screens/settings.dart';
import 'screens/setup.dart';
import 'screens/shipments.dart';
import 'screens/splash.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await AppStore.create();
  runApp(EcomAuditApp(store: store));
}

enum _Stage { splash, login, main }

class EcomAuditApp extends StatefulWidget {
  final AppStore store;
  const EcomAuditApp({super.key, required this.store});

  @override
  State<EcomAuditApp> createState() => _EcomAuditAppState();
}

class _EcomAuditAppState extends State<EcomAuditApp> {
  _Stage _stage = _Stage.splash;

  Future<void> _logout() async {
    await widget.store.logout();
    if (mounted) setState(() => _stage = _Stage.login);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        Widget home;
        switch (_stage) {
          case _Stage.splash:
            home = SplashScreen(
              onGetStarted: () => setState(() => _stage = _Stage.login),
            );
          case _Stage.login:
            home = LoginScreen(
              store: widget.store,
              onAuthenticated: () => setState(() => _stage = _Stage.main),
            );
          case _Stage.main:
            home = widget.store.settings.setupDone
                ? HomeShell(store: widget.store, onLogout: _logout)
                : SetupScreen(store: widget.store);
        }
        return MaterialApp(
          title: 'Ecom Audit',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(dark: widget.store.settings.darkMode),
          home: home,
        );
      },
    );
  }
}

void showHelpDialog(BuildContext context) {
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Help & Support'),
      content: const Text(
        'Ecom Audit is a free, offline-first app for Pakistani e-commerce sellers.\n\n'
        '• Add products first, then orders and parcels.\n'
        '• Import parcels from a CSV (CN, ref, booking_date, consignee, city, status, COD, shipping_charge, tax).\n'
        '• Record courier payments in Payments — duplicate Transaction IDs are refused.\n'
        '• Delivered never means paid: a parcel is Settled only when a payment or settlement CSV matches it.\n'
        '• Connect couriers in More → Courier Connect, then Sync Now. Auto-sync runs every 30 minutes while the app is open.\n'
        '• Export any report as CSV from the Reports tab.\n'
        '• Your account and data stay on your device. Export a JSON backup from Settings.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}

class HomeShell extends StatefulWidget {
  final AppStore store;
  final VoidCallback onLogout;
  const HomeShell({super.key, required this.store, required this.onLogout});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  Timer? _autoSyncTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeAutoSync());
    _autoSyncTimer = Timer.periodic(
      const Duration(minutes: 5),
      (_) => _maybeAutoSync(),
    );
  }

  @override
  void dispose() {
    _autoSyncTimer?.cancel();
    super.dispose();
  }

  Future<void> _maybeAutoSync() async {
    if (!mounted || !widget.store.autoSyncDue) return;
    await widget.store.syncAllCouriers(trigger: 'auto');
  }

  static const _titles = ['Ecom Audit', 'Orders', 'Reports', 'More'];

  void _goTo(int i) => setState(() => _index = i);

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final pages = <Widget>[
      _MainMenuScreen(store: store, onLogout: widget.onLogout),
      OrdersScreen(store: store),
      ReportsScreen(store: store),
      MoreScreen(store: store, onLogout: widget.onLogout),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_index]),
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_outlined),
            tooltip: 'Notifications',
            onPressed: () => _showAlerts(context),
          ),
        ],
      ),
      drawer: _ProfileDrawer(store: store, onLogout: widget.onLogout),
      body: SafeArea(child: pages[_index]),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _index,
        onTap: _goTo,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
          BottomNavigationBarItem(
            icon: Icon(Icons.receipt_long),
            label: 'Orders',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.assessment),
            label: 'Reports',
          ),
          BottomNavigationBarItem(icon: Icon(Icons.more_horiz), label: 'More'),
        ],
      ),
    );
  }

  void _showAlerts(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _SubPage(
          title: 'Notifications',
          child: NotificationsScreen(store: widget.store),
        ),
      ),
    );
  }
}

class _MainMenuScreen extends StatelessWidget {
  final AppStore store;
  final VoidCallback onLogout;
  const _MainMenuScreen({required this.store, required this.onLogout});

  void _push(BuildContext context, String title, Widget child) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _SubPage(title: title, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = <(IconData, String, String, Widget)>[
      (
        Icons.dashboard,
        'Dashboard',
        'Audit dashboard and order dashboard',
        DashboardScreen(
          store: store,
          onAddOrder: () =>
              _push(context, 'Orders', OrdersScreen(store: store)),
          onNewParcel: () =>
              _push(context, 'Courier History', ShipmentsScreen(store: store)),
        ),
      ),
      (
        Icons.local_shipping,
        'Courier Connect',
        'TCS, PostEx, Leopards and more',
        CouriersScreen(store: store),
      ),
      (
        Icons.account_balance_wallet,
        'COD Reconciliation',
        'Payments, deductions and pending amount',
        PaymentsScreen(store: store),
      ),
      (
        Icons.receipt_long,
        'Orders',
        'Order dashboard and order list',
        OrdersScreen(store: store),
      ),
      (
        Icons.qr_code_scanner,
        'Inventory Management',
        'Scan returned parcels',
        InventoryScreen(store: store),
      ),
      (
        Icons.inventory_2,
        'Products',
        'Product cost and packaging cost',
        ProductsScreen(store: store),
      ),
      (
        Icons.calculate,
        'Profit Calculator',
        'Profit, ad expenses and ROAS',
        ProfitScreen(store: store),
      ),
      (
        Icons.assessment,
        'Reports',
        'Reports and Excel download',
        ReportsScreen(store: store),
      ),
    ];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Ecom Audit',
          style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900),
        ),
        const Text('Choose a section'),
        const SizedBox(height: 16),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: items.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 0.95,
          ),
          itemBuilder: (context, i) {
            final item = items[i];
            return Card(
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => _push(context, item.$2, item.$4),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(item.$1, size: 36, color: AppColors.primary),
                      const Spacer(),
                      Text(
                        item.$2,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(item.$3),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class MoreScreen extends StatelessWidget {
  final AppStore store;
  final VoidCallback onLogout;
  const MoreScreen({super.key, required this.store, required this.onLogout});

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: const Color(0xFFE8F0FE),
                  child: Text(
                    s.ownerName.isEmpty ? 'E' : s.ownerName[0].toUpperCase(),
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.ownerName.isEmpty ? 'Your Business' : s.ownerName,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: AppColors.cardText,
                        ),
                      ),
                      Text(
                        s.businessName.isEmpty
                            ? 'Set up your business in Settings'
                            : s.businessName,
                        style: const TextStyle(color: AppColors.cardMuted),
                      ),
                      if (s.email.isNotEmpty)
                        Text(
                          s.email,
                          style: const TextStyle(color: AppColors.cardMuted),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SectionTitle('Manage'),
        _moreTile(
          context,
          Icons.card_membership,
          'Subscription',
          'Plan, status and renewal request',
          () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => _SubPage(
                  title: 'Subscription',
                  child: SubscriptionScreen(store: store),
                ),
              ),
            );
          },
        ),
        _moreTile(
          context,
          Icons.notifications_outlined,
          'Notifications',
          store.alerts.isEmpty
              ? 'No notifications right now'
              : '${store.alerts.length} notification(s)',
          () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => _SubPage(
                  title: 'Notifications',
                  child: NotificationsScreen(store: store),
                ),
              ),
            );
          },
        ),
        _moreTile(
          context,
          Icons.qr_code_scanner,
          'Inventory Management',
          'Scan returned parcels and track received stock',
          () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => _SubPage(
                  title: 'Inventory Management',
                  child: InventoryScreen(store: store),
                ),
              ),
            );
          },
        ),
        _moreTile(
          context,
          Icons.local_shipping,
          'Courier Connect',
          'Connect TCS, PostEx, Leopards and more',
          () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => _SubPage(
                  title: 'Courier Connect',
                  child: CouriersScreen(store: store),
                ),
              ),
            );
          },
        ),
        _moreTile(
          context,
          Icons.history,
          'Courier History',
          'Parcel history and tracking',
          () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => _SubPage(
                  title: 'Courier History',
                  child: ShipmentsScreen(store: store),
                ),
              ),
            );
          },
        ),
        _moreTile(
          context,
          Icons.account_balance_wallet,
          'COD Reconciliation',
          'Payments, audit, settlements, banks',
          () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => _SubPage(
                  title: 'Payments & COD Audit',
                  child: PaymentsScreen(store: store),
                ),
              ),
            );
          },
        ),
        _moreTile(
          context,
          Icons.calculate,
          'Profit Calculator',
          'Per-order profit and margins',
          () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => _SubPage(
                  title: 'Profit Calculator',
                  child: ProfitScreen(store: store),
                ),
              ),
            );
          },
        ),
        _moreTile(
          context,
          Icons.inventory_2,
          'Products',
          'Product costs and stock',
          () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => _SubPage(
                  title: 'Products',
                  child: ProductsScreen(store: store),
                ),
              ),
            );
          },
        ),
        _moreTile(
          context,
          Icons.assessment,
          'Reports',
          '10 reports with CSV export',
          () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => _SubPage(
                  title: 'Reports',
                  child: ReportsScreen(store: store),
                ),
              ),
            );
          },
        ),
        _moreTile(
          context,
          Icons.settings,
          'Settings',
          'Business, currency, rates, data',
          () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => _SubPage(
                  title: 'Settings',
                  child: SettingsScreen(store: store),
                ),
              ),
            );
          },
        ),
        _moreTile(
          context,
          Icons.help_outline,
          'Help & Support',
          'How the app works',
          () => showHelpDialog(context),
        ),
        Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: ListTile(
            leading: const Icon(Icons.logout, color: AppColors.danger),
            title: const Text(
              'Logout',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: AppColors.danger,
              ),
            ),
            onTap: onLogout,
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: Text(
            'Ecom Audit v1.3.6',
            style: TextStyle(
              color: Theme.of(context).brightness == Brightness.dark
                  ? Colors.white60
                  : AppColors.cardMuted,
            ),
          ),
        ),
      ],
    );
  }

  Widget _moreTile(
    BuildContext context,
    IconData icon,
    String title,
    String subtitle,
    VoidCallback onTap,
  ) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: Icon(icon, color: AppColors.primary),
        title: Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            color: AppColors.cardText,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(color: AppColors.cardMuted),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}

class _SubPage extends StatelessWidget {
  final String title;
  final Widget child;
  const _SubPage({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(child: child),
    );
  }
}

class _ProfileDrawer extends StatelessWidget {
  final AppStore store;
  final VoidCallback onLogout;
  const _ProfileDrawer({required this.store, required this.onLogout});

  void _push(BuildContext context, String title, Widget child) {
    Navigator.pop(context);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _SubPage(title: title, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          DrawerHeader(
            decoration: const BoxDecoration(color: AppColors.navy),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: AppColors.primary,
                  child: Text(
                    s.ownerName.isEmpty ? 'E' : s.ownerName[0].toUpperCase(),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  s.ownerName.isEmpty ? 'Your Business' : s.ownerName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  s.businessName.isEmpty ? 'Ecom Audit' : s.businessName,
                  style: const TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
          ListTile(
            leading: const Icon(Icons.home),
            title: const Text('Main Menu'),
            onTap: () => Navigator.pop(context),
          ),
          ListTile(
            leading: const Icon(Icons.dashboard),
            title: const Text('Audit Dashboard'),
            onTap: () => _push(
              context,
              'Audit Dashboard',
              DashboardScreen(
                store: store,
                onAddOrder: () {},
                onNewParcel: () {},
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.local_shipping),
            title: const Text('Courier Connect'),
            onTap: () =>
                _push(context, 'Courier Connect', CouriersScreen(store: store)),
          ),
          ListTile(
            leading: const Icon(Icons.account_balance_wallet),
            title: const Text('COD Reconciliation'),
            onTap: () => _push(
              context,
              'Payments & COD Audit',
              PaymentsScreen(store: store),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.calculate),
            title: const Text('Profit Calculator'),
            onTap: () =>
                _push(context, 'Profit Calculator', ProfitScreen(store: store)),
          ),
          ListTile(
            leading: const Icon(Icons.inventory_2),
            title: const Text('Products'),
            onTap: () =>
                _push(context, 'Products', ProductsScreen(store: store)),
          ),
          ListTile(
            leading: const Icon(Icons.receipt_long),
            title: const Text('Orders'),
            onTap: () => _push(context, 'Orders', OrdersScreen(store: store)),
          ),
          ListTile(
            leading: const Icon(Icons.assessment),
            title: const Text('Reports'),
            onTap: () => _push(context, 'Reports', ReportsScreen(store: store)),
          ),
          ListTile(
            leading: const Icon(Icons.settings),
            title: const Text('Settings'),
            onTap: () =>
                _push(context, 'Settings', SettingsScreen(store: store)),
          ),
          ListTile(
            leading: const Icon(Icons.help_outline),
            title: const Text('Help & Support'),
            onTap: () {
              Navigator.pop(context);
              showHelpDialog(context);
            },
          ),
          ListTile(
            leading: const Icon(Icons.logout, color: AppColors.danger),
            title: const Text(
              'Logout',
              style: TextStyle(color: AppColors.danger),
            ),
            onTap: () {
              Navigator.pop(context);
              onLogout();
            },
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Ecom Audit v1.3.6',
              style: TextStyle(
                color: Theme.of(context).brightness == Brightness.dark
                    ? Colors.white60
                    : AppColors.cardMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
