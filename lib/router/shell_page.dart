// SPDX-FileCopyrightText: 2026 Gianluca Boiano
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/constants/app_constants.dart';
import '../core/l10n/app_localizations.dart';
import '../core/theme/app_theme.dart';
import '../providers/settings_provider.dart';
import '../services/app_lock/app_lock_controller.dart';
import '../services/update_checker.dart';
import '../widgets/oc_mark.dart';
import '../widgets/update_notice.dart';
import 'app_router.dart';

/// Adaptive shell — NavigationRail desktop / NavigationBar mobile.
class ShellPage extends ConsumerStatefulWidget {
  const ShellPage({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<ShellPage> createState() => _ShellPageState();
}

class _ShellPageState extends ConsumerState<ShellPage> {
  StatefulNavigationShell get navigationShell => widget.navigationShell;
  bool _updateCheckStarted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeCheckUpdates());
  }

  /// Runs once, after the first frame and once settings are loaded.
  Future<void> _maybeCheckUpdates() async {
    if (_updateCheckStarted || !mounted) return;
    final settings = ref.read(settingsProvider);
    if (!settings.isLoaded) return;
    final lock = ref.read(appLockProvider);
    if (!lock.loaded || lock.locked) return;
    _updateCheckStarted = true;
    var enabled = settings.checkForUpdates;
    if (!settings.updateCheckConsentAsked) {
      enabled = await _askUpdateCheckConsent();
      if (!mounted) return;
      await ref
          .read(settingsProvider.notifier)
          .update(
            (s) => s.copyWith(
              checkForUpdates: enabled,
              updateCheckConsentAsked: true,
            ),
          );
    }
    if (!enabled || !mounted) return;
    final info = await UpdateChecker.checkIfDue();
    if (info == null || !mounted) return;
    showUpdateBanner(
      ScaffoldMessenger.of(context),
      AppLocalizations.of(context),
      info,
    );
  }

  /// One-time consent prompt: the check sends the user's IP address to
  /// GitHub, so it stays off unless the user agrees.
  Future<bool> _askUpdateCheckConsent() async {
    final l10n = AppLocalizations.of(context);
    final allowed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.updateConsentTitle),
        content: Text(l10n.updateConsentBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.updateConsentDecline),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.updateConsentAllow),
          ),
        ],
      ),
    );
    return allowed ?? false;
  }

  List<AppDestination> _destinations(AppLocalizations l10n) => [
    AppDestination(
      label: l10n.navSign,
      icon: Icons.draw_outlined,
      selectedIcon: Icons.draw,
    ),
    AppDestination(
      label: l10n.navVerify,
      icon: Icons.verified_user_outlined,
      selectedIcon: Icons.verified_user,
    ),
    AppDestination(
      label: l10n.navTimestamp,
      icon: Icons.schedule_outlined,
      selectedIcon: Icons.schedule,
    ),
    AppDestination(
      label: l10n.navCieManagement,
      icon: Icons.credit_card_outlined,
      selectedIcon: Icons.credit_card,
    ),
    AppDestination(
      label: l10n.navSettings,
      icon: Icons.settings_outlined,
      selectedIcon: Icons.settings,
    ),
  ];

  void _onDestinationSelected(int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(settingsProvider, (_, next) {
      if (next.isLoaded) _maybeCheckUpdates();
    });
    // Dialogs (update consent) must not appear above the lock screen.
    ref.listen(appLockProvider, (_, next) {
      if (next.loaded && !next.locked) _maybeCheckUpdates();
    });
    final lockEnabled = ref.watch(appLockProvider.select((s) => s.enabled));
    final size = MediaQuery.sizeOf(context);
    final width = size.width;
    // Phones in landscape: the bottom bar would eat a quarter of the height,
    // so switch to the rail as soon as the window is wider than tall.
    final isLandscape = width > size.height;
    final useRail =
        width >= AppConstants.mediumBreakpoint ||
        (isLandscape && width >= AppConstants.compactBreakpoint);
    // Short windows (phone landscape) get a compact rail: no logo, no
    // extended labels, so the five destinations fit without overflowing.
    final isShort = size.height < 500;
    final isExpanded = width >= AppConstants.expandedBreakpoint && !isShort;

    final l10n = AppLocalizations.of(context);
    final destinations = _destinations(l10n);
    final cs = Theme.of(context).colorScheme;

    // Mobile: bottom navigation bar
    if (!useRail) {
      return Scaffold(
        body: SafeArea(bottom: false, child: navigationShell),
        bottomNavigationBar: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: cs.outlineVariant)),
          ),
          child: NavigationBar(
            selectedIndex: navigationShell.currentIndex,
            onDestinationSelected: _onDestinationSelected,
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            destinations: destinations.map((d) {
              return NavigationDestination(
                icon: Icon(d.icon),
                selectedIcon: Icon(d.selectedIcon),
                label: d.label,
              );
            }).toList(),
          ),
        ),
      );
    }

    // Desktop / tablet: navigation rail
    final lockButton = IconButton(
      key: const ValueKey('shell-lock-now'),
      tooltip: l10n.appLockLockNow,
      icon: const Icon(Icons.lock_outline),
      onPressed: () => ref.read(appLockProvider.notifier).lock(),
    );
    return Scaffold(
      // Keeps the rail and content clear of notches/cutouts in landscape.
      body: SafeArea(
        child: Row(
          children: [
            NavigationRail(
              extended: isExpanded,
              labelType: isExpanded
                  ? null
                  : isShort
                  ? NavigationRailLabelType.selected
                  : NavigationRailLabelType.all,
              groupAlignment: isShort ? 0 : -1,
              selectedIndex: navigationShell.currentIndex,
              onDestinationSelected: _onDestinationSelected,
              minWidth: isShort ? 72 : 80,
              minExtendedWidth: 220,
              leading: isShort
                  ? null
                  : Padding(
                      padding: EdgeInsets.fromLTRB(
                        isExpanded ? 18 : 0,
                        20,
                        isExpanded ? 18 : 0,
                        12,
                      ),
                      child: isExpanded
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const OcMark(size: 30),
                                const SizedBox(width: 12),
                                Text(
                                  'OpenCIE',
                                  style: AppTheme.headlineBold(
                                    cs,
                                  ).copyWith(fontSize: 18, letterSpacing: -0.2),
                                ),
                              ],
                            )
                          : const OcMark(size: 30),
                    ),
              trailing: !lockEnabled
                  ? null
                  : isShort
                  ? lockButton
                  : Expanded(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: lockButton,
                        ),
                      ),
                    ),
              destinations: destinations.map((d) {
                return NavigationRailDestination(
                  icon: Icon(d.icon),
                  selectedIcon: Icon(d.selectedIcon),
                  label: Text(d.label),
                );
              }).toList(),
            ),
            VerticalDivider(thickness: 1, width: 1, color: cs.outlineVariant),
            Expanded(child: navigationShell),
          ],
        ),
      ),
    );
  }
}
