import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'state.dart';
import 'theme.dart';

/// Ikon SmokeMon (ruang asap + ikan + sinyal IoT).
class BrandIcon extends StatelessWidget {
  const BrandIcon({super.key, required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/images/smokemon_icon.png',
    width: size,
    height: size,
    semanticLabel: 'Logo SmokeMon',
  );
}

/// Wordmark "Smoke" + "Mon" (oranye) seperti di logo.
class BrandWordmark extends StatelessWidget {
  const BrandWordmark({
    super.key,
    required this.style,
    this.smokeColor = AppColors.primary,
  });
  final TextStyle style;
  final Color smokeColor;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        TextSpan(
          text: 'Smoke',
          style: TextStyle(color: smokeColor),
        ),
        const TextSpan(
          text: 'Mon',
          style: TextStyle(color: AppColors.brandOrange),
        ),
      ],
    ),
    style: style,
    semanticsLabel: 'SmokeMon',
  );
}

/// AppBar utama: logo, nama, dan status koneksi Orange Pi One.
PreferredSizeWidget buildAppBar(ChamberState s) {
  final (dot, text) = switch (s.server) {
    ServerStatus.online => (
      switch (s.machineState) {
        MachineState.running => AppColors.success,
        MachineState.estop => AppColors.error,
        MachineState.idle => AppColors.primary,
      },
      'Orange Pi terhubung • ${s.machineState.label}',
    ),
    ServerStatus.connecting => (
      AppColors.outline,
      'Menghubungkan ke Orange Pi…',
    ),
    ServerStatus.offline => (AppColors.secondary, 'Orange Pi offline'),
  };
  return AppBar(
    toolbarHeight: 64,
    leading: const Padding(
      padding: EdgeInsets.only(left: Gap.page),
      child: Center(child: BrandIcon(size: 34)),
    ),
    leadingWidth: Gap.page + 34 + 12,
    title: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BrandWordmark(
          style: AppText.title.copyWith(fontWeight: FontWeight.w700),
        ),
        Row(
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                text,
                overflow: TextOverflow.ellipsis,
                style: AppText.small.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

/// Judul bagian kecil di atas sekelompok kontrol.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, Gap.lg, 4, Gap.sm),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: AppText.section.copyWith(color: AppColors.onSurfaceVariant),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// Pengatur nilai: [–] nilai [+], ringkas untuk dipakai di dalam baris.
class ValueStepper extends StatelessWidget {
  const ValueStepper({
    super.key,
    required this.value,
    required this.onMinus,
    required this.onPlus,
    required this.what,
    this.style,
    this.minWidth = 72,
  });
  final String value, what;
  final VoidCallback onMinus, onPlus;
  final TextStyle? style;
  final double minWidth;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton.outlined(
        onPressed: onMinus,
        tooltip: 'Kurangi $what',
        icon: const Icon(Icons.remove, size: 20),
        style: IconButton.styleFrom(
          side: const BorderSide(color: AppColors.outlineVariant),
        ),
      ),
      ConstrainedBox(
        constraints: BoxConstraints(minWidth: minWidth),
        child: Text(
          value,
          textAlign: TextAlign.center,
          style: style ?? AppText.valueSm.copyWith(color: AppColors.onSurface),
        ),
      ),
      IconButton.outlined(
        onPressed: onPlus,
        tooltip: 'Tambah $what',
        icon: const Icon(Icons.add, size: 20),
        style: IconButton.styleFrom(
          side: const BorderSide(color: AppColors.outlineVariant),
        ),
      ),
    ],
  );
}
