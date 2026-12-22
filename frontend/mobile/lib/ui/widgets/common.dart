import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/api_client.dart';
import '../../state/app_scope.dart';
import '../screens/auth_screens.dart';

import 'package:hotel_booking/l10n/l10n.dart';

/// Обложка отеля: фото (если менеджер его добавил) или градиент + силуэт здания.
class HotelCover extends StatelessWidget {
  const HotelCover({super.key, required this.seed, this.height = 170, this.radius = 24, this.child, this.photo});

  final int seed;
  final double height;
  final double radius;
  final Widget? child;

  /// Ссылка на фото; не загрузилось — остаётся градиент.
  final String? photo;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Container(
        height: height,
        decoration: BoxDecoration(gradient: coverGradient(seed)),
        child: Stack(
          children: [
            Positioned(
              right: -10,
              bottom: -16,
              child: Icon(Icons.apartment_rounded, size: height * 0.85, color: Colors.white.withValues(alpha: 0.3)),
            ),
            if (photo != null)
              Positioned.fill(
                child: Image.network(
                  AppConfig.mediaUrl(photo!),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  frameBuilder: (_, image, frame, sync) => AnimatedOpacity(
                    opacity: sync || frame != null ? 1 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: image,
                  ),
                ),
              ),
            ?child,
          ],
        ),
      ),
    );
  }
}

/// Сердечко «в избранное». Гостя без входа отправляет на экран входа.
class FavoriteHeart extends StatefulWidget {
  const FavoriteHeart({super.key, required this.hotelId, this.size = 40});

  final int hotelId;
  final double size;

  @override
  State<FavoriteHeart> createState() => _FavoriteHeartState();
}

class _FavoriteHeartState extends State<FavoriteHeart> {
  bool _busy = false;

  Future<void> _toggle() async {
    final auth = AppScope.read(context);
    if (!auth.isAuthenticated) {
      final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const LoginScreen()));
      if (ok != true || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      if (!auth.favoritesLoaded) await auth.loadFavorites();
      final adding = !auth.isFavorite(widget.hotelId);
      await auth.toggleFavorite(widget.hotelId);
      if (mounted) showMessage(context, adding ? tr('Добавлено в избранное') : tr('Убрано из избранного'));
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = AppScope.auth(context).isFavorite(widget.hotelId);
    return Semantics(
      button: true,
      selected: active,
      label: active ? tr('Убрать из избранного') : tr('В избранное'),
      child: Material(
        color: Colors.white,
        shape: const CircleBorder(),
        elevation: 2,
        shadowColor: const Color(0x33000000),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: _busy ? null : _toggle,
          child: SizedBox.square(
            dimension: widget.size,
            child: Icon(
              active ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              size: widget.size * 0.52,
              color: active ? AppColors.red : AppColors.onYellow,
            ),
          ),
        ),
      ),
    );
  }
}

/// Белая «таблетка» поверх обложки.
class Pill extends StatelessWidget {
  const Pill({super.key, required this.text, this.icon, this.iconColor});

  final String text;
  final IconData? icon;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(999),
        boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 8, offset: Offset(0, 2))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 14, color: iconColor ?? AppColors.onYellow), const SizedBox(width: 4)],
          Text(
            text,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.onYellow),
          ),
        ],
      ),
    );
  }
}

/// Чип-фильтр как категории в Яндекс Еде: серый, активный — чёрный.
class FilterChipPill extends StatelessWidget {
  const FilterChipPill({super.key, required this.label, required this.selected, required this.onTap, this.icon});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? context.palette.onInk : context.palette.ink;
    return Material(
      color: selected ? context.palette.ink : context.palette.gray,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[Icon(icon, size: 18, color: fg), const SizedBox(width: 6)],
              Text(
                label,
                style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: 15),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.label, required this.color, this.textColor = Colors.white});

  final String label;
  final Color color;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(999)),
      child: Text(
        label,
        style: TextStyle(color: textColor, fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// Пустое состояние / ошибка.
class MessageView extends StatelessWidget {
  const MessageView({super.key, required this.icon, required this.title, this.text, this.action});

  factory MessageView.error(Object error, {VoidCallback? onRetry}) => MessageView(
    icon: Icons.cloud_off_rounded,
    title: tr('Не удалось загрузить'),
    text: error is ApiException ? error.message : tr('Что-то пошло не так'),
    action: onRetry == null ? null : OutlinedButton(onPressed: onRetry, child: Text(tr('Повторить'))),
  );

  final IconData icon;
  final String title;
  final String? text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(color: context.palette.gray, shape: BoxShape.circle),
              child: Icon(icon, size: 34, color: context.palette.textSecondary),
            ),
            const SizedBox(height: 16),
            Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
            if (text != null) ...[
              const SizedBox(height: 6),
              Text(
                text!,
                textAlign: TextAlign.center,
                style: TextStyle(color: context.palette.textSecondary),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 16), SizedBox(width: 220, child: action)],
          ],
        ),
      ),
    );
  }
}

void showMessage(BuildContext context, String text, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), backgroundColor: error ? AppColors.red : context.palette.ink));
}

String errorText(Object e) => e is ApiException ? e.message : tr('Что-то пошло не так');
