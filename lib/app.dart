import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/providers.dart';
import 'features/home/home_screen.dart';
import 'features/library/library_screen.dart';
import 'features/player/mini_player.dart';
import 'features/search/search_screen.dart';

class GosTuneApp extends ConsumerStatefulWidget {
  const GosTuneApp({super.key});

  @override
  ConsumerState<GosTuneApp> createState() => _GosTuneAppState();
}

class _GosTuneAppState extends ConsumerState<GosTuneApp> {
  int _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    final isDark = ref.watch(darkThemeProvider);

    final darkTheme = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: const Color(0xFF0B0D12),
      colorScheme: const ColorScheme.dark(
        primary: Color(0xFF6890D8),
        secondary: Color(0xFF8FAEE8),
        surface: Color(0xFF171B24),
        surfaceContainerHighest: Color(0xFF202532),
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: Color(0xFF171B24),
        indicatorColor: Color(0x336890D8),
      ),
    );

    final lightTheme = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: const Color(0xFFF4F2EE),
      colorScheme: const ColorScheme.light(
        primary: Color(0xFFE87545),
        secondary: Color(0xFFF3A683),
        surface: Color(0xFFFFFFFF),
        surfaceContainerHighest: Color(0xFFF8F7F4),
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: Color(0xFFFFFFFF),
        indicatorColor: Color(0x28E87545),
      ),
    );

    return MaterialApp(
      title: 'GosTune',
      debugShowCheckedModeBanner: false,
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
      home: Scaffold(
        body: IndexedStack(
          index: _tabIndex,
          children: const [
            HomeScreen(),
            SearchScreen(),
            LibraryScreen(),
          ],
        ),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const MiniPlayerBar(),
            NavigationBar(
              height: 62,
              selectedIndex: _tabIndex,
              onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home_rounded),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: Icon(Icons.search_rounded),
                  selectedIcon: Icon(Icons.search_rounded),
                  label: 'Search',
                ),
                NavigationDestination(
                  icon: Icon(Icons.library_music_outlined),
                  selectedIcon: Icon(Icons.library_music_rounded),
                  label: 'Library',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
