import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../state/app_scope.dart';
import 'bookings_screen.dart';
import 'home_screen.dart';
import 'profile_screen.dart';

/// Нижняя навигация: Отели · Брони · Профиль.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          const HomeScreen(),
          BookingsScreen(active: _index == 1, onFindHotel: () => setState(() => _index = 0)),
          const ProfileScreen(),
        ],
      ),
      bottomNavigationBar: InstagramTabBar(index: _index, onSelect: (i) => setState(() => _index = i)),
    );
  }
}

/// Футер в стиле Instagram: белая панель с тонкой линией сверху, только иконки,
/// у активной вкладки иконка залита, профиль — аватар с чёрным кольцом.
class InstagramTabBar extends StatelessWidget {
  const InstagramTabBar({super.key, required this.index, required this.onSelect});

  final int index;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final user = AppScope.auth(context).user;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.palette.surface,
        border: Border(top: BorderSide(color: Color(0xFFDBDBDB), width: 0.5)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 50,
          child: Row(
            children: [
              _Tab(
                label: 'Отели',
                selected: index == 0,
                onTap: () => onSelect(0),
                child: Icon(index == 0 ? Icons.home_rounded : Icons.home_outlined, size: 28),
              ),
              _Tab(
                label: 'Брони',
                selected: index == 1,
                onTap: () => onSelect(1),
                child: Icon(index == 1 ? Icons.event_note_rounded : Icons.event_note_outlined, size: 27),
              ),
              _Tab(
                label: 'Профиль',
                selected: index == 2,
                onTap: () => onSelect(2),
                child: Container(
                  padding: const EdgeInsets.all(1.5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: index == 2 ? context.palette.ink : Colors.transparent, width: 1.5),
                  ),
                  child: CircleAvatar(
                    radius: 12,
                    backgroundColor: user == null ? context.palette.gray2 : AppColors.yellow,
                    child: user == null
                        ? Icon(Icons.person_rounded, size: 16, color: context.palette.textSecondary)
                        : Text(
                            user.initials,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: AppColors.onYellow,
                            ),
                          ),
                  ),
                ),
              ),
            ],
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
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        excludeSemantics: true,
        child: InkResponse(
          onTap: onTap,
          radius: 28,
          child: Center(
            child: IconTheme.merge(
              data: IconThemeData(color: context.palette.ink),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
