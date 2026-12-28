import 'package:flutter/material.dart';

import '../services/embedding_service.dart';
import '../services/vault_analyzer_service.dart';
import '../theme/app_theme.dart';
import '../widgets/pixel_ui.dart';
import 'documents_screen.dart';
import 'websites_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int tabIndex = 0;

  final screens = [DocumentsScreen(), WebsitesScreen()];

  @override
  void initState() {
    super.initState();
    EmbeddingService.instance.loadSavedChoice();
    EmbeddingService.instance.warmup();
    // Automatically run the internal document/card analyzer once every 24h.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      VaultAnalyzerService.instance.maybeRunDaily();
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      backgroundColor: p.canvas,
      body: IndexedStack(index: tabIndex, children: screens),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: p.surface,
          border: Border(top: BorderSide(color: p.border, width: 2)),
        ),
        child: NavigationBar(
          selectedIndex: tabIndex,
          onDestinationSelected: (i) => setState(() => tabIndex = i),
          elevation: 0,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.folder_outlined),
              selectedIcon: Icon(Icons.folder),
              label: 'Documents',
            ),
            NavigationDestination(
              icon: Icon(Icons.language_outlined),
              selectedIcon: Icon(Icons.language),
              label: 'Portals',
            ),
          ],
        ),
      ),
    );
  }
}

/// Riptide pixel-art dashboard header with live vault stats, category bar
/// strip, and internal daily/manual analyzer controls.
class DashboardHeader extends StatelessWidget {
  const DashboardHeader({
    super.key,
    required this.totalDocs,
    required this.cardsCount,
    required this.lastAdded,
    required this.barValues,
    required this.highlightBarIndex,
    required this.onRunAnalyzer,
    required this.onToggleAutoDaily,
  });

  final int totalDocs;
  final int cardsCount;
  final DateTime? lastAdded;
  final List<double> barValues;
  final int highlightBarIndex;
  final VoidCallback onRunAnalyzer;
  final VoidCallback onToggleAutoDaily;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Pixel-dithered Riptide hero banner ───────────────────────
            PixelDitherBanner(
              pixelSize: 4,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const PixelVaultMark(size: 32, showFrame: false),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'DOC_APP',
                                style: TextStyle(
                                  fontFamily: 'Poppins',
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  color: RiptideColors.ice,
                                  height: 1.1,
                                  letterSpacing: 0.8,
                                ),
                              ),
                              Text(
                                _greeting(),
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 11,
                                  color: RiptideColors.ice.withValues(
                                    alpha: 0.78,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        // Big crisp pixel-style counter inspired by "14°"
                        Text(
                          totalDocs.toString().padLeft(2, '0'),
                          style: const TextStyle(
                            fontFamily: 'Poppins',
                            fontSize: 38,
                            fontWeight: FontWeight.w800,
                            color: RiptideColors.ice,
                            height: 1.0,
                            letterSpacing: 1,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        _pill('CARDS', cardsCount.toString()),
                        const SizedBox(width: 8),
                        _pill(
                          'LAST ADDED',
                          lastAdded == null ? '—' : _relative(lastAdded!),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    PixelBarStrip(
                      values: barValues,
                      highlightIndex: highlightBarIndex,
                      height: 26,
                      barGap: 4,
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _axisLabel('CARDS'),
                        _axisLabel('ID'),
                        _axisLabel('TAX'),
                        _axisLabel('EDU'),
                        _axisLabel('VEH'),
                        _axisLabel('OTH'),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 10),

            // ── Internal Auto-Analyzer strip ─────────────────────────────
            ValueListenableBuilder<AnalysisProgress>(
              valueListenable: VaultAnalyzerService.instance.progress,
              builder: (context, prog, _) {
                final svc = VaultAnalyzerService.instance;
                final lastRun = svc.lastRunAt;
                final summary =
                    prog.lastReport?.summary ??
                    svc.lastSummary ??
                    (totalDocs == 0
                        ? 'Add a document to start auto-fixing'
                        : 'Ready to audit cards & IDs');
                final statusText = prog.running
                    ? 'ANALYZING ${prog.current + 1}/${prog.total}: ${prog.currentTitle}'
                    : summary;

                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: p.border, width: 2),
                    boxShadow: [
                      BoxShadow(
                        color: p.shadow,
                        offset: const Offset(3, 3),
                        blurRadius: 0,
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            prog.running
                                ? Icons.autorenew
                                : Icons.auto_fix_high_outlined,
                            size: 18,
                            color: p.accent,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  prog.running
                                      ? 'INTERNAL ANALYZER'
                                      : 'INTERNAL ANALYZER${lastRun != null ? ' • ${_relative(lastRun)}' : ''}',
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: p.accent,
                                    letterSpacing: 1.2,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  statusText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 11,
                                    color: p.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          // Daily auto-run toggle badge
                          GestureDetector(
                            onTap: onToggleAutoDaily,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: svc.autoDailyEnabled
                                    ? RiptideColors.ocean
                                    : p.surfaceAlt,
                                borderRadius: BorderRadius.circular(3),
                                border: Border.all(color: p.border, width: 1.5),
                              ),
                              child: Text(
                                svc.autoDailyEnabled ? 'DAILY' : 'OFF',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                  color: svc.autoDailyEnabled
                                      ? RiptideColors.ice
                                      : p.faint,
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          // Manual run button
                          GestureDetector(
                            onTap: prog.running ? null : onRunAnalyzer,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: prog.running ? p.hairline : p.accent,
                                borderRadius: BorderRadius.circular(3),
                                border: Border.all(
                                  color: prog.running ? p.border : p.highlight,
                                  width: 1.5,
                                ),
                              ),
                              child: Text(
                                prog.running ? '...' : 'FIX ALL',
                                style: TextStyle(
                                  fontFamily: 'Poppins',
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: prog.running ? p.faint : p.onAccent,
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (prog.running) ...[
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(
                            value: prog.total > 0 ? prog.fraction : null,
                            minHeight: 5,
                            backgroundColor: p.hairline,
                            valueColor: const AlwaysStoppedAnimation(
                              RiptideColors.ice,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _pill(String label, String value) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: RiptideColors.abyss.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(3),
      border: Border.all(
        color: RiptideColors.ice.withValues(alpha: 0.35),
        width: 1,
      ),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$label ',
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 9,
            fontWeight: FontWeight.w700,
            color: RiptideColors.ice.withValues(alpha: 0.72),
            letterSpacing: 0.8,
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            fontFamily: 'Poppins',
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: RiptideColors.ice,
          ),
        ),
      ],
    ),
  );

  Widget _axisLabel(String label) => Text(
    label,
    style: TextStyle(
      fontFamily: 'Inter',
      fontSize: 8.5,
      fontWeight: FontWeight.w700,
      color: RiptideColors.ice.withValues(alpha: 0.74),
      letterSpacing: 0.6,
    ),
  );

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  String _relative(DateTime dt) {
    final d = DateTime.now().difference(dt);
    if (d.inMinutes < 1) return 'just now';
    if (d.inMinutes < 60) return '${d.inMinutes}m ago';
    if (d.inHours < 24) return '${d.inHours}h ago';
    return '${d.inDays}d ago';
  }
}
