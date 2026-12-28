import 'package:flutter/material.dart';

import 'screens/lock_screen.dart';
import 'services/vault_analyzer_service.dart';
import 'services/vault_store.dart';
import 'theme/app_theme.dart';

/// Global navigator key, used to push the re-lock screen when the app
/// returns to the foreground.
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await VaultStore.init();
  runApp(const GovVaultApp());
}

class GovVaultApp extends StatefulWidget {
  const GovVaultApp({super.key});

  @override
  State<GovVaultApp> createState() => _GovVaultAppState();
}

class _GovVaultAppState extends State<GovVaultApp> with WidgetsBindingObserver {
  bool _pendingRelock = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        _pendingRelock = true;
      case AppLifecycleState.resumed:
        _maybeRelock();
      default:
        break;
    }
  }

  /// Lock the vault again when the user returns to the app after leaving it.
  /// Skipped while a native file-picker/scanner flow is in progress.
  void _maybeRelock() {
    if (!_pendingRelock) return;
    _pendingRelock = false;
    if (VaultStore.suspendAutoLock) {
      VaultStore.suspendAutoLock = false;
      return;
    }
    if (_lockScreenOnStack()) return;
    VaultAnalyzerService.instance.maybeRunDaily();
    navigatorKey.currentState?.push(
      MaterialPageRoute(
        fullscreenDialog: true,
        settings: const RouteSettings(name: 'relock'),
        builder: (_) => const LockScreen(isRelock: true),
      ),
    );
  }

  /// Probes the navigation stack without popping anything.
  bool _lockScreenOnStack() {
    final nav = navigatorKey.currentState;
    if (nav == null) return true;
    var present = false;
    nav.popUntil((route) {
      if (route.settings.name == 'relock') present = true;
      return true;
    });
    return present;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeModeNotifier,
      builder: (context, mode, _) {
        return MaterialApp(
          title: 'GovVault',
          debugShowCheckedModeBanner: false,
          theme: BrutalTheme.light(),
          darkTheme: BrutalTheme.dark(),
          themeMode: mode,
          navigatorKey: navigatorKey,
          home: const LockScreen(),
        );
      },
    );
  }
}
