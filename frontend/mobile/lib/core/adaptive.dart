import 'dart:ui' show DisplayFeatureType;

import 'package:material_ui/material_ui.dart';

/// Адаптивная вёрстка по доступной ширине, а не по модели телефона.
///
/// iPhone Duo (складной): внешний экран 5,4″ ≈ 466 pt — обычный «телефонный» макет,
/// внутренний 7,6″ ≈ 626 pt — уже «планшетный»: две колонки, боковая панель вкладок.
/// Те же правила подходят для Android-раскладушек и iPad.
abstract final class Breakpoints {
  /// С этой ширины — боковая панель вкладок и две колонки.
  static const medium = 600.0;

  /// С этой ширины — три колонки карточек отелей.
  static const expanded = 900.0;

  /// Карточки отелей в две колонки — на развёрнутом iPhone Duo (≈540 pt рядом с боковой панелью).
  static const twoColumns = 520.0;

  /// Две колонки в деталях и профиле: широкие карточки не должны сжиматься в «столбик».
  static const twoPane = 560.0;

  /// Горизонтальные карточки броней в две колонки — только на очень широких экранах.
  static const bookingColumns = 700.0;

  /// Максимальная ширина «читаемого» текста и форм.
  static const readable = 720.0;
}

extension AdaptiveContext on BuildContext {
  double get screenWidth => MediaQuery.sizeOf(this).width;

  /// Широкий экран: развернутый складной телефон, планшет.
  bool get isWide => screenWidth >= Breakpoints.medium;
}

/// Сколько колонок карточек помещается в ширину [width].
int gridColumns(double width) {
  if (width >= Breakpoints.expanded) return 3;
  if (width >= Breakpoints.twoColumns) return 2;
  return 1;
}

/// Вертикальный сгиб/шарнир экрана (если система о нём сообщает) в координатах окна.
Rect? verticalHinge(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  for (final f in MediaQuery.displayFeaturesOf(context)) {
    final isFold = f.type == DisplayFeatureType.hinge || f.type == DisplayFeatureType.fold;
    // Вертикальный сгиб: выше, чем шире, и делит экран на левую и правую части.
    if (isFold && f.bounds.height >= size.height * 0.9 && f.bounds.left > 0) return f.bounds;
  }
  return null;
}

/// Две колонки на широком экране, одна — на узком.
///
/// Если у экрана есть вертикальный сгиб, колонки расходятся по нему,
/// чтобы карточки не «ломались» на шарнире.
class TwoPane extends StatelessWidget {
  const TwoPane({
    super.key,
    required this.start,
    required this.end,
    this.startFlex = 7,
    this.endFlex = 5,
    this.gap = 20,
    this.breakpoint = Breakpoints.twoPane,
  });

  final Widget start;
  final Widget end;
  final int startFlex;
  final int endFlex;
  final double gap;
  final double breakpoint;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < breakpoint) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              start,
              SizedBox(height: gap),
              end,
            ],
          );
        }
        // Сгиб почти всегда посередине: делим поровну и раздвигаем колонки на ширину шарнира.
        final hinge = verticalHinge(context);
        if (hinge != null) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: start),
              SizedBox(width: hinge.width + gap),
              Expanded(child: end),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: startFlex, child: start),
            SizedBox(width: gap),
            Expanded(flex: endFlex, child: end),
          ],
        );
      },
    );
  }
}

/// Ограничивает ширину контента и центрирует его — на широком экране строки не растягиваются.
class Readable extends StatelessWidget {
  const Readable({super.key, required this.child, this.maxWidth = Breakpoints.readable});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
