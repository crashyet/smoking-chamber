import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Layar pembuka: logo SmokeMon apa adanya + satu tombol masuk.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key, required this.onEnter});
  final VoidCallback onEnter;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        // Sama dengan latar gambar logo agar menyatu.
        backgroundColor: AppColors.brandDark,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.lg, Gap.lg),
            child: Column(
              children: [
                Expanded(
                  child: Center(
                    child: Image.asset(
                      'assets/images/smokemon_logo_gelap.png',
                      semanticLabel:
                          'SmokeMon, IoT Smoking Chamber Ikan Gapitan',
                    ),
                  ),
                ),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: onEnter,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.brandCyan,
                      foregroundColor: AppColors.brandDark,
                    ),
                    child: const Text('Masuk'),
                  ),
                ),
                const SizedBox(height: Gap.md),
                Text(
                  'Pengasapan Ikan Gapitan • Orange Pi One',
                  style: AppText.small.copyWith(
                    color: AppColors.brandCyan.withValues(alpha: 0.65),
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
