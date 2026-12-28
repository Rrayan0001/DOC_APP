import 'dart:io';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../theme/app_theme.dart';

/// In-app document viewer. PDFs are rendered with pdfrx, images with a
/// pinch-to-zoom viewer. Keeps documents inside the vault instead of handing
/// them to external apps.
class FileViewerScreen extends StatefulWidget {
  const FileViewerScreen({super.key, required this.title, required this.paths});

  final String title;
  final List<String> paths;

  @override
  State<FileViewerScreen> createState() => _FileViewerScreenState();
}

class _FileViewerScreenState extends State<FileViewerScreen> {
  late final List<String> pages;
  int current = 0;

  static bool isPdf(String path) => path.toLowerCase().endsWith('.pdf');

  @override
  void initState() {
    super.initState();
    pages = widget.paths
        .where((p) => p.isNotEmpty && File(p).existsSync())
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.palette.canvas,
      appBar: AppBar(
        backgroundColor: context.palette.surface,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(2),
          child: Container(height: 2, color: context.palette.border),
        ),
        leading: Padding(
          padding: const EdgeInsets.all(10),
          child: GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              decoration: BoxDecoration(
                color: context.palette.surfaceAlt,
                border: Border.all(color: context.palette.border, width: 2),
                borderRadius: BorderRadius.circular(4),
                boxShadow: [
                  BoxShadow(
                    color: context.palette.shadow,
                    offset: const Offset(2, 2),
                    blurRadius: 0,
                  ),
                ],
              ),
              child: Icon(
                Icons.arrow_back,
                color: context.palette.ink,
                size: 18,
              ),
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
                color: context.palette.ink,
              ),
            ),
            if (pages.length > 1)
              Text(
                'File ${current + 1} of ${pages.length}',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 10,
                  color: context.palette.muted,
                ),
              ),
          ],
        ),
      ),
      body: pages.isEmpty ? _missing() : _body(),
    );
  }

  Widget _body() {
    // PDFs scroll their own pages, so swiping between files must not fight
    // the PDF viewer's own horizontal pan: use explicit prev/next controls.
    if (pages.any(isPdf)) {
      return Column(
        children: [
          Expanded(
            child: IndexedStack(
              index: current,
              children: [for (final p in pages) _pageView(p)],
            ),
          ),
          if (pages.length > 1) _pagerRow(),
          SizedBox(height: 12),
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
      color: Colors.black,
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
      color: Colors.black,
      child: PdfViewer.file(
        path,
        params: PdfViewerParams(backgroundColor: Colors.grey.shade800),
      ),
    );
  }

  Widget _pagerRow() {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 16),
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
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              '${current + 1} / ${pages.length}',
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: context.palette.ink,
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
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('📄', style: TextStyle(fontSize: 48)),
          SizedBox(height: 12),
          Text(
            'FILE NOT FOUND',
            style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: context.palette.muted,
              letterSpacing: 1,
            ),
          ),
        ],
      ),
    );
  }
}
