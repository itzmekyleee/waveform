import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../providers/library_provider.dart';
import '../utils/library_tools.dart';
import '../widgets/app_toast.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/subscreen_header.dart';

class ExcludedFoldersScreen extends StatefulWidget {
  const ExcludedFoldersScreen({super.key});

  @override
  State<ExcludedFoldersScreen> createState() => _ExcludedFoldersScreenState();
}

class _ExcludedFoldersScreenState extends State<ExcludedFoldersScreen> {
  bool _loaded = false;
  bool _loadingFolders = true;
  bool _busy = false;
  Map<String, int> _detected = {};
  String? _loadError;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      _loadFolders();
    }
  }

  Future<void> _loadFolders() async {
    final library = context.read<LibraryProvider>();
    try {
      final counts = await library.detectMusicFoldersWithCounts();
      if (!mounted) return;
      setState(() {
        _detected = counts;
        _loadingFolders = false;
        _loadError = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingFolders = false;
        _loadError = 'Could not inspect device folders.';
      });
    }
  }

  String _folderName(String folder) {
    final normalized = normalizeLibraryPath(folder);
    final index = normalized.lastIndexOf('/');
    return index >= 0 && index < normalized.length - 1
        ? normalized.substring(index + 1)
        : normalized;
  }

  Future<void> _setExcluded(
    LibraryProvider library,
    String folder,
    bool exclude,
  ) async {
    if (_busy) return;
    final updated = Set<String>.from(library.excludedFolders);
    final normalized = normalizeLibraryPath(folder);
    if (exclude) {
      updated.add(normalized);
    } else {
      updated.remove(normalized);
    }
    await _applyExcludedFolders(
      library,
      updated.toList(),
      message: exclude
          ? 'Excluded ${_folderName(folder)}'
          : 'Included ${_folderName(folder)}',
    );
  }

  Future<void> _restoreAll(LibraryProvider library) async {
    if (_busy) return;
    await _applyExcludedFolders(
      library,
      const [],
      message: 'All folders are included again',
    );
  }

  Future<void> _applyExcludedFolders(
    LibraryProvider library,
    List<String> folders, {
    required String message,
  }) async {
    setState(() => _busy = true);
    try {
      await library.setExcludedFolders(folders);
      await library.scanLibrary();
      if (!mounted) return;
      showAppToast(
        context,
        message,
        icon: Icons.check_rounded,
        severity: ToastSeverity.success,
      );
    } catch (_) {
      if (!mounted) return;
      showAppToast(
        context,
        'Could not update library folders',
        icon: Icons.error_outline_rounded,
        severity: ToastSeverity.error,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreHidden(LibraryProvider library) async {
    if (_busy) return;
    final count = library.ignoredPaths.length;
    final confirmed = await showWaveformConfirmDialog(
      context,
      title: 'Restore $count hidden track${count == 1 ? '' : 's'}?',
      message:
          'Waveform will rescan your device and include tracks you previously '
          'removed from the library.',
      confirmLabel: 'Restore',
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      await library.restoreHiddenSongs();
      if (!mounted) return;
      showAppToast(
        context,
        'Hidden tracks restored',
        icon: Icons.restore_rounded,
        severity: ToastSeverity.success,
      );
    } catch (_) {
      if (!mounted) return;
      showAppToast(
        context,
        'Could not restore hidden tracks',
        icon: Icons.error_outline_rounded,
        severity: ToastSeverity.error,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final library = context.watch<LibraryProvider>();
    final excluded = library.excludedFolders.toSet();
    final folders = <String>{..._detected.keys, ...excluded}.toList()..sort();

    return Scaffold(
      backgroundColor: scheme.surface,
      body: SafeArea(
        child: Column(
          children: [
            SubscreenHeader(
              title: 'Excluded Folders',
              subtitle: _busy
                  ? 'Updating library…'
                  : '${excluded.length} excluded • '
                        '${library.allSongs.length} songs in library',
              trailing: excluded.isEmpty
                  ? null
                  : TextButton(
                      onPressed: _busy ? null : () => _restoreAll(library),
                      style: TextButton.styleFrom(
                        foregroundColor: scheme.primary,
                        visualDensity: VisualDensity.compact,
                      ),
                      child: const Text('Include all'),
                    ),
            ),
            if (_busy)
              LinearProgressIndicator(
                minHeight: 2,
                color: scheme.primary,
                backgroundColor: Colors.transparent,
              ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
                physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                children: [
                  _InfoBanner(
                    icon: Icons.folder_off_rounded,
                    text:
                        'Choose folders to leave out of Waveform. Excluded '
                        'files are skipped during scans and nothing is deleted '
                        'from your device.',
                    color: isDark
                        ? const Color(0xFF9FB0E8)
                        : const Color(0xFF314888),
                  ),
                  if (library.ignoredPaths.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _HiddenTracksCard(
                      count: library.ignoredPaths.length,
                      busy: _busy,
                      onRestore: () => _restoreHidden(library),
                    ),
                  ],
                  const SizedBox(height: 18),
                  const _SectionLabel('Music folders'),
                  const SizedBox(height: 8),
                  if (_loadingFolders)
                    const _FoldersLoadingCard()
                  else if (_loadError != null)
                    _FoldersMessageCard(message: _loadError!)
                  else if (folders.isEmpty)
                    const _FoldersMessageCard(
                      message:
                          'No music folders were found yet. Scan your library '
                          'first, then come back to exclude folders.',
                    )
                  else
                    _FolderListCard(
                      folders: folders,
                      counts: _detected,
                      excluded: excluded,
                      busy: _busy,
                      folderName: _folderName,
                      onChanged: (folder, exclude) =>
                          _setExcluded(library, folder, exclude),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String label;

  const _SectionLabel(this.label);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 11,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 7),
          Text(
            label.toUpperCase(),
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.1,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoBanner extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;

  const _InfoBanner({
    required this.icon,
    required this.text,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.1 : 0.07),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: color.withValues(alpha: isDark ? 0.22 : 0.16),
          width: 0.7,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HiddenTracksCard extends StatelessWidget {
  final int count;
  final bool busy;
  final VoidCallback onRestore;

  const _HiddenTracksCard({
    required this.count,
    required this.busy,
    required this.onRestore,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 11, 10, 11),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131419) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.07)
              : Colors.black.withValues(alpha: 0.06),
          width: 0.7,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: const Color(0xFFE0C25A).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(
              Icons.visibility_off_rounded,
              size: 18,
              color: Color(0xFFE0C25A),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$count hidden track${count == 1 ? '' : 's'}',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Tracks removed from the library during cleanup',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: busy ? null : onRestore,
            style: TextButton.styleFrom(
              foregroundColor: scheme.primary,
              visualDensity: VisualDensity.compact,
            ),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
  }
}

class _FoldersLoadingCard extends StatelessWidget {
  const _FoldersLoadingCard();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131419) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.07)
              : Colors.black.withValues(alpha: 0.06),
          width: 0.7,
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: scheme.primary,
            ),
          ),
          const SizedBox(width: 12),
          Text(
            'Looking for music folders…',
            style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _FoldersMessageCard extends StatelessWidget {
  final String message;

  const _FoldersMessageCard({required this.message});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131419) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.07)
              : Colors.black.withValues(alpha: 0.06),
          width: 0.7,
        ),
      ),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 13,
          height: 1.4,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _FolderListCard extends StatelessWidget {
  final List<String> folders;
  final Map<String, int> counts;
  final Set<String> excluded;
  final bool busy;
  final String Function(String folder) folderName;
  final void Function(String folder, bool exclude) onChanged;

  const _FolderListCard({
    required this.folders,
    required this.counts,
    required this.excluded,
    required this.busy,
    required this.folderName,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131419) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.07)
              : Colors.black.withValues(alpha: 0.06),
          width: 0.7,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.05),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Column(
          children: [
            for (var i = 0; i < folders.length; i++)
              _FolderTile(
                folder: folders[i],
                name: folderName(folders[i]),
                count: counts[folders[i]] ?? 0,
                excluded: excluded.contains(normalizeLibraryPath(folders[i])),
                busy: busy,
                showDivider: i < folders.length - 1,
                onChanged: (value) => onChanged(folders[i], value),
              ),
          ],
        ),
      ),
    );
  }
}

class _FolderTile extends StatelessWidget {
  final String folder;
  final String name;
  final int count;
  final bool excluded;
  final bool busy;
  final bool showDivider;
  final ValueChanged<bool> onChanged;

  const _FolderTile({
    required this.folder,
    required this.name,
    required this.count,
    required this.excluded,
    required this.busy,
    required this.showDivider,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? const Color(0xFF9FB0E8) : const Color(0xFF314888);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: busy
            ? null
            : () {
                HapticFeedback.selectionClick();
                onChanged(!excluded);
              },
        child: Container(
          padding: const EdgeInsets.fromLTRB(13, 11, 10, 11),
          decoration: BoxDecoration(
            border: showDivider
                ? Border(
                    bottom: BorderSide(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.05)
                          : Colors.black.withValues(alpha: 0.04),
                      width: 0.5,
                    ),
                  )
                : null,
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: (excluded ? scheme.onSurfaceVariant : accent)
                      .withValues(alpha: isDark ? 0.14 : 0.1),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  excluded ? Icons.folder_off_rounded : Icons.folder_rounded,
                  size: 18,
                  color: excluded ? scheme.onSurfaceVariant : accent,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$count track${count == 1 ? '' : 's'} • $folder',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _FolderSwitch(
                value: excluded,
                enabled: !busy,
                onChanged: onChanged,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FolderSwitch extends StatelessWidget {
  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  const _FolderSwitch({
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      toggled: value,
      child: GestureDetector(
        onTap: enabled
            ? () {
                HapticFeedback.selectionClick();
                onChanged(!value);
              }
            : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          width: 46,
          height: 28,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: value
                ? scheme.primary
                : (isDark ? const Color(0xFF2B2C31) : const Color(0xFFE3E3E8)),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: value
                  ? scheme.primary
                  : (isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : Colors.black.withValues(alpha: 0.06)),
              width: 0.6,
            ),
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 23,
              height: 23,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.22),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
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
