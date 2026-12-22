import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../../core/adaptive.dart';
import '../../core/config.dart';
import '../../core/theme.dart';
import '../../state/app_scope.dart';
import 'bookings_screen.dart';
import 'chat_screens.dart';
import 'home_screen.dart';
import 'profile_screen.dart';

import 'package:hotel_booking/l10n/l10n.dart';

/// Нижняя навигация: Отели · Брони · Сообщения · Профиль.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final pages = IndexedStack(
      index: _index,
      children: [
        const HomeScreen(),
        BookingsScreen(active: _index == 1, onFindHotel: () => setState(() => _index = 0)),
        const ChatsTab(),
        ProfileScreen(active: _index == 3, onOpenBookings: () => setState(() => _index = 1)),
      ],
    );
    void select(int i) => setState(() => _index = i);

    // Развёрнутый складной (iPhone Duo), планшет: та же «капсула», но вертикальная слева —
    // большой экран не перекрывается снизу, а палец дотягивается до вкладок у края.
    if (context.isWide) {
      return Scaffold(
        body: Row(
          children: [
            InstagramTabBar(index: _index, onSelect: select, vertical: true),
            Expanded(child: pages),
          ],
        ),
      );
    }
    return Scaffold(
      // Контент уходит под плавающую панель, как в Instagram.
      extendBody: true,
      body: pages,
      bottomNavigationBar: InstagramTabBar(index: _index, onSelect: select),
    );
  }
}

/// Футер в стиле нового Instagram: плавающая «капсула» над контентом с размытием,
/// только иконки; активная вкладка подсвечена серой плашкой, профиль — аватар.
class InstagramTabBar extends StatelessWidget {
  const InstagramTabBar({super.key, required this.index, required this.onSelect, this.vertical = false});

  final int index;
  final ValueChanged<int> onSelect;

  /// Вертикальная капсула у левого края — для широких экранов.
  final bool vertical;

  static const height = 60.0;

  @override
  Widget build(BuildContext context) {
    final auth = AppScope.auth(context);
    final user = auth.user;
    final palette = context.palette;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tabs = <Widget>[
      _Tab(
        label: tr('Отели'),
        selected: index == 0,
        onTap: () => onSelect(0),
        child: Icon(index == 0 ? Icons.home_rounded : Icons.home_outlined, size: 27),
      ),
      _Tab(
        label: tr('Брони'),
        selected: index == 1,
        onTap: () => onSelect(1),
        child: Icon(index == 1 ? Icons.event_note_rounded : Icons.event_note_outlined, size: 26),
      ),
      ListenableBuilder(
        listenable: auth.chat,
        builder: (context, _) {
          final unread = user == null ? 0 : auth.chat.unread;
          return _Tab(
            label: unread > 0 ? tr('Сообщения: {0} новых', [unread]) : tr('Сообщения'),
            selected: index == 2,
            onTap: () => onSelect(2),
            child: Badge(
              isLabelVisible: unread > 0,
              label: Text('$unread'),
              backgroundColor: AppColors.red,
              child: Icon(index == 2 ? Icons.chat_bubble_rounded : Icons.chat_bubble_outline_rounded, size: 25),
            ),
          );
        },
      ),
      _Tab(
        label: tr('Профиль'),
        selected: index == 3,
        onTap: () => onSelect(3),
        child: Container(
          padding: const EdgeInsets.all(1.5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: palette.ink, width: 1.6),
          ),
          child: CircleAvatar(
            radius: 11,
            backgroundColor: user == null ? Colors.transparent : AppColors.yellow,
            foregroundImage: user?.avatarUrl == null ? null : NetworkImage(AppConfig.mediaUrl(user!.avatarUrl!)),
            onForegroundImageError: user?.avatarUrl == null ? null : (_, _) {},
            child: user == null
                ? Icon(Icons.person_rounded, size: 17, color: palette.ink)
                : Text(
                    user.initials,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.onYellow),
                  ),
          ),
        ),
      ),
    ];
    return SafeArea(
      top: vertical,
      right: !vertical,
      minimum: vertical ? const EdgeInsets.only(left: 12) : const EdgeInsets.only(bottom: 12),
      child: Center(
        heightFactor: vertical ? null : 1,
        widthFactor: vertical ? 1 : null,
        child: Container(
          width: vertical ? height : null,
          height: vertical ? 280 : height,
          constraints: vertical ? null : const BoxConstraints(maxWidth: 340),
          margin: vertical ? null : const EdgeInsets.symmetric(horizontal: 40),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(height / 2),
            border: Border.all(color: isDark ? const Color(0x1FFFFFFF) : const Color(0x0F000000), width: 0.5),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.12),
                blurRadius: 24,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(height / 2),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: ColoredBox(
                color: palette.surface.withValues(alpha: 0.86),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Flex(direction: vertical ? Axis.vertical : Axis.horizontal, children: tabs),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.label, required this.selected, required this.onTap, required this.child});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            decoration: BoxDecoration(
              color: selected ? palette.gray2.withValues(alpha: 0.9) : Colors.transparent,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Center(
              child: IconTheme.merge(
                data: IconThemeData(color: palette.ink),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
