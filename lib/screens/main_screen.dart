import 'package:assignment_tracker/screens/dock_screen.dart';
import 'package:assignment_tracker/screens/history_screen.dart';
import 'package:assignment_tracker/screens/home_screen.dart';
import 'package:assignment_tracker/screens/pomodoro_screen.dart';
import 'package:assignment_tracker/theme/constants.dart';
import 'package:assignment_tracker/widgets/ad_banner_widget.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:telegram_nav_bar/telegram_nav_bar.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _currentIndex = 0;

  List<Widget> get _screens => [
    const HomeScreen(),
    const PomodoroScreen(),
    DockScreen(
      onSelectTab: (index) {
        if (index >= 0 && index < 4) {
          setState(() {
            _currentIndex = index;
          });
        }
      },
    ),
    const HistoryScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _currentIndex == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          return;
        }
        if (_currentIndex != 0) {
          setState(() {
            _currentIndex = 0;
          });
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        extendBody: true,
        body: IndexedStack(index: _currentIndex, children: _screens),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AdBannerWidget(),
            TelegramNavBar(
              margin: const EdgeInsets.fromLTRB(14.0, 0, 14.0, 7.0),
              borderRadius: BorderRadius.circular(27.0),
              showTopDivider: false,
              currentIndex: _currentIndex,
              onTap: (index) {
                HapticFeedback.lightImpact();
                setState(() {
                  _currentIndex = index;
                });
              },
              items: const [
                TelegramNavItem(
                  icon: Icons.home_outlined,
                  activeIcon: Icons.home,
                  label: 'Home',
                ),
                TelegramNavItem(
                  icon: Icons.timer_outlined,
                  activeIcon: Icons.timer,
                  label: 'Pomodoro',
                ),
                TelegramNavItem(
                  icon: CupertinoIcons.square_grid_2x2,
                  activeIcon: CupertinoIcons.square_grid_2x2_fill,
                  label: 'Dock',
                ),
                TelegramNavItem(
                  icon: Icons.history_toggle_off,
                  activeIcon: Icons.history_sharp,
                  label: 'History',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
