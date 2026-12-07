// Shared widgets + small helpers used across screens.
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'models.dart';
import 'theme.dart';

/// Save a text file (CSV/JSON). On web this triggers a download; on mobile
/// it opens the system save dialog. Returns true when a file was saved.
Future<bool> saveTextFile(String fileName, String content) async {
  final result = await FilePicker.platform.saveFile(
    dialogTitle: 'Save $fileName',
    fileName: fileName,
    bytes: utf8.encode(content),
  );
  return result != null;
}

/// Pick a .csv file and return its text content, or null if cancelled.
Future<String?> pickCsvText() async {
  final result = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: ['csv'],
    withData: true,
  );
  if (result == null || result.files.isEmpty) return null;
  final bytes = result.files.first.bytes;
  if (bytes == null) return null;
  return utf8.decode(bytes);
}

void showSnack(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: error ? AppColors.danger : AppColors.success,
      behavior: SnackBarBehavior.floating,
    ),
  );
}

Future<bool> confirmDialog(
  BuildContext context,
  String title,
  String message,
) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.danger,
            minimumSize: const Size(90, 40),
          ),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return r ?? false;
}

class StatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color? valueColor;
  final String? trend;
  final bool trendUp;
  final Color? backgroundColor;
  final VoidCallback? onTap;

  const StatCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.valueColor,
    this.trend,
    this.trendUp = true,
    this.backgroundColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: backgroundColor,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 18, color: AppColors.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      label,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.cardMuted,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                value,
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: valueColor ?? AppColors.cardText,
                ),
              ),
              if (trend != null) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      trendUp ? Icons.arrow_upward : Icons.arrow_downward,
                      size: 13,
                      color: trendUp ? AppColors.success : AppColors.danger,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      trend!,
                      style: TextStyle(
                        fontSize: 11,
                        color: trendUp ? AppColors.success : AppColors.danger,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? buttonLabel;
  final VoidCallback? onButton;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.buttonLabel,
    this.onButton,
  });

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 36,
              backgroundColor: dark
                  ? AppColors.navyCard
                  : const Color(0xFFE8EEF7),
              child: Icon(icon, size: 34, color: AppColors.primary),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: dark ? Colors.white : AppColors.cardText,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: dark ? Colors.white70 : AppColors.cardMuted,
              ),
            ),
            if (buttonLabel != null) ...[
              const SizedBox(height: 20),
              ElevatedButton(onPressed: onButton, child: Text(buttonLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String title;
  final Widget? trailing;
  const SectionTitle(this.title, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: dark ? Colors.white : AppColors.cardText,
              ),
            ),
          ),
          trailing ?? const SizedBox.shrink(),
        ],
      ),
    );
  }
}

class MoneyRow extends StatelessWidget {
  final String label;
  final double value;
  final bool bold;
  final Color? valueColor;
  const MoneyRow(
    this.label,
    this.value, {
    super.key,
    this.bold = false,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 14,
              color: AppColors.cardMuted,
              fontWeight: bold ? FontWeight.w700 : FontWeight.normal,
            ),
          ),
          Text(
            money(value),
            style: TextStyle(
              fontSize: 14,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: valueColor ?? AppColors.cardText,
            ),
          ),
        ],
      ),
    );
  }
}

Widget statusChip(String status) {
  final label = statusLabels[status] ?? status;
  Color bg;
  Color fg;
  switch (status) {
    case 'delivered':
      bg = const Color(0xFFE3F5E9);
      fg = AppColors.success;
      break;
    case 'returned':
    case 'cancelled':
    case 'lost':
    case 'damaged':
      bg = const Color(0xFFFDECEA);
      fg = AppColors.danger;
      break;
    case 'in_transit':
    case 'out_for_delivery':
    case 'picked_up':
    case 'return_in_transit':
      bg = const Color(0xFFE8F0FE);
      fg = AppColors.primary;
      break;
    default:
      bg = const Color(0xFFF1F3F5);
      fg = AppColors.cardMuted;
  }
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      label,
      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg),
    ),
  );
}

// statusLabels lives in models.dart and is re-exported via that import.

/// A labeled text field with inline validation support.
class AppTextField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? hint;
  final TextInputType keyboardType;
  final String? Function(String?)? validator;
  final bool obscure;
  final int maxLines;

  const AppTextField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.keyboardType = TextInputType.text,
    this.validator,
    this.obscure = false,
    this.maxLines = 1,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        obscureText: obscure,
        maxLines: maxLines,
        validator: validator,
        decoration: InputDecoration(labelText: label, hintText: hint),
      ),
    );
  }
}

String? requiredValidator(String? v, String field) =>
    (v == null || v.trim().isEmpty) ? '$field is required' : null;

String? numberValidator(String? v, String field) {
  if (v == null || v.trim().isEmpty) return '$field is required';
  if (double.tryParse(v.trim()) == null) return '$field must be a number';
  return null;
}

/// The Ecom Audit logo from the mockup: ascending bar chart with an
/// upward arrow and a shopping cart, in bright blues on navy.
class EcomAuditLogo extends StatelessWidget {
  final double size;
  const EcomAuditLogo({super.key, this.size = 110});

  Widget _bar(double w, double h, Color c) => Container(
    width: w,
    height: h,
    decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3)),
  );

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size * 0.88,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: size * 0.02,
            bottom: size * 0.20,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _bar(size * 0.13, size * 0.28, const Color(0xFF7FB2FF)),
                SizedBox(width: size * 0.05),
                _bar(size * 0.13, size * 0.42, const Color(0xFF4D8DFF)),
                SizedBox(width: size * 0.05),
                _bar(size * 0.13, size * 0.58, AppColors.primaryLight),
              ],
            ),
          ),
          Positioned(
            right: size * 0.02,
            top: 0,
            child: Icon(
              Icons.trending_up,
              size: size * 0.36,
              color: Colors.white,
            ),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              padding: EdgeInsets.all(size * 0.045),
              decoration: const BoxDecoration(
                color: AppColors.primary,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.shopping_cart_outlined,
                size: size * 0.24,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Date picker field that stores yyyy-MM-dd in a controller.
class DateField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final bool required;
  const DateField({
    super.key,
    required this.controller,
    required this.label,
    this.required = true,
  });

  @override
  State<DateField> createState() => _DateFieldState();
}

class _DateFieldState extends State<DateField> {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: widget.controller,
        readOnly: true,
        decoration: InputDecoration(
          labelText: widget.label,
          suffixIcon: const Icon(Icons.calendar_today, size: 20),
        ),
        validator: (v) =>
            widget.required ? requiredValidator(v, widget.label) : null,
        onTap: () async {
          final now = DateTime.now();
          final initial = DateTime.tryParse(widget.controller.text) ?? now;
          final picked = await showDatePicker(
            context: context,
            initialDate: initial,
            firstDate: DateTime(2020),
            lastDate: DateTime(2100),
          );
          if (picked != null) {
            setState(() {
              widget.controller.text =
                  '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
            });
          }
        },
      ),
    );
  }
}
