import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../models/lyrics_model.dart';
import '../models/song_model.dart';
import '../providers/player_provider.dart';
import '../services/file_transfer_service.dart';
import '../services/lyrics_service.dart';
import '../services/storage_service.dart';
import '../utils/constants.dart';
import 'app_toast.dart';
import 'glass_surface.dart';
import 'lyrics_controls.dart';
import 'lyrics_search_sheet.dart';

class LyricsView extends StatefulWidget {
  final Song song;
  final VoidCallback? onBack;
  final String backLabel;
  final EdgeInsets padding;

  const LyricsView({
    super.key,
    required this.song,
    this.onBack,
    this.backLabel = 'Now Playing',
    this.padding = EdgeInsets.zero,
  });

  @override
  State<LyricsView> createState() => _LyricsViewState();
}

enum _LyricsErrorKind { notFound, failed }

class _LyricsViewState extends State<LyricsView> {
  LyricsService? _service;
  bool _initialized = false;
  LyricsDocument? _document;
  LyricsCacheEntry? _entry;
  bool _loading = true;
  bool _busy = false;
  bool _fromCache = false;
  _LyricsErrorKind? _errorKind;
  String? _errorMessage;
  int _requestId = 0;
  double _fontSize = AppConstants.lyricsDefaultFontSize;
  int _offsetMs = 0;
  int _active = -1;
  bool _needsInitialScroll = true;
  List<GlobalKey> _lineKeys = const [];
  final ScrollController _scroll = ScrollController();
  StreamSubscription<Duration>? _positionSub;
  PlayerProvider? _player;
  Duration _position = Duration.zero;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final storage = context.read<StorageService>();
    _service = LyricsService(storage);
    _fontSize = storage.lyricsFontSize;
    final player = context.read<PlayerProvider>();
    _player = player;
    _position = player.position;
    _positionSub = player.audioHandler.player.positionStream.listen(
      _handlePlayerPosition,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  @override
  void didUpdateWidget(covariant LyricsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.song.id != widget.song.id ||
        oldWidget.song.filePath != widget.song.filePath ||
        oldWidget.song.contentUri != widget.song.contentUri) {
      _requestId++;
      _document = null;
      _entry = null;
      _loading = true;
      _busy = false;
      _fromCache = false;
      _errorKind = null;
      _errorMessage = null;
      _offsetMs = 0;
      _active = -1;
      _needsInitialScroll = true;
      _lineKeys = const [];
      _position = _player?.position ?? Duration.zero;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scroll.hasClients) _scroll.jumpTo(0);
      });
      _load();
    }
  }

  @override
  void dispose() {
    _positionSub?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  int _activeIndexFor(Duration position) {
    final document = _document;
    if (document == null || !document.hasSyncedLines) return -1;
    return document.activeLineIndex(position, userOffsetMs: _offsetMs);
  }

  void _handlePlayerPosition(Duration position) {
    if (!mounted) return;
    _position = position;
    final next = _activeIndexFor(position);
    if (next == _active) return;
    setState(() => _active = next);
    if (next >= 0) {
      final jump = _needsInitialScroll;
      _needsInitialScroll = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrollToActiveLine(next, jump: jump);
      });
    }
  }

  Future<void> _load({bool forceOnline = false}) async {
    final service = _service;
    if (service == null) return;
    final requestId = ++_requestId;
    if (mounted) {
      if (_document == null) {
        if (!_loading || _errorKind != null || _busy) {
          setState(() {
            _loading = true;
            _busy = false;
            _errorKind = null;
            _errorMessage = null;
          });
        }
      } else if (forceOnline) {
        setState(() => _busy = true);
      }
    }

    try {
      final result = await service.load(widget.song, forceOnline: forceOnline);
      if (!mounted || requestId != _requestId) return;
      if (result.status == LyricsLoadStatus.loaded && result.document != null) {
        _applyLoaded(result);
        return;
      }

      if (_document != null) {
        setState(() => _busy = false);
        final notFound = result.status == LyricsLoadStatus.notFound;
        showAppToast(
          context,
          notFound
              ? 'No new lyrics found online'
              : (result.message ?? 'Could not refresh lyrics'),
          icon: notFound
              ? Icons.search_off_rounded
              : Icons.error_outline_rounded,
          severity: ToastSeverity.warning,
        );
        return;
      }

      setState(() {
        _loading = false;
        _busy = false;
        _errorKind = result.status == LyricsLoadStatus.notFound
            ? _LyricsErrorKind.notFound
            : _LyricsErrorKind.failed;
        _errorMessage = result.message;
      });
    } catch (_) {
      if (!mounted || requestId != _requestId) return;
      if (_document != null) {
        setState(() => _busy = false);
        showAppToast(
          context,
          'Could not refresh lyrics',
          icon: Icons.error_outline_rounded,
          severity: ToastSeverity.warning,
        );
        return;
      }
      setState(() {
        _loading = false;
        _busy = false;
        _errorKind = _LyricsErrorKind.failed;
        _errorMessage = "Couldn't load lyrics.";
      });
    }
  }

  void _applyLoaded(LyricsLoadResult result) {
    final document = result.document;
    if (document == null) return;
    final offsetMs = result.entry?.offsetMs ?? 0;
    final active = document.hasSyncedLines
        ? document.activeLineIndex(_position, userOffsetMs: offsetMs)
        : -1;
    setState(() {
      _document = document;
      _entry = result.entry;
      _offsetMs = offsetMs;
      _fromCache = result.fromCache;
      _loading = false;
      _busy = false;
      _errorKind = null;
      _errorMessage = null;
      _active = active;
      _needsInitialScroll = true;
      _lineKeys = List<GlobalKey>.generate(
        document.lines.length,
        (_) => GlobalKey(),
      );
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_active >= 0) {
        _needsInitialScroll = false;
        _scrollToActiveLine(_active, jump: true);
      } else if (_scroll.hasClients) {
        _scroll.jumpTo(0);
      }
    });
  }

  Future<void> _pickLrc() async {
    if (_busy) return;
    try {
      final file = await FileTransferService.pickTextFile(
        dialogTitle: 'Choose a .lrc lyrics file',
      );
      if (file == null || !mounted) return;
      final service = _service;
      if (service == null) return;
      final result = await service.importLrcBytes(widget.song, file.bytes);
      if (!mounted) return;
      _applyLoaded(result);
      showAppToast(
        context,
        'Lyrics loaded from ${file.name}',
        icon: Icons.lyrics_rounded,
        severity: ToastSeverity.success,
      );
    } on LyricsFormatException catch (error) {
      if (!mounted) return;
      showAppToast(
        context,
        error.message,
        icon: Icons.error_outline_rounded,
        severity: ToastSeverity.error,
      );
    } catch (_) {
      if (!mounted) return;
      showAppToast(
        context,
        'Could not load that lyrics file',
        icon: Icons.error_outline_rounded,
        severity: ToastSeverity.error,
      );
    }
  }

  Future<void> _searchLyrics() async {
    if (_busy) return;
    final service = _service;
    if (service == null) return;
    final startingRequestId = _requestId;
    final candidate = await showLyricsSearchSheet(
      context,
      song: widget.song,
      service: service,
    );
    if (!mounted || candidate == null || _requestId != startingRequestId) {
      return;
    }

    final requestId = ++_requestId;
    setState(() => _busy = true);
    try {
      final result = await service.saveCandidate(widget.song, candidate);
      if (!mounted || requestId != _requestId) return;
      if (result.status != LyricsLoadStatus.loaded || result.document == null) {
        setState(() => _busy = false);
        showAppToast(
          context,
          'That result had no usable lyrics',
          icon: Icons.search_off_rounded,
          severity: ToastSeverity.warning,
        );
        return;
      }
      _applyLoaded(result);
      showAppToast(
        context,
        'Lyrics saved for offline use',
        icon: Icons.lyrics_rounded,
        severity: ToastSeverity.success,
      );
    } catch (_) {
      if (!mounted || requestId != _requestId) return;
      setState(() => _busy = false);
      showAppToast(
        context,
        'Could not save those lyrics',
        icon: Icons.error_outline_rounded,
        severity: ToastSeverity.error,
      );
    }
  }

  void _setFontSize(double value) {
    final clamped = clampLyricsFontSize(value);
    setState(() => _fontSize = clamped);
    final service = _service;
    if (service != null) unawaited(service.setFontSize(clamped));
  }

  void _setOffset(int value) {
    final clamped = clampLyricsOffset(value);
    if (clamped == _offsetMs) return;
    final previousActive = _active;
    final document = _document;
    final nextActive =
        document != null && document.hasSyncedLines
            ? document.activeLineIndex(_position, userOffsetMs: clamped)
            : -1;
    setState(() {
      _offsetMs = clamped;
      _entry = _entry?.copyWith(offsetMs: clamped);
      _active = nextActive;
      _needsInitialScroll = false;
    });
    if (nextActive >= 0 && nextActive != previousActive) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrollToActiveLine(nextActive);
      });
    }
    final service = _service;
    if (service != null) unawaited(service.setOffset(widget.song, clamped));
  }

  void _showControls() {
    showLyricsControlsSheet(
      context,
      hasSyncedLyrics: _document?.hasSyncedLines ?? false,
      fontSize: _fontSize,
      offsetMs: _offsetMs,
      onFontSizeChanged: _setFontSize,
      onOffsetChanged: _setOffset,
    );
  }

  void _scrollToActiveLine(int index, {bool jump = false}) {
    if (!mounted || index < 0 || index >= _lineKeys.length) return;
    final target = _lineKeys[index].currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(
      target,
      alignment: 0.35,
      duration: jump ? Duration.zero : const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  String _subtitle() {
    if (_loading && _document == null) return 'Finding lyrics…';
    final document = _document;
    if (document == null) {
      if (_errorKind == _LyricsErrorKind.notFound) return 'No lyrics found';
      if (_errorKind == _LyricsErrorKind.failed) return 'Lyrics unavailable';
      return 'Lyrics';
    }
    if (document.instrumental) return 'Instrumental track';
    final kind = document.hasSyncedLines ? 'Synced' : 'Plain text';
    final source = _entry?.source.label ?? 'Saved offline';
    final parts = <String>[kind, source];
    if (_fromCache && (_entry?.source.isOnline ?? false)) {
      parts.add('Saved offline');
    }
    if (_offsetMs != 0 && document.hasSyncedLines) {
      parts.add('Offset ${formatLyricsOffset(_offsetMs)}');
    }
    return parts.join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: widget.padding,
      child: GlassPanel(
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(context),
              Expanded(child: _buildBody(context, _document, _active)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 310;
        return Padding(
          padding: const EdgeInsets.fromLTRB(4, 2, 0, 6),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Lyrics',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _subtitle(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withValues(alpha: 0.58),
                      ),
                    ),
                  ],
                ),
              ),
              if (_busy)
                Padding(
                  padding: const EdgeInsets.only(right: 2),
                  child: SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.8,
                      color: Colors.white.withValues(alpha: 0.8),
                    ),
                  ),
                ),
              if (compact) ...[
                _LyricsMenuButton(
                  busy: _busy,
                  loading: _loading,
                  onSearch: _searchLyrics,
                  onImport: _pickLrc,
                  onControls: _showControls,
                  onRetry: () => _load(forceOnline: true),
                ),
                if (widget.onBack != null)
                  _LyricsIconButton(
                    icon: Icons.close_rounded,
                    tooltip: widget.backLabel,
                    onTap: widget.onBack,
                  ),
              ] else ...[
                _LyricsIconButton(
                  icon: Icons.search_rounded,
                  tooltip: 'Search lyrics',
                  onTap: _busy || _loading ? null : _searchLyrics,
                ),
                _LyricsIconButton(
                  icon: Icons.upload_file_rounded,
                  tooltip: 'Load .lrc file',
                  onTap: _busy ? null : _pickLrc,
                ),
                _LyricsIconButton(
                  icon: Icons.tune_rounded,
                  tooltip: 'Timing & text size',
                  onTap: _showControls,
                ),
                _LyricsIconButton(
                  icon: Icons.refresh_rounded,
                  tooltip: 'Retry online',
                  onTap: _busy ? null : () => _load(forceOnline: true),
                ),
                if (widget.onBack != null) ...[
                  const SizedBox(width: 6),
                  _LyricsClosePill(
                    label: widget.backLabel,
                    onTap: widget.onBack!,
                  ),
                ],
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildBody(
    BuildContext context,
    LyricsDocument? document,
    int active,
  ) {
    if (_loading && document == null) {
      return const _LyricsLoadingState();
    }
    if (document == null) {
      return _LyricsErrorState(
        kind: _errorKind ?? _LyricsErrorKind.failed,
        message: _errorMessage,
        busy: _busy,
        onRetry: () => _load(forceOnline: true),
        onSearch: _searchLyrics,
        onImport: _pickLrc,
      );
    }
    if (document.instrumental) {
      return const _LyricsInstrumentalState();
    }
    if (document.hasSyncedLines) {
      return _buildSyncedLyrics(context, document, active);
    }
    if (document.hasPlainLyrics) {
      return _buildPlainLyrics(document);
    }
    return _LyricsErrorState(
      kind: _LyricsErrorKind.notFound,
      message: 'No lyrics were found in this file.',
      busy: _busy,
      onRetry: () => _load(forceOnline: true),
      onSearch: _searchLyrics,
      onImport: _pickLrc,
    );
  }

  Widget _buildSyncedLyrics(
    BuildContext context,
    LyricsDocument document,
    int active,
  ) {
    return SingleChildScrollView(
      controller: _scroll,
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(8, 14, 8, 64),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < document.lines.length; i++)
            _LyricLineTile(
              key: i < _lineKeys.length ? _lineKeys[i] : null,
              text: document.lines[i].text,
              active: i == active,
              fontSize: _fontSize,
              onTap: () {
                HapticFeedback.selectionClick();
                context.read<PlayerProvider>().seek(
                  document.effectiveTime(
                    document.lines[i],
                    userOffsetMs: _offsetMs,
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildPlainLyrics(LyricsDocument document) {
    return SingleChildScrollView(
      controller: _scroll,
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 64),
      child: Text(
        document.plainText ?? '',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: _fontSize + 2,
          height: 1.65,
          fontWeight: FontWeight.w500,
          color: Colors.white.withValues(alpha: 0.82),
        ),
      ),
    );
  }
}

class _LyricLineTile extends StatelessWidget {
  final String text;
  final bool active;
  final double fontSize;
  final VoidCallback onTap;

  const _LyricLineTile({
    super.key,
    required this.text,
    required this.active,
    required this.fontSize,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: active,
      label: text,
      hint: 'Jump to this line',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: active
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: AnimatedDefaultTextStyle(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          style: TextStyle(
            fontSize: active ? fontSize + 3 : fontSize,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            height: 1.32,
            letterSpacing: active ? -0.2 : -0.05,
            color: active ? Colors.white : Colors.white.withValues(alpha: 0.48),
          ),
          child: Text(text),
        ),
        ),
      ),
    );
  }
}

class _LyricsLoadingState extends StatelessWidget {
  const _LyricsLoadingState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          RepaintBoundary(
            child: SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: Colors.white.withValues(alpha: 0.75),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Finding lyrics…',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: Colors.white.withValues(alpha: 0.58),
            ),
          ),
        ],
      ),
    );
  }
}

class _LyricsInstrumentalState extends StatelessWidget {
  const _LyricsInstrumentalState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.09),
              ),
              child: Icon(
                Icons.music_note_rounded,
                size: 32,
                color: Colors.white.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Instrumental track',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'This song has no lyrics.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: Colors.white.withValues(alpha: 0.55),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LyricsErrorState extends StatelessWidget {
  final _LyricsErrorKind kind;
  final String? message;
  final bool busy;
  final VoidCallback onRetry;
  final VoidCallback onSearch;
  final VoidCallback onImport;

  const _LyricsErrorState({
    required this.kind,
    required this.message,
    required this.busy,
    required this.onRetry,
    required this.onSearch,
    required this.onImport,
  });

  @override
  Widget build(BuildContext context) {
    final notFound = kind == _LyricsErrorKind.notFound;
    final title = notFound ? 'No lyrics yet' : 'Lyrics unavailable';
    final detail = message?.trim().isNotEmpty == true
        ? message!
        : notFound
        ? 'Waveform couldn’t find lyrics for this track. Search by title or '
              'artist, try again, or load a .lrc file.'
        : 'Check your connection and try again, search by title or artist, '
              'or load a .lrc file from your device.';

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 70,
              height: 70,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.09),
              ),
              child: Icon(
                notFound ? Icons.lyrics_outlined : Icons.cloud_off_rounded,
                size: 31,
                color: Colors.white.withValues(alpha: 0.68),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              detail,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: Colors.white.withValues(alpha: 0.56),
              ),
            ),
            const SizedBox(height: 18),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton.icon(
                  key: const ValueKey('lyrics_retry'),
                  onPressed: busy ? null : onRetry,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(notFound ? 'Try again' : 'Retry'),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 11,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('lyrics_search'),
                  onPressed: busy ? null : onSearch,
                  icon: const Icon(Icons.search_rounded, size: 18),
                  label: const Text('Search'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: BorderSide(
                      color: Colors.white.withValues(alpha: 0.24),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 11,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('lyrics_import'),
                  onPressed: busy ? null : onImport,
                  icon: const Icon(Icons.upload_file_rounded, size: 18),
                  label: const Text('Load .lrc'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: BorderSide(
                      color: Colors.white.withValues(alpha: 0.24),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 11,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

enum _LyricsHeaderAction { search, importLrc, controls, retry }

class _LyricsMenuButton extends StatelessWidget {
  final bool busy;
  final bool loading;
  final VoidCallback onSearch;
  final VoidCallback onImport;
  final VoidCallback onControls;
  final VoidCallback onRetry;

  const _LyricsMenuButton({
    required this.busy,
    required this.loading,
    required this.onSearch,
    required this.onImport,
    required this.onControls,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: PopupMenuButton<_LyricsHeaderAction>(
        tooltip: 'Lyrics options',
        padding: EdgeInsets.zero,
        position: PopupMenuPosition.under,
        color: const Color(0xFF1C1C1E),
        onSelected: (action) {
          switch (action) {
            case _LyricsHeaderAction.search:
              onSearch();
            case _LyricsHeaderAction.importLrc:
              onImport();
            case _LyricsHeaderAction.controls:
              onControls();
            case _LyricsHeaderAction.retry:
              onRetry();
          }
        },
        itemBuilder: (context) => [
          PopupMenuItem(
            value: _LyricsHeaderAction.search,
            enabled: !(busy || loading),
            child: const _LyricsMenuItem(
              icon: Icons.search_rounded,
              label: 'Search lyrics',
            ),
          ),
          PopupMenuItem(
            value: _LyricsHeaderAction.importLrc,
            enabled: !busy,
            child: const _LyricsMenuItem(
              icon: Icons.upload_file_rounded,
              label: 'Load .lrc file',
            ),
          ),
          const PopupMenuItem(
            value: _LyricsHeaderAction.controls,
            child: _LyricsMenuItem(
              icon: Icons.tune_rounded,
              label: 'Timing & text size',
            ),
          ),
          PopupMenuItem(
            value: _LyricsHeaderAction.retry,
            enabled: !busy,
            child: const _LyricsMenuItem(
              icon: Icons.refresh_rounded,
              label: 'Retry online',
            ),
          ),
        ],
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.more_horiz_rounded,
            size: 18,
            color: Colors.white.withValues(alpha: 0.75),
          ),
        ),
      ),
    );
  }
}

class _LyricsMenuItem extends StatelessWidget {
  final IconData icon;
  final String label;

  const _LyricsMenuItem({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: Colors.white.withValues(alpha: 0.78)),
        const SizedBox(width: 10),
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: Colors.white.withValues(alpha: 0.9),
          ),
        ),
      ],
    );
  }
}

class _LyricsIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  const _LyricsIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Padding(
        padding: const EdgeInsets.only(left: 6),
        child: Semantics(
          button: true,
          label: tooltip,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 18,
                color: Colors.white.withValues(
                  alpha: onTap == null ? 0.3 : 0.75,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LyricsClosePill extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _LyricsClosePill({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                PhosphorIconsBold.caretLeft,
                size: 14,
                color: Colors.white.withValues(alpha: 0.7),
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.7),
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
