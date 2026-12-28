import 'dart:io';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../services/file_crypto_service.dart';
import '../theme/app_theme.dart';

/// In-app document viewer that transparently decrypts `.enc` vault files into
/// temporary memory/cache for display and cleans them up on demand.
class FileViewerScreen extends StatefulWidget {
  const FileViewerScreen({super.key, required this.title, required this.paths});

  final String title;
  final List<String> paths;

  @override
  State<FileViewerScreen> createState() => _FileViewerScreenState();
}

class _FileViewerScreenState extends State<FileViewerScreen> {
  List<String> pages = [];
  bool loading = true;
  int current = 0;

  static bool isPdf(String path) {
    final lower = path.toLowerCase();
    return lower.endsWith('.pdf') || lower.endsWith('.pdf.enc');
  }

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  Future<void> _prepare() async {
    final resolved = <String>[];
    for (final p in widget.paths) {
      if (p.isEmpty || !File(p).existsSync()) continue;
      final readable = await FileCryptoService.materializeForRead(p);
      resolved.add(readable);
    }
    if (!mounted) return;
    setState(() {
      pages = resolved;
      loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      backgroundColor: p.canvas,
      appBar: AppBar(
        backgroundColor: p.surface,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(2),
          child: Container(height: 2, color: p.border),
        ),
        leading: Padding(
          padding: const EdgeInsets.all(10),
          child: GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              decoration: BoxDecoration(
                color: p.surfaceAlt,
                border: Border.all(color: p.border, width: 2),
                borderRadius: BorderRadius.circular(4),
                boxShadow: [
                  BoxShadow(
                    color: p.shadow,
                    offset: const Offset(2, 2),
                    blurRadius: 0,
                  ),
                ],
              ),
              child: Icon(Icons.arrow_back, color: p.ink, size: 18),
            ),
          ),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: p.ink,
              ),
            ),
            if (pages.length > 1)
              Text(
                'File ${current + 1} of ${pages.length}',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 10,
                  color: p.muted,
                ),
              ),
          ],
        ),
      ),
      body: loading
          ? Center(
              child: CircularProgressIndicator(color: p.accent, strokeWidth: 3),
            )
          : (pages.isEmpty ? _missing() : _body()),
    );
  }

  Widget _body() {
    if (pages.any(isPdf)) {
      return Column(
        children: [
          Expanded(
            child: IndexedStack(
              index: current,
              children: [for (final path in pages) _pageView(path)],
            ),
          ),
          if (pages.length > 1) _pagerRow(),
          const SizedBox(height: 12),
        ],
      );
    }
    return PageView.builder(
      itemCount: pages.length,
      onPageChanged: (i) => setState(() => current = i),
      itemBuilder: (_, i) => _imagePage(pages[i]),
    );
  }

  Widget _pageView(String path) =>
      isPdf(path) ? _pdfPage(path) : _imagePage(path);

  Widget _imagePage(String path) {
    return Container(
      color: RiptideColors.abyss,
      child: InteractiveViewer(
        maxScale: 5,
        child: Center(
          child: Image.file(
            File(path),
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => _missing(),
          ),
        ),
      ),
    );
  }

  Widget _pdfPage(String path) {
    return Container(
      color: RiptideColors.abyss,
      child: PdfViewer.file(
        path,
        params: const PdfViewerParams(backgroundColor: Color(0xFF0D1622)),
      ),
    );
  }

  Widget _pagerRow() {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _pagerButton(
            icon: Icons.chevron_left,
            enabled: current > 0,
            onTap: () => setState(
              () => current = (current - 1).clamp(0, pages.length - 1),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              '${current + 1} / ${pages.length}',
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: p.ink,
              ),
            ),
          ),
          _pagerButton(
            icon: Icons.chevron_right,
            enabled: current < pages.length - 1,
            onTap: () => setState(
              () => current = (current + 1).clamp(0, pages.length - 1),
            ),
          ),
        ],
      ),
    );
  }

  Widget _pagerButton({
    required IconData icon,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    final p = context.palette;
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: enabled ? p.accent : p.hairline,
          border: Border.all(color: enabled ? p.highlight : p.border, width: 2),
          borderRadius: BorderRadius.circular(4),
          boxShadow: enabled
              ? [
                  BoxShadow(
                    color: p.shadow,
                    offset: const Offset(3, 3),
                    blurRadius: 0,
                  ),
                ]
              : [],
        ),
        child: Icon(icon, size: 20, color: enabled ? p.onAccent : p.faint),
      ),
    );
  }

  Widget _missing() {
    final p = context.palette;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.description_outlined, size: 48, color: p.faint),
          const SizedBox(height: 12),
          Text(
            'FILE NOT FOUND',
            style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: p.muted,
              letterSpacing: 1,
            ),
          ),
        ],
      ),
    );
  }
}
