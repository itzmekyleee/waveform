import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/playlist_model.dart';
import '../models/song_model.dart';
import '../providers/library_provider.dart';
import '../providers/player_provider.dart';
import '../providers/playlist_provider.dart';
import '../services/storage_service.dart';
import '../theme/tokens.dart';
import '../utils/helpers.dart';
import '../widgets/album_art.dart';
import '../widgets/playlist_cover.dart';
import '../widgets/song_action_menu.dart';
import '../widgets/song_tile.dart';
import 'library/albums_screen.dart';
import 'library/artists_screen.dart';
import 'library/playlist_detail_screen.dart';
import 'now_playing_screen.dart';

enum _SearchFilter { all, songs, albums, artists, playlists, favorites }

extension on _SearchFilter {
  String get label => switch (this) {
    _SearchFilter.all => 'All',
    _SearchFilter.songs => 'Songs',
    _SearchFilter.albums => 'Albums',
    _SearchFilter.artists => 'Artists',
    _SearchFilter.playlists => 'Playlists',
    _SearchFilter.favorites => 'Favorites',
  };
}

class GlobalSearchScreen extends StatefulWidget {
  const GlobalSearchScreen({super.key});

  @override
  State<GlobalSearchScreen> createState() => _GlobalSearchScreenState();
}

class _GlobalSearchScreenState extends State<GlobalSearchScreen> {
  static const int _allPreviewLimit = 12;

  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  _SearchFilter _filter = _SearchFilter.all;
  String _query = '';
  List<String> _recentSearches = const [];
  StorageService? _storage;
  bool _loadedRecent = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_handleFocusChange);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loadedRecent) {
      _loadedRecent = true;
      _storage = context.read<StorageService>();
      _recentSearches = _storage!.recentSearches;
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    if (mounted) setState(() {});
  }

  StorageService get _storageService =>
      _storage ?? context.read<StorageService>();

  Future<void> _recordSearch() async {
    final query = _query.trim();
    if (query.isEmpty) return;
    final storage = _storageService;
    await storage.addRecentSearch(query);
    if (!mounted) return;
    setState(() => _recentSearches = storage.recentSearches);
  }

  Future<void> _clearRecentSearches() async {
    final storage = _storageService;
    await storage.clearRecentSearches();
    if (!mounted) return;
    setState(() => _recentSearches = const []);
  }

  void _useRecentSearch(String term) {
    _controller.value = TextEditingValue(
      text: term,
      selection: TextSelection.collapsed(offset: term.length),
    );
    setState(() => _query = term);
    _focusNode.requestFocus();
  }

  void _clearQuery() {
    _controller.clear();
    setState(() => _query = '');
    _focusNode.requestFocus();
  }

  Future<void> _playSongs(
    List<Song> songs, {
    int? startIndex,
    bool shuffle = false,
  }) async {
    if (songs.isEmpty) return;
    final player = context.read<PlayerProvider>();
    await _recordSearch();
    await player.playSongList(songs, startIndex: startIndex, shuffle: shuffle);
    if (mounted) openNowPlaying(context);
  }

  Future<void> _openPage(Widget page) async {
    await _recordSearch();
    if (!mounted) return;
    Navigator.of(context).push(
      PageRouteBuilder(
        transitionDuration: AppDuration.page,
        reverseTransitionDuration: AppDuration.page,
        pageBuilder: (_, _, _) => page,
        transitionsBuilder: (_, animation, _, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.04),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 8, 16, 0),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    tooltip: 'Back',
                    icon: Icon(
                      Icons.arrow_back_rounded,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      height: 46,
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.06)
                            : Colors.black.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: theme.colorScheme.primary.withValues(
                            alpha: _focusNode.hasFocus ? 0.5 : 0.0,
                          ),
                          width: 1.2,
                        ),
                      ),
                      child: Row(
                        children: [
                          const SizedBox(width: 12),
                          Icon(
                            Icons.search_rounded,
                            size: 20,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _controller,
                              focusNode: _focusNode,
                              autofocus: true,
                              textInputAction: TextInputAction.search,
                              autocorrect: false,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                                color: theme.colorScheme.onSurface,
                              ),
                              decoration: InputDecoration(
                                hintText: 'Songs, albums, artists, playlists…',
                                hintStyle: TextStyle(
                                  color: theme.colorScheme.onSurfaceVariant
                                      .withValues(alpha: 0.6),
                                  fontSize: 15,
                                  fontWeight: FontWeight.w400,
                                ),
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  vertical: 13,
                                ),
                              ),
                              onChanged: (value) =>
                                  setState(() => _query = value),
                              onSubmitted: (_) => _recordSearch(),
                            ),
                          ),
                          if (_query.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: GestureDetector(
                                onTap: _clearQuery,
                                child: Container(
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.onSurfaceVariant
                                        .withValues(alpha: 0.14),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.close_rounded,
                                    size: 15,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: _SearchFilter.values.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final filter = _SearchFilter.values[index];
                  return _FilterChip(
                    label: filter.label,
                    selected: _filter == filter,
                    onTap: () => setState(() => _filter = filter),
                  );
                },
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: _query.trim().isEmpty
                  ? _buildEmptyQuery(context, theme)
                  : _buildResults(context, theme),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyQuery(BuildContext context, ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;

    if (_recentSearches.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(32, 24, 32, 48),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      theme.colorScheme.primary.withValues(
                        alpha: isDark ? 0.28 : 0.18,
                      ),
                      theme.colorScheme.primary.withValues(
                        alpha: isDark ? 0.08 : 0.05,
                      ),
                    ],
                  ),
                ),
                child: Icon(
                  Icons.search_rounded,
                  size: 38,
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Search your library',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Find songs, albums, artists, playlists, and favorites instantly.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.4,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Recent searches',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton(
              onPressed: _clearRecentSearches,
              style: TextButton.styleFrom(
                foregroundColor: theme.colorScheme.primary,
                visualDensity: VisualDensity.compact,
              ),
              child: const Text('Clear'),
            ),
          ],
        ),
        const SizedBox(height: 2),
        for (final term in _recentSearches)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : Colors.black.withValues(alpha: 0.03),
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _useRecentSearch(term),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.history_rounded,
                        size: 20,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          term,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w500,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.north_west_rounded,
                        size: 16,
                        color: theme.colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.55,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        const SizedBox(height: 14),
        Text(
          'Search across songs, albums, artists, playlists, and favorites.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12.5,
            height: 1.4,
            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.85),
          ),
        ),
      ],
    );
  }

  Widget _buildResults(BuildContext context, ThemeData theme) {
    final library = context.watch<LibraryProvider>();
    final playlistProvider = context.watch<PlaylistProvider>();
    final currentSongId = context.select<PlayerProvider, int?>(
      (player) => player.currentSong?.id,
    );

    final query = _query.trim();
    final lower = query.toLowerCase();
    final allSongs = library.allSongs;
    final songById = {for (final song in allSongs) song.id: song};

    final matchedSongs = allSongs.where((song) {
      return song.displayTitle.toLowerCase().contains(lower) ||
          song.displayArtist.toLowerCase().contains(lower) ||
          song.displayAlbum.toLowerCase().contains(lower) ||
          song.genre.toLowerCase().contains(lower);
    }).toList();

    final albumMap = <String, List<Song>>{};
    for (final song in allSongs) {
      albumMap.putIfAbsent(song.displayAlbum, () => []).add(song);
    }
    final matchedAlbums =
        albumMap.entries
            .where(
              (entry) =>
                  entry.key.toLowerCase().contains(lower) ||
                  entry.value.any(
                    (song) => song.displayArtist.toLowerCase().contains(lower),
                  ),
            )
            .toList()
          ..sort((a, b) => a.key.toLowerCase().compareTo(b.key.toLowerCase()));

    final artistMap = <String, List<Song>>{};
    for (final song in allSongs) {
      artistMap.putIfAbsent(song.displayArtist, () => []).add(song);
    }
    final matchedArtists =
        artistMap.entries
            .where((entry) => entry.key.toLowerCase().contains(lower))
            .toList()
          ..sort((a, b) => a.key.toLowerCase().compareTo(b.key.toLowerCase()));

    final matchedPlaylists =
        playlistProvider.playlists
            .where((playlist) => playlist.name.toLowerCase().contains(lower))
            .toList()
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );

    final playlistSongs = <String, List<Song>>{
      for (final playlist in matchedPlaylists)
        playlist.id: [
          for (final id in playlist.songIds)
            if (songById[id] != null) songById[id]!,
        ],
    };

    final favoriteMatches = matchedSongs
        .where((song) => playlistProvider.isFavorite(song.id))
        .toList();
    final visibleSongs = _filter == _SearchFilter.favorites
        ? favoriteMatches
        : matchedSongs;

    final List<Song> playableSongs;
    switch (_filter) {
      case _SearchFilter.all:
      case _SearchFilter.songs:
      case _SearchFilter.favorites:
        playableSongs = visibleSongs;
        break;
      case _SearchFilter.albums:
        playableSongs = [for (final album in matchedAlbums) ...album.value];
        break;
      case _SearchFilter.artists:
        playableSongs = [for (final artist in matchedArtists) ...artist.value];
        break;
      case _SearchFilter.playlists:
        final seen = <int>{};
        playableSongs = [
          for (final playlist in matchedPlaylists)
            for (final song in playlistSongs[playlist.id]!)
              if (seen.add(song.id)) song,
        ];
        break;
    }

    final resultCount = switch (_filter) {
      _SearchFilter.all =>
        matchedSongs.length +
            matchedAlbums.length +
            matchedArtists.length +
            matchedPlaylists.length,
      _SearchFilter.songs => matchedSongs.length,
      _SearchFilter.albums => matchedAlbums.length,
      _SearchFilter.artists => matchedArtists.length,
      _SearchFilter.playlists => matchedPlaylists.length,
      _SearchFilter.favorites => favoriteMatches.length,
    };

    if (resultCount == 0) {
      return _buildNoResults(theme, query);
    }

    final children = <Widget>[
      _ResultSummary(
        count: resultCount,
        query: query,
        onPlayAll: playableSongs.isEmpty
            ? null
            : () => _playSongs(playableSongs),
        onShuffle: playableSongs.isEmpty
            ? null
            : () => _playSongs(playableSongs, shuffle: true),
      ),
    ];

    void addSection({
      required String label,
      required int count,
      required List<Widget> items,
      VoidCallback? onSeeAll,
    }) {
      children.add(
        _SectionHeader(label: label, count: count, onSeeAll: onSeeAll),
      );
      children.addAll(items);
    }

    if (_filter == _SearchFilter.all) {
      if (matchedSongs.isNotEmpty) {
        final preview = matchedSongs.take(_allPreviewLimit).toList();
        addSection(
          label: 'Songs',
          count: matchedSongs.length,
          onSeeAll: matchedSongs.length > _allPreviewLimit
              ? () => setState(() => _filter = _SearchFilter.songs)
              : null,
          items: [
            for (var i = 0; i < preview.length; i++)
              _buildSongTile(theme, preview[i], matchedSongs, currentSongId),
          ],
        );
      }
      if (matchedAlbums.isNotEmpty) {
        final preview = matchedAlbums.take(_allPreviewLimit).toList();
        addSection(
          label: 'Albums',
          count: matchedAlbums.length,
          onSeeAll: matchedAlbums.length > _allPreviewLimit
              ? () => setState(() => _filter = _SearchFilter.albums)
              : null,
          items: [
            for (final entry in preview)
              _AlbumResultTile(
                albumName: entry.key,
                songs: entry.value,
                onTap: () => _openPage(
                  AlbumDetailScreen(albumName: entry.key, songs: entry.value),
                ),
                onPlay: () => _playSongs(entry.value),
              ),
          ],
        );
      }
      if (matchedArtists.isNotEmpty) {
        final preview = matchedArtists.take(_allPreviewLimit).toList();
        addSection(
          label: 'Artists',
          count: matchedArtists.length,
          onSeeAll: matchedArtists.length > _allPreviewLimit
              ? () => setState(() => _filter = _SearchFilter.artists)
              : null,
          items: [
            for (final entry in preview)
              _ArtistResultTile(
                artistName: entry.key,
                songs: entry.value,
                onTap: () => _openPage(
                  ArtistDetailScreen(artistName: entry.key, songs: entry.value),
                ),
                onPlay: () => _playSongs(entry.value),
              ),
          ],
        );
      }
      if (matchedPlaylists.isNotEmpty) {
        final preview = matchedPlaylists.take(_allPreviewLimit).toList();
        addSection(
          label: 'Playlists',
          count: matchedPlaylists.length,
          onSeeAll: matchedPlaylists.length > _allPreviewLimit
              ? () => setState(() => _filter = _SearchFilter.playlists)
              : null,
          items: [
            for (final playlist in preview)
              _PlaylistResultTile(
                playlist: playlist,
                songs: playlistSongs[playlist.id] ?? const [],
                onTap: () =>
                    _openPage(PlaylistDetailScreen(playlistId: playlist.id)),
                onPlay: () =>
                    _playSongs(playlistSongs[playlist.id] ?? const []),
              ),
          ],
        );
      }
    } else if (_filter == _SearchFilter.songs ||
        _filter == _SearchFilter.favorites) {
      addSection(
        label: _filter == _SearchFilter.songs ? 'Songs' : 'Favorite songs',
        count: visibleSongs.length,
        items: [
          for (final song in visibleSongs)
            _buildSongTile(theme, song, visibleSongs, currentSongId),
        ],
      );
    } else if (_filter == _SearchFilter.albums) {
      addSection(
        label: 'Albums',
        count: matchedAlbums.length,
        items: [
          for (final entry in matchedAlbums)
            _AlbumResultTile(
              albumName: entry.key,
              songs: entry.value,
              onTap: () => _openPage(
                AlbumDetailScreen(albumName: entry.key, songs: entry.value),
              ),
              onPlay: () => _playSongs(entry.value),
            ),
        ],
      );
    } else if (_filter == _SearchFilter.artists) {
      addSection(
        label: 'Artists',
        count: matchedArtists.length,
        items: [
          for (final entry in matchedArtists)
            _ArtistResultTile(
              artistName: entry.key,
              songs: entry.value,
              onTap: () => _openPage(
                ArtistDetailScreen(artistName: entry.key, songs: entry.value),
              ),
              onPlay: () => _playSongs(entry.value),
            ),
        ],
      );
    } else if (_filter == _SearchFilter.playlists) {
      addSection(
        label: 'Playlists',
        count: matchedPlaylists.length,
        items: [
          for (final playlist in matchedPlaylists)
            _PlaylistResultTile(
              playlist: playlist,
              songs: playlistSongs[playlist.id] ?? const [],
              onTap: () =>
                  _openPage(PlaylistDetailScreen(playlistId: playlist.id)),
              onPlay: () => _playSongs(playlistSongs[playlist.id] ?? const []),
            ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: children,
    );
  }

  Widget _buildSongTile(
    ThemeData theme,
    Song song,
    List<Song> queue,
    int? currentSongId,
  ) {
    final index = queue.indexWhere((item) => item.id == song.id);
    return SongTile(
      key: ValueKey('global_search_song_${song.id}'),
      song: song,
      isPlaying: currentSongId == song.id,
      onTap: () => _playSongs(queue, startIndex: index < 0 ? 0 : index),
      onLongPress: () => showSongMenu(context, song),
      trailing: IconButton(
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(
          minWidth: 32,
          minHeight: 36,
          maxWidth: 32,
          maxHeight: 36,
        ),
        tooltip: 'Song actions',
        visualDensity: VisualDensity.compact,
        icon: Icon(
          Icons.more_horiz_rounded,
          size: 19,
          color: theme.colorScheme.onSurfaceVariant,
        ),
        onPressed: () => showSongMenu(context, song),
      ),
    );
  }

  Widget _buildNoResults(ThemeData theme, String query) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(32, 24, 32, 48),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: theme.colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.08,
                ),
              ),
              child: Icon(
                Icons.search_off_rounded,
                size: 32,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'No results for “$query”',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _filter == _SearchFilter.all
                  ? 'Try a different title, artist, album, genre, or playlist name.'
                  : 'Try another filter or a different search term.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final scheme = theme.colorScheme;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: selected
                ? scheme.primary
                : (isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : Colors.black.withValues(alpha: 0.04)),
            borderRadius: BorderRadius.circular(999),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: scheme.primary.withValues(alpha: 0.25),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

class _ResultSummary extends StatelessWidget {
  final int count;
  final String query;
  final VoidCallback? onPlayAll;
  final VoidCallback? onShuffle;

  const _ResultSummary({
    required this.count,
    required this.query,
    this.onPlayAll,
    this.onShuffle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '$count ${count == 1 ? 'result' : 'results'}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          if (onPlayAll != null) ...[
            _SummaryActionButton(
              icon: Icons.play_arrow_rounded,
              label: 'Play all',
              filled: true,
              onTap: onPlayAll!,
            ),
            const SizedBox(width: 8),
            _SummaryActionButton(
              icon: Icons.shuffle_rounded,
              label: 'Shuffle',
              filled: false,
              onTap: onShuffle!,
            ),
          ],
        ],
      ),
    );
  }
}

class _SummaryActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool filled;
  final VoidCallback onTap;

  const _SummaryActionButton({
    required this.icon,
    required this.label,
    required this.filled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: onTap,
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            color: filled
                ? scheme.primary
                : (isDark
                      ? Colors.white.withValues(alpha: 0.07)
                      : Colors.black.withValues(alpha: 0.05)),
            borderRadius: BorderRadius.circular(11),
            boxShadow: filled
                ? [
                    BoxShadow(
                      color: scheme.primary.withValues(alpha: 0.25),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 16,
                color: filled ? scheme.onPrimary : scheme.onSurface,
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: filled ? scheme.onPrimary : scheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String label;
  final int count;
  final VoidCallback? onSeeAll;

  const _SectionHeader({
    required this.label,
    required this.count,
    this.onSeeAll,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 12, 4),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 13,
            decoration: BoxDecoration(
              color: scheme.primary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            label.toUpperCase(),
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.3,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '$count',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.65),
            ),
          ),
          const Spacer(),
          if (onSeeAll != null)
            TextButton(
              onPressed: onSeeAll,
              style: TextButton.styleFrom(
                foregroundColor: scheme.primary,
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 30),
              ),
              child: const Text(
                'See all',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
        ],
      ),
    );
  }
}

class _SearchResultTile extends StatelessWidget {
  final Widget leading;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final VoidCallback? onPlay;

  const _SearchResultTile({
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.onPlay,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(14);

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 3, 12, 3),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF131419) : Colors.white,
            borderRadius: radius,
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.07)
                  : Colors.black.withValues(alpha: 0.06),
              width: 0.7,
            ),
          ),
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
              child: Row(
                children: [
                  leading,
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.1,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (onPlay != null)
                    IconButton(
                      onPressed: onPlay,
                      tooltip: 'Play',
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.play_circle_outline_rounded,
                        size: 24,
                        color: theme.colorScheme.primary,
                      ),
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

class _AlbumResultTile extends StatelessWidget {
  final String albumName;
  final List<Song> songs;
  final VoidCallback onTap;
  final VoidCallback onPlay;

  const _AlbumResultTile({
    required this.albumName,
    required this.songs,
    required this.onTap,
    required this.onPlay,
  });

  @override
  Widget build(BuildContext context) {
    final firstSong = songs.first;
    final artists = songs.map((song) => song.displayArtist).toSet().join(', ');
    final count = songs.length;

    return _SearchResultTile(
      onTap: onTap,
      onPlay: onPlay,
      leading: AlbumArtWidget(
        albumId: firstSong.albumId,
        title: firstSong.displayTitle,
        artist: firstSong.displayArtist,
        filePath: firstSong.filePath,
        contentUri: firstSong.contentUri,
        size: 48,
        borderRadius: 11,
      ),
      title: albumName,
      subtitle: '$artists · $count ${count == 1 ? 'song' : 'songs'}',
    );
  }
}

class _ArtistResultTile extends StatelessWidget {
  final String artistName;
  final List<Song> songs;
  final VoidCallback onTap;
  final VoidCallback onPlay;

  const _ArtistResultTile({
    required this.artistName,
    required this.songs,
    required this.onTap,
    required this.onPlay,
  });

  @override
  Widget build(BuildContext context) {
    final base = AppHelpers.generateArtColor(artistName);
    final count = songs.length;
    final albums = songs.map((song) => song.displayAlbum).toSet().length;

    return _SearchResultTile(
      onTap: onTap,
      onPlay: onPlay,
      leading: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(base, Colors.white, 0.28)!,
              Color.lerp(base, Colors.black, 0.28)!,
            ],
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          AppHelpers.getInitials(artistName),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      title: artistName,
      subtitle:
          '$count ${count == 1 ? 'song' : 'songs'} · '
          '$albums ${albums == 1 ? 'album' : 'albums'}',
    );
  }
}

class _PlaylistResultTile extends StatelessWidget {
  final Playlist playlist;
  final List<Song> songs;
  final VoidCallback onTap;
  final VoidCallback onPlay;

  const _PlaylistResultTile({
    required this.playlist,
    required this.songs,
    required this.onTap,
    required this.onPlay,
  });

  @override
  Widget build(BuildContext context) {
    final count = songs.length;

    return _SearchResultTile(
      onTap: onTap,
      onPlay: count == 0 ? null : onPlay,
      leading: PlaylistCover(
        songs: songs,
        size: 48,
        borderRadius: 12,
        fallbackGradient: const [kPlaylistIndigoStart, kPlaylistIndigoEnd],
      ),
      title: playlist.name,
      subtitle: count == 1 ? '1 song' : '$count songs',
    );
  }
}
