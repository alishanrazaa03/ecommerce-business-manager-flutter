// First-run business profile setup — the mockup's Login screen, rebuilt as
// a local setup (no auth, no backend). Skippable; never blocks the app.
import 'package:material_ui/material_ui.dart';

import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

class SetupScreen extends StatefulWidget {
  final AppStore store;
  const SetupScreen({super.key, required this.store});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _business;
  late final TextEditingController _owner;
  late final TextEditingController _email;
  late final TextEditingController _phone;
  late final TextEditingController _city;
  String _currency = 'PKR';

  @override
  void initState() {
    super.initState();
    final s = widget.store.settings;
    _business = TextEditingController(text: s.businessName);
    _owner = TextEditingController(text: widget.store.currentUserName);
    _email = TextEditingController(text: widget.store.currentUserEmail);
    _phone = TextEditingController(text: s.phone);
    _city = TextEditingController(text: s.city);
    _currency = s.currency;
  }

  @override
  void dispose() {
    _business.dispose();
    _owner.dispose();
    _email.dispose();
    _phone.dispose();
    _city.dispose();
    super.dispose();
  }

  Future<void> _finish({bool skip = false}) async {
    if (!skip && !_formKey.currentState!.validate()) return;
    final s = widget.store.settings;
    if (!skip) {
      s.businessName = _business.text.trim();
      s.ownerName = _owner.text.trim().isEmpty
          ? widget.store.currentUserName
          : _owner.text.trim();
      s.email = _email.text.trim().isEmpty
          ? widget.store.currentUserEmail
          : _email.text.trim();
    }
    s.phone = _phone.text.trim();
    s.city = _city.text.trim();
    s.currency = _currency;
    s.setupDone = true;
    await widget.store.saveSettings(s);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.navy,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 24),
                const Icon(
                  Icons.bar_chart,
                  size: 64,
                  color: AppColors.primaryLight,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Ecom Audit',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                const Text(
                  'Track • Audit • Grow',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Your E-commerce Business Partner',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 32),
                const Text(
                  'Set up your business',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const Text(
                  'This stays on your device only. You can change it later in Settings.',
                  style: TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 20),
                AppTextField(
                  controller: _business,
                  label: 'Business Name',
                  validator: (v) => requiredValidator(v, 'Business name'),
                ),
                AppTextField(
                  controller: _owner,
                  label: 'Owner Name (optional)',
                ),
                AppTextField(
                  controller: _email,
                  label: 'Email (optional)',
                  keyboardType: TextInputType.emailAddress,
                ),
                AppTextField(
                  controller: _phone,
                  label: 'Phone (optional)',
                  keyboardType: TextInputType.phone,
                ),
                AppTextField(controller: _city, label: 'City (optional)'),
                DropdownButtonFormField<String>(
                  initialValue: _currency,
                  decoration: const InputDecoration(labelText: 'Currency'),
                  items: const ['PKR', 'USD', 'AED', 'GBP', 'INR']
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) => setState(() => _currency = v ?? 'PKR'),
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: () => _finish(),
                  child: const Text('Get Started'),
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () => _finish(skip: true),
                  child: const Text(
                    'Skip for now',
                    style: TextStyle(color: Colors.white70),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
