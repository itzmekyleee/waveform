import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/song_model.dart';
import '../providers/player_provider.dart';
import '../services/lyrics_service.dart';

class LyricsView extends StatefulWidget {
  final Song song;
  const LyricsView({super.key, required this.song});

  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<LyricsView> {
  List<LyricsLine> _lines = const [];
  bool _loading = true;
  int _active = -1;
  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant LyricsView old) {
    super.didUpdateWidget(old);
    if (old.song.id != widget.song.id) {
      _lines = const [];
      _loading = true;
      _active = -1;
      _load();
    }
  }

  Future<void> _load() async {
    final lines = await LyricsService.fetch(widget.song.title, widget.song.artist);
    if (!mounted) return;
    setState(() {
      _lines = lines;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final pos = player.position;
    // find active line
    var active = -1;
    for (var i = 0; i < _lines.length; i++) {
      if (pos >= _lines[i].time) {
        active = i;
      } else {
        break;
      }
    }
    if (active != _active) {
      _active = active;
      if (active >= 0 && _scroll.hasClients) {
        final offset = (active * 44.0).clamp(0.0, _scroll.position.maxScrollExtent);
        _scroll.animateTo(offset, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
      }
    }

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_lines.isEmpty) {
      return const Center(child: Text('No synced lyrics available'));
    }

    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      itemCount: _lines.length,
      itemBuilder: (ctx, i) {
        final isActive = i == _active;
        return GestureDetector(
          onTap: () => player.seek(_lines[i].time),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 200),
              style: TextStyle(
                fontSize: isActive ? 18 : 15,
                fontWeight: isActive ? FontWeight.w700 : FontWeight.w400,
                color: isActive
                    ? Theme.of(context).colorScheme.onSurface
                    : Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
              ),
              child: Text(_lines[i].text),
            ),
          ),
        );
      },
    );
  }
}
