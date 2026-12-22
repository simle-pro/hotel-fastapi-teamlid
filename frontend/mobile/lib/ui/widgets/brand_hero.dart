import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';

/// Жёлтый баннер в цветах проекта (как на сайте и странице «Скачать»):
/// градиент #FFEC8A → #FFDD2D → #F5C800, мягкие кольца, тёмный текст.
class BrandHero extends StatelessWidget {
  const BrandHero({super.key, required this.child, this.padding = const EdgeInsets.all(20), this.radius = 28});

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  static const gradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFFEC8A), Color(0xFFFFDD2D), Color(0xFFF5C800)],
    stops: [0, 0.48, 1],
  );

  /// Полупрозрачная белая плашка поверх баннера (плитки с цифрами, чипы).
  static const tile = Color(0x8CFFFFFF);

  /// Второстепенный текст на жёлтом.
  static const muted = Color(0xFF3D3510);

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(gradient: gradient, borderRadius: BorderRadius.circular(radius)),
      child: Stack(
        children: [
          const PositionedDirectional(end: -140, top: -170, child: _Rings()),
          Padding(
            padding: padding,
            child: DefaultTextStyle.merge(
              style: const TextStyle(color: AppColors.onYellow),
              child: IconTheme.merge(
                data: const IconThemeData(color: AppColors.onYellow),
                child: child,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Rings extends StatelessWidget {
  const _Rings();

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Container(
      width: 380,
      height: 380,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0x1221201F), width: 2),
        gradient: const RadialGradient(colors: [Color(0xE6FFFADC), Color(0x00FFFADC)], stops: [0, 0.34]),
      ),
      child: Padding(
        padding: const EdgeInsets.all(64),
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0x1221201F), width: 2),
          ),
        ),
      ),
    ),
  );
}

/// Плитка с цифрой на жёлтом баннере (KPI в админке, статистика в профиле).
class HeroStat extends StatelessWidget {
  const HeroStat({super.key, required this.value, required this.label, this.icon, this.hint, this.onTap});

  final String value;
  final String label;
  final IconData? icon;
  final String? hint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: BrandHero.tile,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: AppColors.onYellow),
                    ),
                  ),
                  if (icon != null) Icon(icon, size: 20, color: AppColors.onYellow),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.onYellow),
              ),
              if (hint != null)
                Text(
                  hint!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: BrandHero.muted),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
