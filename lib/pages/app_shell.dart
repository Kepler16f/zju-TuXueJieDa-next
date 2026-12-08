import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/curriculum_repository.dart';
import '../services/ohos_ui_channel.dart';
import '../services/orientation_service.dart';
import '../services/platform_caps.dart';
import '../services/update_service.dart';
import '../services/window_channel.dart';
import 'home_page.dart';
import 'notes_page.dart';
import 'settings_page.dart';

/// Responsive application shell hosting the top-level destinations
/// (题库 / 笔记 / 设置; the 笔记 tab is opt-in via settings).
///
/// Breakpoints follow Huawei HarmonyOS responsive guidelines:
/// - `< 600` logical px (SM): bottom navigation bar (docked or floating
///   capsule, with optional immersive glass material).
/// - `>= 600` logical px (MD/LG — tablets, landscape phones, 2in1/PC):
///   leading vertical navigation rail (docked or floating glass capsule).
///
/// On HarmonyOS (`PlatformCaps.isOhos`), the navigation chrome is rendered
/// natively by ArkTS `HdsTabs` + `hdsMaterial` (`@kit.UIDesignKit`) so system
/// 沉浸光感 (UIMaterial) runs natively; Flutter reserves the exact matching
/// inset/spacer and syncs tab index & appearance over [OhosUiChannel].
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.repo});

  final CurriculumRepository repo;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  /// Huawei HarmonyOS MD breakpoint (600vp): switches to side NavigationRail
  /// on tablets (portrait & landscape), 2in1/PC windows, and landscape phones.
  static const _sideRailBreakpoint = 600.0;

  /// Width reserved on the left for the HarmonyOS native `SideRailContainer`
  /// (docked = 76vp, floating = 62vp + 7vp left + 7vp right = 76vp).
  static const _ohosNativeRailWidth = 76.0;

  final UpdateService _updateService = UpdateService();

  int _selectedIndex = 0;
  bool _platformPrefsApplied = false;
  String _lastSyncedOhosConfigKey = '';

  @override
  void initState() {
    super.initState();
    // Android full-screen edge-to-edge: content extends behind the status and
    // navigation bars (overlay colors are pinned in build via AnnotatedRegion).
    if (PlatformCaps.isAndroid) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    OhosUiChannel.instance.installNativeTabHandler(_onNativeTabSelected);
    widget.repo.addListener(_onRepoChanged);
    _maybeApplyPlatformPrefs();
  }

  @override
  void dispose() {
    OhosUiChannel.instance.installNativeTabHandler(null);
    widget.repo.removeListener(_onRepoChanged);
    _updateService.close();
    super.dispose();
  }

  void _onRepoChanged() {
    _maybeApplyPlatformPrefs();
  }

  /// Applies tray / rotation prefs once persisted settings have finished
  /// loading (they are read asynchronously by [CurriculumRepository.initialize]).
  void _maybeApplyPlatformPrefs() {
    if (_platformPrefsApplied || widget.repo.isLoading) return;
    _platformPrefsApplied = true;
    unawaited(_applyPlatformPrefs());
  }

  Future<void> _applyPlatformPrefs() async {
    if (PlatformCaps.isWeb) return;
    if (PlatformCaps.isWindows) {
      await WindowChannel.setCloseToTray(widget.repo.closeToTray);
    } else if (PlatformCaps.isAndroid || PlatformCaps.isOhos) {
      await OrientationService.apply(followSensor: widget.repo.followSensor);
    }
  }

  void _onNativeTabSelected(int index) {
    if (!mounted) return;
    final maxIdx = _destinationCount() - 1;
    final clamped = index.clamp(0, maxIdx);
    if (_selectedIndex != clamped) {
      setState(() => _selectedIndex = clamped);
    }
  }

  int _destinationCount() =>
      (!PlatformCaps.isWeb && widget.repo.showNotesTab) ? 3 : 2;

  void _onDestinationSelected(int index) {
    if (_selectedIndex == index) return;
    setState(() => _selectedIndex = index);
    if (PlatformCaps.isOhos) {
      unawaited(OhosUiChannel.instance.setCurrentTab(index));
    }
  }

  String _colorToHex(Color color) {
    final argb = color.toARGB32();
    final rgb = (argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();
    return '#$rgb';
  }

  void _syncOhosNativeBarIfNeeded(ThemeData theme, int clampedIndex) {
    if (!PlatformCaps.isOhos || widget.repo.isLoading) return;
    final repo = widget.repo;
    final isDark = theme.brightness == Brightness.dark;
    final themeMode = repo.themeMode.name;
    final primaryHex = _colorToHex(theme.colorScheme.primary);
    final surfaceHex = _colorToHex(theme.colorScheme.surfaceContainer);
    final inactiveHex = _colorToHex(theme.colorScheme.onSurfaceVariant);
    final key =
        '${repo.bottomBarFloating}|${repo.bottomBarImmersiveLight}|'
        '${repo.bottomBarMaterialLevel}|${repo.showNotesTab}|'
        '$themeMode|$isDark|$primaryHex|$surfaceHex|$inactiveHex';
    if (key != _lastSyncedOhosConfigKey) {
      _lastSyncedOhosConfigKey = key;
      unawaited(
        OhosUiChannel.instance.setNavBarConfig(
          floating: repo.bottomBarFloating,
          immersiveLight: repo.bottomBarImmersiveLight,
          materialLevel: repo.bottomBarMaterialLevel,
          showNotesTab: repo.showNotesTab,
          themeMode: themeMode,
          isDark: isDark,
          primaryColorHex: primaryHex,
          surfaceColorHex: surfaceHex,
          inactiveColorHex: inactiveHex,
        ),
      );
      unawaited(OhosUiChannel.instance.setCurrentTab(clampedIndex));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final overlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness:
          isDark ? Brightness.light : Brightness.dark,
    );

    // Listens to the repo so toggling tabs, floating bar, or immersive material
    // updates the shell and syncs HarmonyOS native HdsTabs immediately.
    return ListenableBuilder(
      listenable: widget.repo,
      builder: (context, _) {
        final repo = widget.repo;
        final pages = <Widget>[
          HomePage(repo: repo),
          if (!PlatformCaps.isWeb && repo.showNotesTab) NotesPage(repo: repo),
          SettingsPage(repo: repo, updateService: _updateService),
        ];
        final selectedIndex = _selectedIndex.clamp(0, pages.length - 1);
        _syncOhosNativeBarIfNeeded(theme, selectedIndex);

        final destinations = _buildDestinations();
        final floating = repo.bottomBarFloating;
        final immersiveLight = repo.bottomBarImmersiveLight && floating;
        final materialLevel = repo.bottomBarMaterialLevel;
        final useNativeOhosBar = PlatformCaps.isOhos;

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: overlayStyle,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final useSideRail = constraints.maxWidth >= _sideRailBreakpoint;
              final mq = MediaQuery.of(context);

              if (useSideRail) {
                if (useNativeOhosBar) {
                  // HarmonyOS native SideRailContainer occupies the left
                  // safe area + 80vp. Reserve exact space and clear left
                  // padding on content so pages don't double-indent.
                  final railSpacer = _ohosNativeRailWidth + mq.padding.left;
                  return Scaffold(
                    body: Row(
                      children: [
                        SizedBox(width: railSpacer),
                        Expanded(
                          child: MediaQuery(
                            data: mq.copyWith(
                              padding: mq.padding.copyWith(left: 0),
                            ),
                            child: IndexedStack(
                              index: selectedIndex,
                              children: pages,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }

                if (floating) {
                  final safeLeft = mq.padding.left;
                  const railWidth = 74.0;
                  const horizontalGap = 12.0;
                  final reservedLeft = safeLeft + railWidth + horizontalGap * 2;
                  return Scaffold(
                    body: Stack(
                      children: [
                        Positioned.fill(
                          child: Row(
                            children: [
                              SizedBox(width: reservedLeft),
                              Expanded(
                                child: MediaQuery(
                                  data: mq.copyWith(
                                    padding: mq.padding.copyWith(left: 0),
                                  ),
                                  child: IndexedStack(
                                    index: selectedIndex,
                                    children: pages,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Positioned(
                          left: safeLeft + horizontalGap,
                          top: 0,
                          bottom: 0,
                          child: Center(
                            child: _FloatingSideRail(
                              destinations: destinations,
                              selectedIndex: selectedIndex,
                              onDestinationSelected: _onDestinationSelected,
                              immersiveLight: immersiveLight,
                              materialLevel: materialLevel,
                              maxHeight: constraints.maxHeight,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return Scaffold(
                  body: Row(
                    children: [
                      _buildDockedNavigationRail(
                        theme,
                        destinations,
                        selectedIndex,
                        mq.padding.left,
                      ),
                      const VerticalDivider(width: 1),
                      Expanded(
                        child: MediaQuery(
                          data: mq.copyWith(
                            padding: mq.padding.copyWith(left: 0),
                          ),
                          child: IndexedStack(
                            index: selectedIndex,
                            children: pages,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }

              // Compact layout (< 600 logical px): bottom navigation bar.
              if (useNativeOhosBar) {
                // Native HarmonyOS HdsTabs / docked bar overlays the bottom.
                // Expose its compact height in MediaQuery.padding.bottom so
                // pages scroll smoothly behind the glass bar without excess gap.
                final nativeInset = floating ? 58.0 : 48.0;
                return Scaffold(
                  extendBody: true,
                  body: MediaQuery(
                    data: mq.copyWith(
                      padding: mq.padding.copyWith(
                        bottom: mq.padding.bottom + nativeInset,
                      ),
                    ),
                    child: IndexedStack(index: selectedIndex, children: pages),
                  ),
                );
              }

              if (floating) {
                const barHeight = 52.0;
                const bottomMargin = 8.0;
                final extraBottom = barHeight + bottomMargin + 6.0;
                return Scaffold(
                  extendBody: true,
                  body: Stack(
                    children: [
                      Positioned.fill(
                        child: MediaQuery(
                          data: mq.copyWith(
                            padding: mq.padding.copyWith(
                              bottom: mq.padding.bottom + extraBottom,
                            ),
                          ),
                          child: IndexedStack(
                            index: selectedIndex,
                            children: pages,
                          ),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: ValueListenableBuilder<bool>(
                          valueListenable:
                              OhosUiChannel.instance.barVisibleNotifier,
                          builder: (context, visible, child) {
                            return AnimatedSlide(
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOutCubic,
                              offset:
                                  visible ? Offset.zero : const Offset(0, 1.5),
                              child: AnimatedOpacity(
                                duration: const Duration(milliseconds: 160),
                                opacity: visible ? 1.0 : 0.0,
                                child: IgnorePointer(
                                  ignoring: !visible,
                                  child: child,
                                ),
                              ),
                            );
                          },
                          child: SafeArea(
                            top: false,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(
                                18,
                                0,
                                18,
                                bottomMargin,
                              ),
                              child: _FloatingBottomBar(
                                destinations: destinations,
                                selectedIndex: selectedIndex,
                                onDestinationSelected: _onDestinationSelected,
                                immersiveLight: immersiveLight,
                                materialLevel: materialLevel,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }

              // Standard docked Material 3 NavigationBar (compact 56px height).
              return Scaffold(
                extendBody: true,
                body: IndexedStack(index: selectedIndex, children: pages),
                bottomNavigationBar: NavigationBar(
                  height: 56,
                  selectedIndex: selectedIndex,
                  onDestinationSelected: _onDestinationSelected,
                  destinations: destinations
                      .map((d) => NavigationDestination(
                            icon: Icon(d.icon),
                            selectedIcon: Icon(d.selectedIcon),
                            label: d.label,
                          ))
                      .toList(growable: false),
                ),
              );
            },
          ),
        );
      },
    );
  }

  List<_ShellDestination> _buildDestinations() {
    return [
      const _ShellDestination(
        icon: Icons.library_books_outlined,
        selectedIcon: Icons.library_books_rounded,
        label: '题库',
      ),
      if (!PlatformCaps.isWeb && widget.repo.showNotesTab)
        const _ShellDestination(
          icon: Icons.sticky_note_2_outlined,
          selectedIcon: Icons.sticky_note_2_rounded,
          label: '笔记',
        ),
      const _ShellDestination(
        icon: Icons.settings_outlined,
        selectedIcon: Icons.settings_rounded,
        label: '设置',
      ),
    ];
  }

  Widget _buildDockedNavigationRail(
    ThemeData theme,
    List<_ShellDestination> destinations,
    int selectedIndex,
    double safeLeft,
  ) {
    return Container(
      padding: EdgeInsets.only(left: safeLeft),
      color: theme.colorScheme.surfaceContainerLow,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 20, bottom: 8),
            child: Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.architecture_rounded,
                size: 22,
                color: theme.colorScheme.onPrimaryContainer,
              ),
            ),
          ),
          Expanded(
            child: NavigationRail(
              backgroundColor: Colors.transparent,
              selectedIndex: selectedIndex,
              onDestinationSelected: _onDestinationSelected,
              labelType: NavigationRailLabelType.all,
              leading: const SizedBox(height: 4),
              destinations: destinations
                  .map(
                    (d) => NavigationRailDestination(
                      icon: Icon(d.icon),
                      selectedIcon: Icon(d.selectedIcon),
                      label: Text(d.label),
                    ),
                  )
                  .toList(growable: false),
            ),
          ),
        ],
      ),
    );
  }
}

/// Maps the user's immersive material level (`10=ADAPTIVE`, `0=EXQUISITE`,
/// `1=GENTLE`, `2=SMOOTH`) to Gaussian blur sigma for non-OHOS platforms.
double _blurSigmaForLevel(int level) => switch (level) {
      0 => 28.0,
      1 => 18.0,
      2 => 10.0,
      _ => 22.0,
    };

/// Floating capsule bottom navigation bar for non-HarmonyOS platforms,
/// with optional frosted-glass immersive light styling.
class _FloatingBottomBar extends StatelessWidget {
  const _FloatingBottomBar({
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.immersiveLight,
    required this.materialLevel,
  });

  final List<_ShellDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final bool immersiveLight;
  final int materialLevel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final sigma = _blurSigmaForLevel(materialLevel);

    final bgColor = immersiveLight
        ? (isDark
            ? theme.colorScheme.surfaceContainerHigh.withValues(alpha: 0.52)
            : theme.colorScheme.surface.withValues(alpha: 0.62))
        : theme.colorScheme.surfaceContainer;

    final borderColor = immersiveLight
        ? (isDark
            ? Colors.white.withValues(alpha: 0.22)
            : Colors.white.withValues(alpha: 0.85))
        : theme.colorScheme.outlineVariant.withValues(alpha: 0.6);

    final barContent = Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: borderColor, width: immersiveLight ? 1.0 : 0.8),
        gradient: immersiveLight
            ? LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.white.withValues(alpha: isDark ? 0.14 : 0.45),
                  Colors.white.withValues(alpha: isDark ? 0.03 : 0.12),
                ],
              )
            : null,
      ),
      child: Row(
        children: [
          for (var i = 0; i < destinations.length; i++)
            Expanded(
              child: _FloatingBarItem(
                destination: destinations[i],
                selected: i == selectedIndex,
                immersiveLight: immersiveLight,
                onTap: () => onDestinationSelected(i),
              ),
            ),
        ],
      ),
    );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.36 : 0.12),
                blurRadius: immersiveLight ? 24 : 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(26),
            child: immersiveLight
                ? BackdropFilter(
                    filter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
                    child: barContent,
                  )
                : barContent,
          ),
        ),
      ),
    );
  }
}

/// Floating vertical capsule navigation rail for tablet & 2in1 wide windows on
/// non-HarmonyOS platforms.
class _FloatingSideRail extends StatelessWidget {
  const _FloatingSideRail({
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.immersiveLight,
    required this.materialLevel,
    required this.maxHeight,
  });

  final List<_ShellDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final bool immersiveLight;
  final int materialLevel;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final sigma = _blurSigmaForLevel(materialLevel);

    final bgColor = immersiveLight
        ? (isDark
            ? theme.colorScheme.surfaceContainerHigh.withValues(alpha: 0.55)
            : theme.colorScheme.surface.withValues(alpha: 0.65))
        : theme.colorScheme.surfaceContainer;

    final borderColor = immersiveLight
        ? (isDark
            ? Colors.white.withValues(alpha: 0.22)
            : Colors.white.withValues(alpha: 0.85))
        : theme.colorScheme.outlineVariant.withValues(alpha: 0.6);

    final railHeight = math.min(
      math.max(destinations.length * 76.0 + 72.0, 240.0),
      math.max(240.0, maxHeight - 48.0),
    );

    final content = Container(
      width: 74,
      constraints: BoxConstraints(maxHeight: railHeight),
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: borderColor, width: immersiveLight ? 1.0 : 0.8),
        gradient: immersiveLight
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withValues(alpha: isDark ? 0.14 : 0.42),
                  Colors.white.withValues(alpha: isDark ? 0.03 : 0.10),
                ],
              )
            : null,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.architecture_rounded,
              size: 20,
              color: theme.colorScheme.onPrimaryContainer,
            ),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < destinations.length; i++) ...[
            if (i > 0) const SizedBox(height: 6),
            SizedBox(
              width: 60,
              height: 58,
              child: _FloatingBarItem(
                destination: destinations[i],
                selected: i == selectedIndex,
                immersiveLight: immersiveLight,
                onTap: () => onDestinationSelected(i),
              ),
            ),
          ],
        ],
      ),
    );

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.36 : 0.12),
            blurRadius: immersiveLight ? 24 : 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: immersiveLight
            ? BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
                child: content,
              )
            : content,
      ),
    );
  }
}

class _FloatingBarItem extends StatelessWidget {
  const _FloatingBarItem({
    required this.destination,
    required this.selected,
    required this.immersiveLight,
    required this.onTap,
  });

  final _ShellDestination destination;
  final bool selected;
  final bool immersiveLight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final activeColor = theme.colorScheme.primary;
    final inactiveColor = theme.colorScheme.onSurfaceVariant;
    final pillColor = selected
        ? theme.colorScheme.primaryContainer
            .withValues(alpha: immersiveLight ? 0.72 : 0.9)
        : Colors.transparent;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: pillColor,
            borderRadius: BorderRadius.circular(22),
          ),
          alignment: Alignment.center,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                selected ? destination.selectedIcon : destination.icon,
                size: 20,
                color: selected ? activeColor : inactiveColor,
              ),
              const SizedBox(height: 1),
              Text(
                destination.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? activeColor : inactiveColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Icon + label pair for one shell destination, shared by the rail and the
/// bottom bar so both layouts always stay in sync.
class _ShellDestination {
  const _ShellDestination({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
}
