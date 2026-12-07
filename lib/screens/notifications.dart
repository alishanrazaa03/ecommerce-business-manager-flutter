// Separate Notifications section. Alerts no longer appear on Dashboard.
import 'package:material_ui/material_ui.dart';

import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

class NotificationsScreen extends StatelessWidget {
  final AppStore store;
  const NotificationsScreen({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final alerts = store.alerts;
        if (alerts.isEmpty) {
          return const EmptyState(
            icon: Icons.notifications_none,
            title: 'No notifications',
            message: 'Everything looks good right now.',
          );
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              '${alerts.length} notification${alerts.length == 1 ? '' : 's'}',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.cardText,
              ),
            ),
            const SizedBox(height: 12),
            for (final alert in alerts)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFFFFF4E5),
                    child: Icon(
                      Icons.notifications_active_outlined,
                      color: AppColors.warning,
                    ),
                  ),
                  title: Text(
                    alert,
                    style: const TextStyle(color: AppColors.cardText),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
