import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/widgets/artwork.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/track_tile.dart';
import '../../data/sources/content_source.dart';
import '../../models/music_collection.dart';
import '../../models/podcast_show.dart';
import '../../state/app_scope.dart';
import '../../state/app_services.dart';
import '../library/collection_page.dart';
import '../podcasts/podcast_show_page.dart';
import '../widgets/track_actions.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  static const List<String> _suggestions = [
    'Arijit Singh',
    'Bollywood hits',
    'Punjabi',
    'Lo-fi',
    'Jazz',
    'News',
    'Technology',
    'Comedy',
  ];

  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  Timer? _debounce;
  String _query = '';
  bool _loading = false;
  bool _hasSearched = false;
  String? _error;
  List<SearchGroup> _groups = const [];
  int _requestId = 0;
  int _failedSources = 0;
  int _searchedSources = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    final trimmed = value.trim();
    _debounce?.cancel();
    setState(() => _query = trimmed);
    if (trimmed.isEmpty) {
      _requestId++;
      setState(() {
        _loading = false;
        _hasSearched = false;
        _error = null;
        _groups = const [];
        _failedSources = 0;
        _searchedSources = 0;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 450), () => _runSearch(trimmed));
  }

  void _onSubmitted(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return;
    _debounce?.cancel();
    final services = AppScope.read(context);
    services.settings.addRecentSearch(trimmed);
    _runSearch(trimmed);
  }

  void _searchFor(String term) {
    _debounce?.cancel();
    _controller.text = term;
    _controller.selection = TextSelection.collapsed(offset: term.length);
    final services = AppScope.read(context);
    services.settings.addRecentSearch(term);
    setState(() => _query = term);
    _focusNode.unfocus();
    _runSearch(term);
  }

  void _clear() {
    _debounce?.cancel();
    _requestId++;
    _controller.clear();
    setState(() {
      _query = '';
      _loading = false;
      _hasSearched = false;
      _error = null;
      _groups = const [];
      _failedSources = 0;
      _searchedSources = 0;
    });
  }

  Future<void> _runSearch(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    final services = AppScope.read(context);
    final requestId = ++_requestId;
    setState(() {
      _loading = true;
      _error = null;
      _hasSearched = true;
    });

    final sources = services.sources.available;
    final results = await Future.wait(sources.map((source) async {
      try {
        final groups = await source.search(trimmed).timeout(const Duration(seconds: 20));
        return (sourceId: source.id, groups: groups, failed: false);
      } catch (_) {
        return (sourceId: source.id, groups: const <SearchGroup>[], failed: true);
      }
    }));
    if (!mounted || requestId != _requestId) return;

    final groups = <SearchGroup>[];
    var failed = 0;
    for (final result in results) {
      if (result.failed) failed++;
      groups.addAll(result.groups.where((group) => !group.isEmpty));
    }
    setState(() {
      _loading = false;
      _groups = groups;
      _failedSources = failed;
      _searchedSources = sources.length;
      _error = sources.isNotEmpty && failed == sources.length
          ? 'Search failed. Check your connection and try again.'
          : null;
    });
    // Anonymous search metrics only: never log the query text itself.
    final resultCount = groups.fold<int>(
      0,
      (total, group) => total + group.tracks.length + group.shows.length + group.collections.length,
    );
    services.analytics.logEvent('search', {
      'sources': sources.length,
      'failed_sources': failed,
      'result_groups': groups.length,
      'results': resultCount,
    });
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.read(context);
    final theme = Theme.of(context);
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Search',
                    style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                if (_controller.text.isNotEmpty)
                  TextButton(onPressed: _clear, child: const Text('Clear')),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _controller,
              focusNode: _focusNode,
              textInputAction: TextInputAction.search,
              onChanged: _onChanged,
              onSubmitted: _onSubmitted,
              decoration: InputDecoration(
                hintText: 'Songs, stations, podcasts…',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _controller.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close_rounded),
                        tooltip: 'Clear',
                        onPressed: _clear,
                      ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: 3,
            child: _loading ? const LinearProgressIndicator(minHeight: 3) : null,
          ),
          Expanded(child: _buildBody(context, services)),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context, AppServices services) {
    if (_query.isEmpty && !_hasSearched) return _buildDiscover(context, services);
    if (_loading && _groups.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _groups.isEmpty) {
      return EmptyState(
        icon: Icons.wifi_off_rounded,
        title: 'Search failed',
        message: _error,
        action: FilledButton.icon(
          onPressed: () => _runSearch(_query),
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Try again'),
        ),
      );
    }
    if (_groups.isEmpty) {
      return EmptyState(
        icon: Icons.search_off_rounded,
        title: 'No results for "$_query"',
        message: 'Try a different spelling or a simpler phrase.',
      );
    }

    final playback = services.playback;
    return ListenableBuilder(
      listenable: playback,
      builder: (context, _) {
        final theme = Theme.of(context);
        final children = <Widget>[];
        for (final group in _groups) {
          children.add(Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
            child: Text(
              group.title,
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
          ));
          for (final show in group.shows) {
            children.add(_ShowResultTile(
              show: show,
              onTap: () => Navigator.of(context).push(PodcastShowPage.route(show)),
            ));
          }
          for (final collection in group.collections) {
            children.add(_CollectionResultTile(
              collection: collection,
              onTap: () => Navigator.of(context).push(CollectionPage.route(collection)),
            ));
          }
          for (final track in group.tracks) {
            children.add(TrackTile(
              track: track,
              isCurrent: playback.currentTrack?.id == track.id,
              isPlaying: playback.isPlaying,
              onTap: () => playback.playTrack(track, context: group.tracks),
              onMore: () => showTrackActions(context, track, contextTracks: group.tracks),
            ));
          }
        }
        if (_failedSources > 0 && _searchedSources > _failedSources) {
          children.add(Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
            child: Text(
              '$_failedSources of $_searchedSources sources could not be searched right now.',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ));
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 28),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: children,
        );
      },
    );
  }

  Widget _buildDiscover(BuildContext context, AppServices services) {
    final theme = Theme.of(context);
    final settings = services.settings;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        ListenableBuilder(
          listenable: settings,
          builder: (context, _) {
            final recent = settings.recentSearches;
            if (recent.isEmpty) return const SizedBox.shrink();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Recent searches',
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    TextButton(
                      onPressed: settings.clearRecentSearches,
                      child: const Text('Clear'),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final term in recent)
                      ActionChip(
                        avatar: const Icon(Icons.history_rounded, size: 16),
                        label: Text(term),
                        onPressed: () => _searchFor(term),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
              ],
            );
          },
        ),
        Text(
          'Try searching for',
          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final term in _suggestions)
              ActionChip(label: Text(term), onPressed: () => _searchFor(term)),
          ],
        ),
        const SizedBox(height: 28),
        Text(
          'Searching across',
          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        SearchingAcrossList(sources: services.sources.available),
        const SizedBox(height: 16),
        Text(
          'Lyr has no account and sends nothing about you to these services. '
          'Each request goes straight from your device to the source.',
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

/// The list of sources searched by [SearchPage], shown on the empty search
/// screen. Each row puts the source name above its description inside an
/// [Expanded] column so long descriptions wrap instead of squeezing the name.
class SearchingAcrossList extends StatelessWidget {
  const SearchingAcrossList({super.key, required this.sources});

  final List<ContentSource> sources;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final source in sources)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(source.icon, size: 20, color: theme.colorScheme.primary),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(source.name, style: theme.textTheme.bodyLarge),
                      const SizedBox(height: 2),
                      Text(
                        source.description,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _CollectionResultTile extends StatelessWidget {
  const _CollectionResultTile({required this.collection, required this.onTap});

  final MusicCollection collection;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isAlbum = collection.kind == CollectionKind.album;
    final subtitleParts = <String>[
      collection.kindLabel,
      if (collection.subtitle.isNotEmpty) collection.subtitle,
      if (collection.year != null && collection.year!.isNotEmpty) collection.year!,
    ];
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            children: [
              Artwork(
                url: collection.artworkUrl,
                size: 56,
                radius: 14,
                icon: isAlbum ? Icons.album_rounded : Icons.queue_music_rounded,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      collection.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitleParts.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShowResultTile extends StatelessWidget {
  const _ShowResultTile({required this.show, required this.onTap});

  final PodcastShow show;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            children: [
              Artwork(url: show.artworkUrl, size: 56, radius: 14, icon: Icons.podcasts_rounded),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      show.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      show.publisher.isEmpty ? 'Podcast' : show.publisher,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }
}
