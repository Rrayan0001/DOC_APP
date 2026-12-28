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

class LockScreen extends StatefulWidget {
  const LockScreen({super.key, this.isRelock = false});

  /// When true the screen is pushed as a re-lock overlay on top of the
  /// already-unlocked app, so success simply pops back instead of
  /// replacing the route.
  final bool isRelock;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final storage = const FlutterSecureStorage();
  final auth = LocalAuthentication();
  final pinController = TextEditingController();
  Timer? _ticker;

  String? pinHash;
  String? pinSalt;
  String? legacyPin;

  String message = '';
  bool loading = true;
  String entered = '';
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
    pinController.dispose();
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
    pinController.text = entered;
    setState(() {});
    if (entered.length == 4) submit();
  }

  void backspace() {
    if (isLockedOut || entered.isEmpty) return;
    entered = entered.substring(0, entered.length - 1);
    pinController.text = entered;
    setState(() {});
  }

  Future<void> submit() async {
    if (isLockedOut) {
      entered = '';
      pinController.clear();
      if (mounted) setState(() {});
      return;
    }
    final pin = entered;
    if (pin.length != 4) {
      setState(() => message = 'PIN must be 4 digits');
      return;
    }
    if (hasPinSet) {
      final ok = await verifyPin(pin);
      if (ok) {
        await resetFailures();
        goHome();
        return;
      }
      await registerFailure();
    } else {
      final salt = randomSalt();
      final hashed = hashPin(pin, salt);
      await storage.write(key: 'pin_salt', value: salt);
      await storage.write(key: 'pin_hash', value: hashed);
      pinSalt = salt;
      pinHash = hashed;
      goHome();
    }
    entered = '';
    pinController.clear();
    if (mounted) setState(() {});
  }

  Future<bool> verifyPin(String pin) async {
    if (pinHash != null && pinSalt != null) {
      return hashPin(pin, pinSalt!) == pinHash;
    }
    if (legacyPin != null) {
      if (pin == legacyPin) {
        final salt = randomSalt();
        final hashed = hashPin(pin, salt);
        await storage.write(key: 'pin_salt', value: salt);
        await storage.write(key: 'pin_hash', value: hashed);
        await storage.delete(key: 'app_pin');
        pinSalt = salt;
        pinHash = hashed;
        legacyPin = null;
        return true;
      }
      return false;
    }
    return false;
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
    pinController.clear();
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

  String randomSalt() {
    final r = Random.secure();
    return base64Encode(List<int>.generate(16, (_) => r.nextInt(256)));
  }

  String hashPin(String pin, String salt) =>
      sha256.convert(utf8.encode('$salt:$pin')).toString();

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

    // Prevent Android back / iOS swipe from bypassing the re-lock screen.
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
                  // ── Riptide pixel hero card ──────────────────────────────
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
                            'GOVVAULT',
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

                  // ── Mode badge ───────────────────────────────────────────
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
                            : RiptideColors.sky,
                        width: 1.5,
                      ),
                    ),
                    child: Text(
                      showLockout
                          ? 'LOCKED — ${lockoutSecondsLeft}s'
                          : (isNewPin ? 'SET 4-DIGIT PIN' : 'ENTER PIN'),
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

                  // ── Pixel PIN cells ──────────────────────────────────────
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

                  // ── Error message ────────────────────────────────────────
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

                  // ── Pixel keypad ─────────────────────────────────────────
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
