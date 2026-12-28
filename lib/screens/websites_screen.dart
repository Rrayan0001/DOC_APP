import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/vault_store.dart';
import '../theme/app_theme.dart';
import 'settings_screen.dart';

// Riptide accent cycle for portal tiles.
const _accentColors = [
  RiptideColors.sky,
  RiptideColors.ice,
  RiptideColors.ocean,
  RiptideColors.royal,
  Color(0xFF66C5E8),
];

class WebsitesScreen extends StatefulWidget {
  const WebsitesScreen({super.key});

  @override
  State<WebsitesScreen> createState() => _WebsitesScreenState();
}

class _WebsitesScreenState extends State<WebsitesScreen> {
  final box = VaultStore.sites;

  Future<void> openSite(String url) async {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  void addSite() {
    final nameController = TextEditingController();
    final urlController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) {
        final p = context.palette;
        return Dialog(
          backgroundColor: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: p.surface,
              border: Border.all(color: p.border, width: 2),
              borderRadius: BorderRadius.circular(4),
              boxShadow: [
                BoxShadow(
                  color: p.shadow,
                  offset: const Offset(4, 4),
                  blurRadius: 0,
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ADD PORTAL',
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 16),
                _PixelTextField(controller: nameController, hint: 'Name'),
                const SizedBox(height: 10),
                _PixelTextField(controller: urlController, hint: 'Link (URL)'),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        child: Text(
                          'CANCEL',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: p.muted,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () {
                        var name = nameController.text.trim();
                        var url = urlController.text.trim();
                        if (name.isEmpty || url.isEmpty) return;
                        if (!url.startsWith('http')) url = 'https://$url';
                        box.add({'name': name, 'url': url});
                        Navigator.pop(context);
                        setState(() {});
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: p.accent,
                          border: Border.all(color: p.highlight, width: 1.5),
                          borderRadius: BorderRadius.circular(4),
                          boxShadow: [
                            BoxShadow(
                              color: p.shadow,
                              offset: const Offset(3, 3),
                              blurRadius: 0,
                            ),
                          ],
                        ),
                        child: Text(
                          'SAVE',
                          style: TextStyle(
                            fontFamily: 'Poppins',
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: p.onAccent,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _favicon(String url) {
    final host = Uri.tryParse(url)?.host ?? '';
    return 'https://www.google.com/s2/favicons?domain=$host&sz=128';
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
        title: Text(
          'PORTALS',
          style: TextStyle(
            fontFamily: 'Poppins',
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: p.ink,
            letterSpacing: 2,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Settings & Backup',
            icon: Icon(Icons.settings_outlined, color: p.ink),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ).then((_) => setState(() {})),
          ),
          IconButton(
            icon: Icon(
              Theme.of(context).brightness == Brightness.dark
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
              color: p.ink,
            ),
            onPressed: () {
              themeModeNotifier.value =
                  Theme.of(context).brightness == Brightness.dark
                  ? ThemeMode.light
                  : ThemeMode.dark;
            },
          ),
        ],
      ),
      body: box.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.public, size: 52, color: p.accent),
                  const SizedBox(height: 16),
                  Text(
                    'NO PORTALS YET',
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: p.ink,
                      letterSpacing: 1.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Tap + to add your first portal',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      color: p.muted,
                    ),
                  ),
                  const SizedBox(height: 22),
                  GestureDetector(
                    onTap: addSite,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 26,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: p.accent,
                        border: Border.all(color: p.highlight, width: 2),
                        borderRadius: BorderRadius.circular(4),
                        boxShadow: [
                          BoxShadow(
                            color: p.shadow,
                            offset: const Offset(3, 3),
                            blurRadius: 0,
                          ),
                        ],
                      ),
                      child: Text(
                        '+ ADD PORTAL',
                        style: TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: p.onAccent,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            )
          : GridView.builder(
              padding: const EdgeInsets.all(16),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.08,
              ),
              itemCount: box.length,
              itemBuilder: (context, index) {
                final site = box.getAt(index) as Map;
                final name = site['name'] as String;
                final url = site['url'] as String;
                final accent = _accentColors[index % _accentColors.length];
                return _SiteTile(
                  name: name,
                  url: url,
                  accent: accent,
                  favicon: _favicon(url),
                  onTap: () => openSite(url),
                  onDelete: () {
                    box.deleteAt(index);
                    setState(() {});
                  },
                );
              },
            ),
      floatingActionButton: GestureDetector(
        onTap: addSite,
        child: Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(
            color: p.accent,
            border: Border.all(color: p.highlight, width: 2),
            borderRadius: BorderRadius.circular(4),
            boxShadow: [
              BoxShadow(
                color: p.shadow,
                offset: const Offset(4, 4),
                blurRadius: 0,
              ),
            ],
          ),
          child: Icon(Icons.add, color: p.onAccent, size: 26),
        ),
      ),
    );
  }
}

class _SiteTile extends StatelessWidget {
  const _SiteTile({
    required this.name,
    required this.url,
    required this.accent,
    required this.favicon,
    required this.onTap,
    required this.onDelete,
  });

  final String name;
  final String url;
  final Color accent;
  final String favicon;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GestureDetector(
      onTap: onTap,
      onLongPress: onDelete,
      child: Container(
        decoration: BoxDecoration(
          color: p.surface,
          border: Border.all(color: p.border, width: 2),
          borderRadius: BorderRadius.circular(4),
          boxShadow: [
            BoxShadow(
              color: p.shadow,
              offset: const Offset(3, 3),
              blurRadius: 0,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 6, color: accent),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: p.surfaceAlt,
                              border: Border.all(color: p.border, width: 1.5),
                              borderRadius: BorderRadius.circular(3),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(2),
                              child: CachedNetworkImage(
                                imageUrl: favicon,
                                width: 38,
                                height: 38,
                                fit: BoxFit.contain,
                                errorWidget: (context, url, error) => Icon(
                                  Icons.public,
                                  color: p.ink,
                                  size: 20,
                                ),
                              ),
                            ),
                          ),
                          const Spacer(),
                          GestureDetector(
                            onTap: onDelete,
                            child: Container(
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                color: p.danger.withValues(alpha: 0.16),
                                border: Border.all(
                                  color: p.danger,
                                  width: 1.5,
                                ),
                                borderRadius: BorderRadius.circular(3),
                              ),
                              child: Icon(
                                Icons.close,
                                size: 13,
                                color: p.danger,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: p.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        Uri.tryParse(url)?.host ?? url,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 10.5,
                          color: p.faint,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PixelTextField extends StatelessWidget {
  const _PixelTextField({required this.controller, required this.hint});

  final TextEditingController controller;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return TextField(
      controller: controller,
      style: TextStyle(
        fontFamily: 'Poppins',
        fontSize: 14,
        color: p.ink,
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 13,
          color: p.faint,
        ),
        filled: true,
        fillColor: p.surfaceAlt,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: BorderSide(color: p.border, width: 2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: BorderSide(color: p.accent, width: 2),
        ),
      ),
    );
  }
}
