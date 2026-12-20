import 'package:flutter/material.dart';

import '../../state/app_scope.dart';
import '../../state/app_services.dart';
import '../home/home_page.dart';
import '../library/library_page.dart';
import '../search/search_page.dart';
import '../settings/settings_page.dart';
import 'mini_player.dart';

/// Root scaffold with bottom navigation on phones and a navigation rail on
/// wide screens. Holds the persistent mini player.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _tab = 0;
  AppServices? _services;
  String? _shownError;

  static const List<String> _tabScreens = ['home', 'search', 'library', 'settings'];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final services = AppScope.read(context);
    if (!identical(_services, services)) {
      _services?.playback.removeListener(_onPlaybackChanged);
      _services = services;
      services.playback.addListener(_onPlaybackChanged);
      services.analytics.logScreen(_tabScreens[_tab]);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) services.catalog.loadIfNeeded();
      });
    }
  }

  @override
  void dispose() {
    _services?.playback.removeListener(_onPlaybackChanged);
    super.dispose();
  }

  void _onPlaybackChanged() {
    final services = _services;
    if (services == null) return;
    final error = services.playback.lastError;
    if (error == null || error == _shownError) return;
    _shownError = error;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final message = services.playback.consumeError();
      _shownError = null;
      if (message == null) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    });
  }

  void _selectTab(int index) {
    if (index == _tab) return;
    setState(() => _tab = index);
    _services?.analytics.logScreen(_tabScreens[index]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pages = <Widget>[
      HomePage(onOpenSearch: () => _selectTab(1), onOpenLibrary: () => _selectTab(2)),
      const SearchPage(),
      const LibraryPage(),
      const SettingsPage(),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;
        if (wide) {
          return Scaffold(
            body: SafeArea(
              child: Row(
                children: [
                  NavigationRail(
                    selectedIndex: _tab,
                    onDestinationSelected: _selectTab,
                    labelType: NavigationRailLabelType.all,
                    destinations: const [
                      NavigationRailDestination(
                        icon: Icon(Icons.home_outlined),
                        selectedIcon: Icon(Icons.home_rounded),
                        label: Text('Home'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.search_rounded),
                        label: Text('Search'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.library_music_outlined),
                        selectedIcon: Icon(Icons.library_music_rounded),
                        label: Text('Library'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.settings_outlined),
                        selectedIcon: Icon(Icons.settings_rounded),
                        label: Text('Settings'),
                      ),
                    ],
                  ),
                  VerticalDivider(
                    width: 1,
                    color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        Expanded(child: IndexedStack(index: _tab, children: pages)),
                        const MiniPlayer(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return Scaffold(
          body: IndexedStack(index: _tab, children: pages),
          bottomNavigationBar: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const MiniPlayer(),
              NavigationBar(
                selectedIndex: _tab,
                onDestinationSelected: _selectTab,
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
                  NavigationDestination(
                    icon: Icon(Icons.settings_outlined),
                    selectedIcon: Icon(Icons.settings_rounded),
                    label: 'Settings',
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
