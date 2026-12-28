import 'dart:math';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Ordered-dither pixel backdrop built strictly from the 5 Riptide palette
/// colors (`#080D14`, `#1A5CAC`, `#2475C4`, `#3EA3E1`, `#D8F5F3`), inspired by
/// the retro pixel-art weather widget aesthetic.
class PixelDitherBanner extends StatelessWidget {
  const PixelDitherBanner({
    super.key,
    required this.child,
    this.pixelSize = 4,
    this.diagonal = true,
    this.showBorder = true,
  });

  final Widget child;
  final double pixelSize;
  final bool diagonal;
  final bool showBorder;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: RiptideColors.abyss,
        borderRadius: BorderRadius.circular(4),
        border: showBorder ? Border.all(color: p.border, width: 2) : null,
        boxShadow: showBorder
            ? [
                BoxShadow(
                  color: p.shadow,
                  offset: const Offset(4, 4),
                  blurRadius: 0,
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(showBorder ? 2 : 4),
        child: CustomPaint(
          painter: _PixelDitherPainter(
            pixelSize: pixelSize,
            diagonal: diagonal,
          ),
          child: child,
        ),
      ),
    );
  }
}

class _PixelDitherPainter extends CustomPainter {
  _PixelDitherPainter({required this.pixelSize, required this.diagonal});

  final double pixelSize;
  final bool diagonal;

  static const _bayer4 = <List<int>>[
    [0, 8, 2, 10],
    [12, 4, 14, 6],
    [3, 11, 1, 9],
    [15, 7, 13, 5],
  ];

  // Riptide stop ramp: dark midnight -> royal -> ocean -> sky -> muted ice.
  static const _ramp = <Color>[
    Color(0xFF080D14),
    Color(0xFF0F243B),
    Color(0xFF1A5CAC),
    Color(0xFF2475C4),
    Color(0xFF3EA3E1),
    Color(0xFF8FD4ED),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final cols = (size.width / pixelSize).ceil();
    final rows = (size.height / pixelSize).ceil();
    final paint = Paint()..isAntiAlias = false;

    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < cols; x++) {
        final nx = x / max(1, cols - 1);
        final ny = y / max(1, rows - 1);

        // Flowing wave-diagonal intensity reminiscent of the Riptide art.
        double t;
        if (diagonal) {
          final wave = sin((nx * 3.1 + ny * 1.4)) * 0.14;
          t = (nx * 0.72 + (1 - ny) * 0.48 + wave) - 0.18;
        } else {
          t = (1 - ny) * 0.7 + sin(nx * 4.0) * 0.08;
        }
        t = t.clamp(0.0, 0.999);

        final scaled = t * (_ramp.length - 1);
        final idx = scaled.floor();
        final frac = scaled - idx;
        final threshold = (_bayer4[y & 3][x & 3] + 0.5) / 16.0;
        final chosen = (frac > threshold && idx + 1 < _ramp.length)
            ? idx + 1
            : idx;

        paint.color = _ramp[chosen];
        canvas.drawRect(
          Rect.fromLTWH(x * pixelSize, y * pixelSize, pixelSize, pixelSize),
          paint,
        );
      }
    }

    // Subtle dark readability scrim at the bottom edge.
    final scrim = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          const Color(0xFF080D14).withValues(alpha: 0.22),
          const Color(0xFF080D14).withValues(alpha: 0.62),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, scrim);
  }

  @override
  bool shouldRepaint(covariant _PixelDitherPainter oldDelegate) =>
      oldDelegate.pixelSize != pixelSize || oldDelegate.diagonal != diagonal;
}

/// Crisp pixel equalizer bar strip inspired by the bottom forecast bars of the
/// Glen Orrin widget, rendered in the Riptide palette.
class PixelBarStrip extends StatelessWidget {
  const PixelBarStrip({
    super.key,
    required this.values,
    this.highlightIndex = -1,
    this.height = 28,
    this.barGap = 3,
  });

  /// Normalized bar heights in `[0.0, 1.0]`.
  final List<double> values;

  /// Index rendered in luminous Riptide ice (`#D8F5F3`).
  final int highlightIndex;

  final double height;
  final double barGap;

  @override
  Widget build(BuildContext context) {
    final count = values.isEmpty ? 1 : values.length;
    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < count; i++) ...[
            if (i > 0) SizedBox(width: barGap),
            Expanded(
              child: FractionallySizedBox(
                alignment: Alignment.bottomCenter,
                heightFactor: (values.isEmpty ? 0.15 : values[i]).clamp(
                  0.14,
                  1.0,
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: i == highlightIndex
                        ? RiptideColors.ice
                        : (highlightIndex >= 0 && i < highlightIndex
                              ? RiptideColors.sky
                              : (highlightIndex >= 0
                                    ? RiptideColors.darkHairline
                                    : RiptideColors.ocean)),
                    borderRadius: BorderRadius.circular(1),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Pixel-art "GV" vault shield badge drawn strictly on a discrete integer grid.
class PixelVaultMark extends StatelessWidget {
  const PixelVaultMark({super.key, this.size = 44, this.showFrame = true});

  final double size;
  final bool showFrame;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final mark = CustomPaint(
      size: Size.square(size),
      painter: _PixelShieldPainter(),
    );
    if (!showFrame) return mark;
    return Container(
      width: size + 16,
      height: size + 16,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: RiptideColors.abyss,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: RiptideColors.ice, width: 2),
        boxShadow: [
          BoxShadow(
            color: p.shadow,
            offset: const Offset(4, 4),
            blurRadius: 0,
          ),
        ],
      ),
      child: mark,
    );
  }
}

class _PixelShieldPainter extends CustomPainter {
  // 11x11 discrete pixel shield with inner keyhole/lock notch.
  static const _grid = <String>[
    '..XXXXXXX..',
    '.XOOOOOOOX.',
    'XOOSSSSSOOX',
    'XOSSIIISSOX',
    'XOSSIOISSOX',
    'XOSSIIISSOX',
    'XOSSSOOSSOX',
    '.XOSSSSSOX.',
    '..XOOOOOX..',
    '...XOOOX...',
    '....XXX....',
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final cellW = size.width / 11;
    final cellH = size.height / 11;
    final paint = Paint()..isAntiAlias = false;

    for (var y = 0; y < _grid.length; y++) {
      final row = _grid[y];
      for (var x = 0; x < row.length; x++) {
        switch (row[x]) {
          case 'X':
            paint.color = RiptideColors.ice;
          case 'O':
            paint.color = RiptideColors.royal;
          case 'S':
            paint.color = RiptideColors.sky;
          case 'I':
            paint.color = RiptideColors.ice;
          default:
            continue;
        }
        canvas.drawRect(
          Rect.fromLTWH(x * cellW, y * cellH, cellW + 0.3, cellH + 0.3),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
