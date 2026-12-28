import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

import '../theme/app_theme.dart';
import '../widgets/pixel_ui.dart';
import 'home_screen.dart';

/// Shared helper for verifying and updating the salted SHA-256 vault PIN.
class PinHelper {
  PinHelper._();

  static const _storage = FlutterSecureStorage();

  static String randomSalt() {
    final r = Random.secure();
    return base64Encode(List<int>.generate(16, (_) => r.nextInt(256)));
  }

  static String hashPin(String pin, String salt) =>
      sha256.convert(utf8.encode('$salt:$pin')).toString();

  static Future<bool> verify(String pin) async {
    final pinHash = await _storage.read(key: 'pin_hash');
    final pinSalt = await _storage.read(key: 'pin_salt');
    if (pinHash != null && pinSalt != null) {
      return hashPin(pin, pinSalt) == pinHash;
    }
    final legacy = await _storage.read(key: 'app_pin');
    if (legacy != null && legacy == pin) {
      await setPin(pin);
      await _storage.delete(key: 'app_pin');
      return true;
    }
    return false;
  }

  static Future<void> setPin(String pin) async {
    final salt = randomSalt();
    final hashed = hashPin(pin, salt);
    await _storage.write(key: 'pin_salt', value: salt);
    await _storage.write(key: 'pin_hash', value: hashed);
  }
}

class LockScreen extends StatefulWidget {
  const LockScreen({super.key, this.isRelock = false});

  final bool isRelock;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final storage = const FlutterSecureStorage();
  final auth = LocalAuthentication();
  Timer? _ticker;

  String? pinHash;
  String? pinSalt;
  String? legacyPin;

  String message = '';
  bool loading = true;
  String entered = '';
  // Used for first-time PIN confirmation (enter twice).
  String? pendingNewPin;
  int failures = 0;
  DateTime? lockoutUntil;

  bool get hasPinSet => pinHash != null || legacyPin != null;

  bool get isLockedOut =>
      lockoutUntil != null && DateTime.now().isBefore(lockoutUntil!);

  int get lockoutSecondsLeft =>
      lockoutUntil!.difference(DateTime.now()).inSeconds.clamp(1, 9999);

  @override
  void initState() {
    super.initState();
    loadPin();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (isLockedOut && mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> loadPin() async {
    pinHash = await storage.read(key: 'pin_hash');
    pinSalt = await storage.read(key: 'pin_salt');
    legacyPin = await storage.read(key: 'app_pin');
    final attempts = await storage.read(key: 'pin_attempts');
    final until = await storage.read(key: 'pin_lockout_until');
    failures = int.tryParse(attempts ?? '') ?? 0;
    final parsed = until == null ? null : DateTime.tryParse(until);
    if (parsed != null && parsed.isAfter(DateTime.now())) {
      lockoutUntil = parsed;
    }
    if (!mounted) return;
    setState(() => loading = false);
    if (hasPinSet && !isLockedOut) tryFingerprint();
  }

  Future<void> tryFingerprint() async {
    if (isLockedOut || !hasPinSet) return;
    try {
      final canCheck = await auth.canCheckBiometrics;
      if (!canCheck) return;
      final ok = await auth.authenticate(
        localizedReason: 'Unlock your vault',
        biometricOnly: false,
      );
      if (ok) {
        await resetFailures();
        goHome();
      }
    } catch (_) {}
  }

  void goHome() {
    if (!mounted) return;
    if (widget.isRelock) {
      Navigator.pop(context);
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const HomeScreen()),
      );
    }
  }

  void addDigit(String d) {
    if (isLockedOut || entered.length >= 4) return;
    entered += d;
    setState(() {});
    if (entered.length == 4) submit();
  }

  void backspace() {
    if (isLockedOut || entered.isEmpty) return;
    entered = entered.substring(0, entered.length - 1);
    setState(() {});
  }

  Future<void> submit() async {
    if (isLockedOut) {
      entered = '';
      if (mounted) setState(() {});
      return;
    }
    final pin = entered;
    if (pin.length != 4) {
      setState(() => message = 'PIN must be 4 digits');
      return;
    }
    if (hasPinSet) {
      final ok = await PinHelper.verify(pin);
      if (ok) {
        await resetFailures();
        goHome();
        return;
      }
      await registerFailure();
    } else {
      // First-time setup: require confirmation so a typo can't lock the user out.
      if (pendingNewPin == null) {
        pendingNewPin = pin;
        entered = '';
        message = '';
        if (mounted) setState(() {});
        return;
      }
      if (pin != pendingNewPin) {
        pendingNewPin = null;
        entered = '';
        message = 'PINS DID NOT MATCH';
        if (mounted) setState(() {});
        return;
      }
      await PinHelper.setPin(pin);
      pinHash = 'set';
      pendingNewPin = null;
      goHome();
      return;
    }
    entered = '';
    if (mounted) setState(() {});
  }

  Future<void> registerFailure() async {
    failures++;
    if (failures >= 3) {
      final seconds = (15 << (failures - 3)).clamp(15, 300);
      lockoutUntil = DateTime.now().add(Duration(seconds: seconds));
      message = '';
    } else {
      lockoutUntil = null;
      message = 'WRONG PIN';
    }
    entered = '';
    await storage.write(key: 'pin_attempts', value: '$failures');
    if (lockoutUntil == null) {
      await storage.delete(key: 'pin_lockout_until');
    } else {
      await storage.write(
        key: 'pin_lockout_until',
        value: lockoutUntil!.toIso8601String(),
      );
    }
    if (mounted) setState(() {});
  }

  Future<void> resetFailures() async {
    failures = 0;
    lockoutUntil = null;
    message = '';
    await storage.write(key: 'pin_attempts', value: '0');
    await storage.delete(key: 'pin_lockout_until');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    if (loading) {
      return Scaffold(
        backgroundColor: p.canvas,
        body: Center(
          child: CircularProgressIndicator(color: p.accent, strokeWidth: 3),
        ),
      );
    }

    final isNewPin = !hasPinSet;
    final showLockout = isLockedOut;
    final badgeText = showLockout
        ? 'LOCKED — ${lockoutSecondsLeft}s'
        : isNewPin
        ? (pendingNewPin == null ? 'SET 4-DIGIT PIN' : 'CONFIRM PIN')
        : 'ENTER PIN';

    return PopScope(
      canPop: !widget.isRelock,
      child: Scaffold(
        backgroundColor: RiptideColors.abyss,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PixelDitherBanner(
                    pixelSize: 5,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
                      child: Column(
                        children: [
                          const PixelVaultMark(size: 56)
                              .animate()
                              .fadeIn(duration: 420.ms)
                              .scale(
                                begin: const Offset(0.9, 0.9),
                                end: const Offset(1, 1),
                                duration: 360.ms,
                              ),
                          const SizedBox(height: 16),
                          const Text(
                            'DOC_APP',
                            style: TextStyle(
                              fontFamily: 'Poppins',
                              fontSize: 30,
                              fontWeight: FontWeight.w800,
                              color: RiptideColors.ice,
                              letterSpacing: 4,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'RIPTIDE OFFLINE ID VAULT',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: RiptideColors.ice.withValues(alpha: 0.78),
                              letterSpacing: 2.6,
                            ),
                          ),
                          const SizedBox(height: 18),
                          const PixelBarStrip(
                            values: [
                              0.22, 0.30, 0.25, 0.38, 0.45, 0.56,
                              0.68, 0.85, 1.0, 0.72, 0.48, 0.34,
                            ],
                            highlightIndex: 8,
                            height: 22,
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 26),

                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: showLockout
                          ? RiptideColors.coral
                          : RiptideColors.darkSurfaceAlt,
                      borderRadius: BorderRadius.circular(3),
                      border: Border.all(
                        color: showLockout
                            ? RiptideColors.coral
                            : (pendingNewPin != null
                                  ? RiptideColors.mint
                                  : RiptideColors.sky),
                        width: 1.5,
                      ),
                    ),
                    child: Text(
                      badgeText,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: showLockout
                            ? RiptideColors.abyss
                            : RiptideColors.ice,
                        letterSpacing: 2,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(4, (i) {
                      final filled = i < entered.length;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 120),
                        margin: const EdgeInsets.symmetric(horizontal: 9),
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: filled
                              ? RiptideColors.ice
                              : RiptideColors.darkSurface,
                          borderRadius: BorderRadius.circular(3),
                          border: Border.all(
                            color: filled
                                ? RiptideColors.sky
                                : RiptideColors.darkBorder,
                            width: 2,
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0xFF020408),
                              offset: Offset(3, 3),
                              blurRadius: 0,
                            ),
                          ],
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 12),

                  SizedBox(
                    height: 18,
                    child: AnimatedOpacity(
                      opacity: message.isEmpty || showLockout ? 0 : 1,
                      duration: const Duration(milliseconds: 180),
                      child: Text(
                        message,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          color: RiptideColors.coral,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                          letterSpacing: 1.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  BrutalKeypad(
                    onDigit: addDigit,
                    onBack: backspace,
                    onBiometric: hasPinSet && !showLockout
                        ? tryFingerprint
                        : null,
                    enabled: !showLockout,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class BrutalKeypad extends StatelessWidget {
  const BrutalKeypad({
    super.key,
    required this.onDigit,
    required this.onBack,
    this.onBiometric,
    this.enabled = true,
  });

  final void Function(String) onDigit;
  final VoidCallback onBack;
  final VoidCallback? onBiometric;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final rows = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
      ['__FP__', '0', '__BACK__'],
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: rows.map((row) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: row.map((key) {
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 9),
                child: BrutalKey(
                  keyLabel: key,
                  onDigit: onDigit,
                  onBack: onBack,
                  onBiometric: onBiometric,
                  enabled: enabled,
                ),
              );
            }).toList(),
          ),
        );
      }).toList(),
    );
  }
}

class BrutalKey extends StatefulWidget {
  const BrutalKey({
    super.key,
    required this.keyLabel,
    required this.onDigit,
    required this.onBack,
    required this.enabled,
    this.onBiometric,
  });

  final String keyLabel;
  final void Function(String) onDigit;
  final VoidCallback onBack;
  final VoidCallback? onBiometric;
  final bool enabled;

  @override
  State<BrutalKey> createState() => _BrutalKeyState();
}

class _BrutalKeyState extends State<BrutalKey> {
  bool pressed = false;

  void _handleTap() {
    if (!widget.enabled) return;
    if (widget.keyLabel == '__BACK__') {
      widget.onBack();
    } else if (widget.keyLabel == '__FP__') {
      widget.onBiometric?.call();
    } else {
      widget.onDigit(widget.keyLabel);
    }
  }

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color border;
    Widget child;

    if (widget.keyLabel == '__BACK__') {
      bg = RiptideColors.darkSurfaceAlt;
      border = RiptideColors.coral;
      child = const Icon(
        Icons.backspace_outlined,
        color: RiptideColors.coral,
        size: 22,
      );
    } else if (widget.keyLabel == '__FP__') {
      if (widget.onBiometric == null) {
        return const SizedBox(width: 72, height: 72);
      }
      bg = RiptideColors.sky;
      border = RiptideColors.ice;
      child = const Icon(
        Icons.fingerprint,
        color: RiptideColors.abyss,
        size: 28,
      );
    } else {
      bg = RiptideColors.darkSurface;
      border = RiptideColors.darkBorder;
      child = Text(
        widget.keyLabel,
        style: const TextStyle(
          fontFamily: 'Poppins',
          fontSize: 24,
          fontWeight: FontWeight.w700,
          color: RiptideColors.ice,
        ),
      );
    }

    return GestureDetector(
      onTapDown: (_) => setState(() => pressed = true),
      onTapUp: (_) {
        setState(() => pressed = false);
        _handleTap();
      },
      onTapCancel: () => setState(() => pressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 70),
        width: 72,
        height: 72,
        transform: pressed
            ? Matrix4.translationValues(3.0, 3.0, 0.0)
            : Matrix4.identity(),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: border, width: 2),
          boxShadow: pressed
              ? []
              : const [
                  BoxShadow(
                    color: Color(0xFF020408),
                    offset: Offset(3, 3),
                    blurRadius: 0,
                  ),
                ],
        ),
        child: Center(child: child),
      ),
    );
  }
}
