// Splash screen — mockup screen 1: dark navy, Ecom Audit logo,
// "Track • Audit • Grow", "Your E-commerce Business Partner",
// bright blue "Get Started" button. Demo entry point, no auth.
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../widgets.dart';

class SplashScreen extends StatelessWidget {
  final VoidCallback onGetStarted;
  const SplashScreen({super.key, required this.onGetStarted});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.navy,
      body: Stack(
        children: [
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [AppColors.navy, Color(0xFF0E2A52), AppColors.navyDeep],
              ),
            ),
          ),
          Positioned.fill(child: CustomPaint(painter: _WavePainter())),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Spacer(flex: 3),
                  const Center(child: EcomAuditLogo(size: 120)),
                  const SizedBox(height: 20),
                  const Text(
                    'Ecom Audit',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Track • Audit • Grow',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16, color: Colors.white70),
                  ),
                  const Spacer(flex: 2),
                  const Text(
                    'Your E-commerce\nBusiness Partner',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 40),
                  ElevatedButton(
                    onPressed: onGetStarted,
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(54),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(30),
                      ),
                    ),
                    child: const Text('Get Started'),
                  ),
                  const SizedBox(height: 36),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Two soft blue waves across the bottom, like the mockup's wave art.
class _WavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final back = Paint()..color = AppColors.primary.withValues(alpha: 0.18);
    final front = Paint()..color = AppColors.primary.withValues(alpha: 0.28);
    final path = Path();
    path.moveTo(0, size.height * 0.82);
    path.quadraticBezierTo(
      size.width * 0.25,
      size.height * 0.72,
      size.width * 0.5,
      size.height * 0.82,
    );
    path.quadraticBezierTo(
      size.width * 0.75,
      size.height * 0.92,
      size.width,
      size.height * 0.82,
    );
    path.lineTo(size.width, size.height);
    path.lineTo(0, size.height);
    path.close();
    canvas.drawPath(path, back);
    final path2 = Path();
    path2.moveTo(0, size.height * 0.88);
    path2.quadraticBezierTo(
      size.width * 0.3,
      size.height * 0.80,
      size.width * 0.6,
      size.height * 0.88,
    );
    path2.quadraticBezierTo(
      size.width * 0.8,
      size.height * 0.94,
      size.width,
      size.height * 0.88,
    );
    path2.lineTo(size.width, size.height);
    path2.lineTo(0, size.height);
    path2.close();
    canvas.drawPath(path2, front);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
