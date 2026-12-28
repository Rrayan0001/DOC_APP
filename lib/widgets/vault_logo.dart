import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

class VaultLogo extends StatelessWidget {
  const VaultLogo({super.key, this.size = 96, this.glow = true});

  final double size;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final shield = SvgPicture.asset(
      'assets/logo/govvault_shield.svg',
      width: size,
      height: size,
    );
    if (!glow) return shield;
    return Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: size * 1.35,
          height: size * 1.35,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                const Color(0xFF3EA3E1).withValues(alpha: 0.35),
                const Color(0xFF3EA3E1).withValues(alpha: 0.0),
              ],
            ),
          ),
        ),
        shield,
      ],
    );
  }
}

class VaultLogoMono extends StatelessWidget {
  const VaultLogoMono({super.key, this.size = 28, this.color = Colors.white});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      'assets/logo/govvault_shield_mono.svg',
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    );
  }
}
