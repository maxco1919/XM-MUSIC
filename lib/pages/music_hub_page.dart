import 'dart:async';

import 'package:flutter/material.dart';

import '../common/widgets/logged_network_image.dart';
import '../models/music_models.dart';
import '../models/xmly_models.dart';
import '../services/app_log.dart';
import '../services/app_runtime.dart';

enum _MusicFilter { all, bilibili, netease, qq }

extension on _MusicFilter {
  String get label => switch (this) {
    _MusicFilter.all => '全部',
    _MusicFilter.bilibili => 'B 站',
    _MusicFilter.netease => '网易云',
    _MusicFilter.qq => 'QQ 音乐',
  };

  MusicSource? get source => switch (this) {
    _MusicFilter.all => null,
    _MusicFilter.bilibili => MusicSource.bilibili,
    _MusicFilter.netease => MusicSource.netease,
    _MusicFilter.qq => MusicSource.qq,
  };
}

class _SourceStyle {
  const _SourceStyle(this.label, this.icon, this.color);

  final String label;
  final IconData icon;
  final Color color;
}

const _styles = {
  MusicSource.bilibili: _SourceStyle(
    'B 站',
    Icons.smart_display_outlined,
    Color(0xFFFB7299),
  ),
  MusicSource.netease: _SourceStyle(
    '网易云',
    Icons.library_music_outlined,
    Color(0xFFE5484D),
  ),
  MusicSource.qq: _SourceStyle(
    'QQ 音乐',
    Icons.graphic_eq_rounded,
    Color(0xFF23B779),
  ),
};

class _BiliState {
  List<BiliSearchResult> items = const [];
  String? error;
  bool loading = false;
  bool loadingMore = false;
  bool hasMore = false;
  int page = 1;
}

class _TrackState {
  List<Track> tracks = const [];
  String? error;
  bool loading = false;
}

class _BiliSelection {
  const _BiliSelection(this.video, this.index);

  final BiliVideo video;
  final int index;
}

class MusicHubPage extends StatefulWidget {
  const MusicHubPage({required this.runtime, super.key});

  final AppRuntime runtime;

  @override
  State<MusicHubPage> createState() => _MusicHubPageState();
}

class _MusicHubPageState extends State<MusicHubPage> {
  final _search = TextEditingController();
  final _focus = FocusNode();
  Timer? _debounce;
  String _query = '';
  _MusicFilter _filter = _MusicFilter.all;
  int _generation = 0;
  bool _searching = false;
  bool _popularLoading = true;
  String? _popularError;
  List<BiliSearchResult> _popular = const [];
  _BiliState _bili = _BiliState();
  _TrackState _netease = _TrackState();
  _TrackState _qq = _TrackState();

  @override
  void initState() {
    super.initState();
    _loadPopular();
  }

  @override
  void dispose() {
    _generation++;
    _debounce?.cancel();
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _loadPopular() async {
    setState(() {
      _popularLoading = true;
      _popularError = null;
    });
    try {
      final items = await widget.runtime.musicSources.popularBilibili();
      if (!mounted) return;
      setState(() {
        _popular = items;
        _popularLoading = false;
      });
    } on MusicSourceException catch (error) {
      if (!mounted) return;
      setState(() {
        _popularError = error.message;
        _popularLoading = false;
      });
    } catch (error, stack) {
      AppLog.instance.write(
        AppLogLevel.warning,
        'music',
        'Popular feed failed',
        error: error,
        stackTrace: stack,
      );
      if (!mounted) return;
      setState(() {
        _popularError = '热门内容加载失败，请稍后重试';
        _popularLoading = false;
      });
    }
  }

  void _onQueryChanged(String value) {
    final query = value.trim();
    _debounce?.cancel();
    if (query.isEmpty) {
      _generation++;
      setState(() {
        _query = '';
        _searching = false;
        _bili = _BiliState();
        _netease = _TrackState();
        _qq = _TrackState();
      });
      return;
    }
    setState(() {});
    _debounce = Timer(const Duration(milliseconds: 480), () {
      if (mounted) _runSearch();
    });
  }

  void _submitSearch([String? value]) {
    if (value != null) _search.text = value;
    _debounce?.cancel();
    _focus.unfocus();
    _runSearch();
  }

  void _selectFilter(_MusicFilter filter) {
    if (_filter == filter) return;
    setState(() {
      _filter = filter;
    });
    if (_query.isNotEmpty) _runSearch();
  }

  Future<void> _runSearch() async {
    final query = _search.text.trim();
    final generation = ++_generation;
    if (query.isEmpty) {
      setState(() {
        _query = '';
        _searching = false;
      });
      return;
    }
    final filter = _filter;
    setState(() {
      _query = query;
      _searching = true;
      if (filter == _MusicFilter.all || filter == _MusicFilter.bilibili) {
        _bili = _BiliState()..loading = true;
      }
      if (filter == _MusicFilter.all || filter == _MusicFilter.netease) {
        _netease = _TrackState()..loading = true;
      }
      if (filter == _MusicFilter.all || filter == _MusicFilter.qq) {
        _qq = _TrackState()..loading = true;
      }
    });

    final biliFuture =
        filter == _MusicFilter.all || filter == _MusicFilter.bilibili
        ? _fetchBili(query, 1, generation)
        : null;
    final neteaseFuture =
        filter == _MusicFilter.all || filter == _MusicFilter.netease
        ? _fetchTracks(MusicSource.netease, query, 1, generation)
        : null;
    final qqFuture = filter == _MusicFilter.all || filter == _MusicFilter.qq
        ? _fetchTracks(MusicSource.qq, query, 1, generation)
        : null;
    await Future.wait<void>([
      if (biliFuture != null) biliFuture,
      if (neteaseFuture != null) neteaseFuture,
      if (qqFuture != null) qqFuture,
    ]);
    if (!mounted || generation != _generation) return;
    setState(() {
      _searching = false;
    });
  }

  Future<void> _fetchBili(String query, int page, int generation) async {
    try {
      final result = await widget.runtime.musicSources.searchBilibili(
        query,
        page: page,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _bili = _BiliState()
          ..items = result.items
          ..hasMore = result.hasMore
          ..page = page;
      });
    } on MusicSourceException catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _bili = _BiliState()..error = error.message;
      });
    } catch (error, stack) {
      AppLog.instance.write(
        AppLogLevel.warning,
        'music',
        'Bilibili search failed',
        error: error,
        stackTrace: stack,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _bili = _BiliState()..error = 'B 站搜索失败，请稍后重试';
      });
    }
  }

  Future<void> _fetchTracks(
    MusicSource source,
    String query,
    int page,
    int generation,
  ) async {
    try {
      final tracks = source == MusicSource.netease
          ? await widget.runtime.musicSources.searchNetease(query, page: page)
          : await widget.runtime.musicSources.searchQQ(query, page: page);
      if (!mounted || generation != _generation) return;
      setState(() {
        final state = _TrackState()..tracks = tracks;
        if (source == MusicSource.netease) {
          _netease = state;
        } else {
          _qq = state;
        }
      });
    } on MusicSourceException catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        final state = _TrackState()..error = error.message;
        if (source == MusicSource.netease) {
          _netease = state;
        } else {
          _qq = state;
        }
      });
    } catch (error, stack) {
      AppLog.instance.write(
        AppLogLevel.warning,
        'music',
        'Music search failed',
        error: error,
        stackTrace: stack,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        final state = _TrackState()..error = '搜索失败，请稍后重试';
        if (source == MusicSource.netease) {
          _netease = state;
        } else {
          _qq = state;
        }
      });
    }
  }

  Future<void> _loadMoreBili() async {
    if (_bili.loadingMore || !_bili.hasMore || _bili.loading) return;
    final generation = _generation;
    final query = _query;
    final page = _bili.page + 1;
    setState(() {
      _bili.loadingMore = true;
    });
    try {
      final result = await widget.runtime.musicSources.searchBilibili(
        query,
        page: page,
      );
      if (!mounted || generation != _generation) return;
      final known = _bili.items.map((item) => item.bvid).toSet();
      setState(() {
        _bili
          ..items = [
            ..._bili.items,
            ...result.items.where((item) => known.add(item.bvid)),
          ]
          ..hasMore = result.hasMore
          ..page = page
          ..loadingMore = false;
      });
    } on MusicSourceException catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _bili.loadingMore = false;
      });
      _showMessage(error.message);
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _bili.loadingMore = false;
      });
      _showMessage('加载失败，请稍后重试');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _playTracks(List<Track> tracks, int index) async {
    if (index < 0 || index >= tracks.length) return;
    try {
      await widget.runtime.musicLibrary.markPlayed(tracks[index]);
      await widget.runtime.player.playExternalQueue(tracks, index);
    } on MusicSourceException catch (error) {
      _showMessage(error.message);
    } on XmlyException catch (error) {
      _showMessage(error.message);
    } catch (error, stack) {
      AppLog.instance.write(
        AppLogLevel.warning,
        'music',
        'Starting music playback failed',
        error: error,
        stackTrace: stack,
      );
      _showMessage('播放失败，请稍后重试');
    }
  }

  Future<void> _playBiliDirect(BiliSearchResult item) async {
    _showMessage('正在准备播放…');
    try {
      final video = await widget.runtime.musicSources.loadBiliVideo(item.bvid);
      final tracks = widget.runtime.musicSources.tracksFromBiliVideo(video);
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      await _playTracks(tracks, 0);
    } on MusicSourceException catch (error) {
      _showMessage(error.message);
    }
  }

  Future<void> _openBili(BiliSearchResult item) async {
    final selection = await showModalBottomSheet<_BiliSelection>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: 760),
      builder: (_) => _BiliVideoSheet(runtime: widget.runtime, item: item),
    );
    if (selection == null || !mounted) return;
    final tracks = widget.runtime.musicSources.tracksFromBiliVideo(
      selection.video,
    );
    await _playTracks(tracks, selection.index);
  }

  void _toggleFavorite(Track track) {
    unawaited(widget.runtime.musicLibrary.toggleFavorite(track));
  }

  Future<void> _clearRecent() async {
    await widget.runtime.musicLibrary.clearRecent();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.runtime,
        widget.runtime.musicLibrary,
      ]),
      builder: (context, _) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 1040;
            final horizontal = wide ? 28.0 : 14.0;
            final main = _mainSections(context);
            final sidebar = _sidebarSections(context);
            if (wide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(
                        horizontal,
                        20,
                        horizontal,
                        28,
                      ),
                      children: main,
                    ),
                  ),
                  SizedBox(
                    width: 336,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surfaceContainerLow
                            .withValues(alpha: .7),
                        border: Border(
                          left: BorderSide(
                            color: Theme.of(context).colorScheme.outlineVariant
                                .withValues(alpha: .6),
                          ),
                        ),
                      ),
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
                        children: sidebar,
                      ),
                    ),
                  ),
                ],
              );
            }
            return ListView(
              padding: EdgeInsets.fromLTRB(horizontal, 14, horizontal, 28),
              children: [...main, const SizedBox(height: 8), ...sidebar],
            );
          },
        );
      },
    );
  }

  List<Widget> _mainSections(BuildContext context) {
    return [
      _hero(context),
      const SizedBox(height: 22),
      if (_query.isEmpty) ...[
        _popularSection(context),
      ] else ...[
        _searchHeader(context),
        const SizedBox(height: 12),
        ..._searchSections(context),
      ],
    ];
  }

  Widget _hero(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final current = widget.runtime.player.current;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colors.primaryContainer.withValues(alpha: .92),
            colors.surfaceContainerLow,
            colors.tertiaryContainer.withValues(alpha: .55),
          ],
        ),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: .55)),
        boxShadow: [
          BoxShadow(
            color: colors.shadow.withValues(alpha: .08),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  Icons.headphones_rounded,
                  color: colors.primary,
                  size: 26,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '一个播放器，听遍喜欢的声音',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'B 站 · 网易云 · QQ 音乐',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (current?.isExternal == true)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surface.withValues(alpha: .7),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(
                      color: colors.outlineVariant.withValues(alpha: .6),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.graphic_eq_rounded,
                        size: 14,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 5),
                      Text('正在播放', style: theme.textTheme.labelSmall),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  focusNode: _focus,
                  textInputAction: TextInputAction.search,
                  onChanged: _onQueryChanged,
                  onSubmitted: _submitSearch,
                  decoration: InputDecoration(
                    hintText: '搜索歌曲、视频和播客',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: '清空',
                            onPressed: () {
                              _search.clear();
                              _onQueryChanged('');
                            },
                            icon: const Icon(Icons.close_rounded),
                          ),
                    fillColor: colors.surface.withValues(alpha: .84),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 16,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: _searching ? null : _submitSearch,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(76, 54),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: _searching
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('搜索'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final filter in _MusicFilter.values)
                ChoiceChip(
                  label: Text(filter.label),
                  selected: _filter == filter,
                  showCheckmark: false,
                  avatar: filter.source == null
                      ? const Icon(Icons.auto_awesome_rounded, size: 16)
                      : Icon(
                          _styles[filter.source]!.icon,
                          size: 16,
                          color: _styles[filter.source]!.color,
                        ),
                  onSelected: (_) => _selectFilter(filter),
                ),
            ],
          ),
          if (_query.isEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final word in const ['音乐', '播客', '白噪音', '学习', '助眠'])
                  ActionChip(
                    label: Text(word),
                    onPressed: () => _submitSearch(word),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _popularSection(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionTitle(
          title: 'B 站热门',
          subtitle: '正在流行的视频和播客',
          trailing: IconButton(
            tooltip: '换一批',
            onPressed: _popularLoading ? null : _loadPopular,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ),
        const SizedBox(height: 10),
        if (_popularLoading)
          SizedBox(
            height: 210,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 12),
                  Text('正在加载热门内容', style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          )
        else if (_popularError != null)
          _ErrorPanel(message: _popularError!, onRetry: _loadPopular)
        else if (_popular.isEmpty)
          const _EmptyPanel(message: '暂时没有热门内容')
        else
          SizedBox(
            height: 230,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(bottom: 4),
              itemCount: _popular.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final item = _popular[index];
                return SizedBox(
                  width: 218,
                  child: _BiliPopularCard(
                    item: item,
                    onTap: () => _openBili(item),
                    onPlay: () => _playBiliDirect(item),
                  ),
                );
              },
            ),
          ),
        if (_popular.isNotEmpty) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 14,
                color: colors.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '点击卡片查看分P，点击播放按钮直接收听',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _searchHeader(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final total =
        _bili.items.length + _netease.tracks.length + _qq.tracks.length;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '“$_query”的搜索结果',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _searching ? '正在搜索多个音乐来源…' : '找到 $total 个结果',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: '刷新搜索',
          onPressed: _searching ? null : _runSearch,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
    );
  }

  List<Widget> _searchSections(BuildContext context) {
    final showBili =
        _filter == _MusicFilter.all || _filter == _MusicFilter.bilibili;
    final showNetease =
        _filter == _MusicFilter.all || _filter == _MusicFilter.netease;
    final showQQ = _filter == _MusicFilter.all || _filter == _MusicFilter.qq;
    return [
      if (showBili) ...[
        _TrackSourceHeader(
          source: MusicSource.bilibili,
          count: _bili.items.length,
          loading: _bili.loading,
        ),
        const SizedBox(height: 8),
        if (_bili.loading)
          const _LoadingPanel(label: '正在搜索 B 站')
        else if (_bili.error != null)
          _ErrorPanel(message: _bili.error!, onRetry: _runSearch)
        else if (_bili.items.isEmpty)
          const _EmptyPanel(message: 'B 站没有找到相关视频')
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 760 ? 2 : 1;
              final width =
                  (constraints.maxWidth - (columns - 1) * 12) / columns;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final item in _bili.items)
                    SizedBox(
                      width: width,
                      child: _BiliResultCard(
                        item: item,
                        onTap: () => _openBili(item),
                        onPlay: () => _playBiliDirect(item),
                      ),
                    ),
                ],
              );
            },
          ),
        if (_bili.hasMore && !_bili.loading) ...[
          const SizedBox(height: 10),
          Center(
            child: OutlinedButton.icon(
              onPressed: _bili.loadingMore ? null : _loadMoreBili,
              icon: _bili.loadingMore
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.expand_more_rounded),
              label: Text(_bili.loadingMore ? '加载中' : '加载更多'),
            ),
          ),
        ],
        if (showNetease || showQQ) const SizedBox(height: 22),
      ],
      if (showNetease) ...[
        _TrackSourceSection(
          source: MusicSource.netease,
          state: _netease,
          favorite: (track) => widget.runtime.musicLibrary.isFavorite(track.id),
          onToggleFavorite: _toggleFavorite,
          onPlay: (index) => _playTracks(_netease.tracks, index),
          onRetry: _runSearch,
        ),
        if (showQQ) const SizedBox(height: 22),
      ],
      if (showQQ)
        _TrackSourceSection(
          source: MusicSource.qq,
          state: _qq,
          favorite: (track) => widget.runtime.musicLibrary.isFavorite(track.id),
          onToggleFavorite: _toggleFavorite,
          onPlay: (index) => _playTracks(_qq.tracks, index),
          onRetry: _runSearch,
        ),
    ];
  }

  List<Widget> _sidebarSections(BuildContext context) {
    final library = widget.runtime.musicLibrary;
    return [
      _LibrarySection(
        title: '我的收藏',
        icon: Icons.favorite_rounded,
        emptyText: '在歌曲旁点一下爱心，就能在这里找到',
        tracks: library.favorites,
        favorite: (_) => true,
        onToggleFavorite: _toggleFavorite,
        onPlay: (index) => _playTracks(library.favorites, index),
        onMore: library.favorites.length > 5
            ? () => _showTrackList(
                context,
                title: '我的收藏',
                tracks: library.favorites,
                onPlay: (index) => _playTracks(library.favorites, index),
              )
            : null,
      ),
      const SizedBox(height: 22),
      _LibrarySection(
        title: '最近播放',
        icon: Icons.history_rounded,
        emptyText: '听过的音乐和视频会出现在这里',
        tracks: library.recent,
        favorite: (track) => library.isFavorite(track.id),
        onToggleFavorite: _toggleFavorite,
        onPlay: (index) => _playTracks(library.recent, index),
        onMore: library.recent.isEmpty ? null : _clearRecent,
        moreTooltip: '清空最近播放',
        moreIcon: Icons.delete_sweep_outlined,
      ),
      const SizedBox(height: 22),
      _SourceInfoCard(),
    ];
  }

  Future<void> _showTrackList(
    BuildContext context, {
    required String title,
    required List<Track> tracks,
    required void Function(int index) onPlay,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 640),
      builder: (context) {
        final library = widget.runtime.musicLibrary;
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: .8,
          minChildSize: .45,
          maxChildSize: .94,
          builder: (context, controller) {
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 10, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      IconButton(
                        tooltip: '关闭',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.separated(
                    controller: controller,
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                    itemCount: tracks.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final track = tracks[index];
                      return _TrackTile(
                        track: track,
                        index: index,
                        favorite: library.isFavorite(track.id),
                        onPlay: () {
                          Navigator.of(context).pop();
                          onPlay(index);
                        },
                        onToggleFavorite: () => _toggleFavorite(track),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.subtitle, this.trailing});

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (subtitle != null)
                Text(
                  subtitle!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

class _MusicCover extends StatelessWidget {
  const _MusicCover({
    required this.uri,
    required this.width,
    required this.height,
    this.source,
    this.radius = 12,
  });

  final Uri? uri;
  final double width, height, radius;
  final String? source;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final placeholder = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [colors.primaryContainer, colors.tertiaryContainer],
        ),
      ),
      child: Icon(
        Icons.music_note_rounded,
        color: colors.onPrimaryContainer.withValues(alpha: .7),
      ),
    );
    final value = uri;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: width,
        height: height,
        child: value == null
            ? placeholder
            : Image(
                image: LoggedNetworkImage(
                  value.toString(),
                  headers: source == 'bilibili'
                      ? const {'Referer': 'https://www.bilibili.com/'}
                      : null,
                ),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => placeholder,
              ),
      ),
    );
  }
}

class _SourceBadge extends StatelessWidget {
  const _SourceBadge({required this.source, this.compact = false});

  final MusicSource source;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final style = _styles[source]!;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7 : 9,
        vertical: compact ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: style.color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(style.icon, size: compact ? 12 : 14, color: style.color),
          const SizedBox(width: 4),
          Text(
            style.label,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: style.color, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _TrackSourceHeader extends StatelessWidget {
  const _TrackSourceHeader({
    required this.source,
    required this.count,
    this.loading = false,
  });

  final MusicSource source;
  final int count;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final style = _styles[source]!;
    final theme = Theme.of(context);
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: style.color.withValues(alpha: .12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(style.icon, size: 18, color: style.color),
        ),
        const SizedBox(width: 10),
        Text(
          style.label,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 8),
        if (loading)
          const SizedBox.square(
            dimension: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        else
          Text(
            '$count 首',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

class _TrackSourceSection extends StatelessWidget {
  const _TrackSourceSection({
    required this.source,
    required this.state,
    required this.favorite,
    required this.onToggleFavorite,
    required this.onPlay,
    required this.onRetry,
  });

  final MusicSource source;
  final _TrackState state;
  final bool Function(Track track) favorite;
  final void Function(Track track) onToggleFavorite;
  final void Function(int index) onPlay;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TrackSourceHeader(
          source: source,
          count: state.tracks.length,
          loading: state.loading,
        ),
        const SizedBox(height: 8),
        if (state.loading)
          _LoadingPanel(label: '正在搜索${_styles[source]!.label}')
        else if (state.error != null)
          _ErrorPanel(message: state.error!, onRetry: onRetry)
        else if (state.tracks.isEmpty)
          _EmptyPanel(message: '${_styles[source]!.label}没有找到相关歌曲')
        else
          Container(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant
                    .withValues(alpha: .55),
              ),
            ),
            child: Column(
              children: [
                for (var index = 0; index < state.tracks.length; index++) ...[
                  _TrackTile(
                    track: state.tracks[index],
                    index: index,
                    favorite: favorite(state.tracks[index]),
                    onPlay: () => onPlay(index),
                    onToggleFavorite: () =>
                        onToggleFavorite(state.tracks[index]),
                  ),
                  if (index != state.tracks.length - 1)
                    Divider(
                      height: 1,
                      indent: 72,
                      color: Theme.of(context).colorScheme.outlineVariant
                          .withValues(alpha: .45),
                    ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _TrackTile extends StatelessWidget {
  const _TrackTile({
    required this.track,
    required this.index,
    required this.favorite,
    required this.onPlay,
    required this.onToggleFavorite,
  });

  final Track track;
  final int index;
  final bool favorite;
  final VoidCallback onPlay;
  final VoidCallback onToggleFavorite;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final source = MusicSourceKey.tryParse(track.source);
    final restricted = track.source == 'qq' && track.raw['payplay'] == 1;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onPlay,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        child: Row(
          children: [
            Stack(
              children: [
                _MusicCover(
                  uri: track.coverUrl,
                  width: 48,
                  height: 48,
                  source: track.source,
                  radius: 10,
                ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: .18),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    track.title.isEmpty ? '未命名音频' : track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      if (source != null) ...[
                        _SourceBadge(source: source, compact: true),
                        const SizedBox(width: 6),
                      ],
                      if (restricted) ...[
                        Tooltip(
                          message: '可能需要会员',
                          child: Icon(
                            Icons.lock_outline_rounded,
                            size: 13,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 4),
                      ],
                      Expanded(
                        child: Text(
                          [track.artist, track.album]
                              .where((value) => value.trim().isNotEmpty)
                              .join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              tooltip: favorite ? '取消收藏' : '收藏',
              onPressed: onToggleFavorite,
              icon: Icon(
                favorite
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                color: favorite ? colors.primary : colors.onSurfaceVariant,
                size: 20,
              ),
            ),
            Icon(
              Icons.play_circle_outline_rounded,
              color: colors.primary,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }
}

class _BiliResultCard extends StatelessWidget {
  const _BiliResultCard({
    required this.item,
    required this.onTap,
    required this.onPlay,
  });

  final BiliSearchResult item;
  final VoidCallback onTap;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: .55)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  _MusicCover(
                    uri: item.coverUrl,
                    width: 132,
                    height: 82,
                    source: 'bilibili',
                    radius: 12,
                  ),
                  Positioned(
                    right: 6,
                    bottom: 6,
                    child: _DurationBadge(duration: item.duration),
                  ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          Icons.play_circle_outline_rounded,
                          size: 14,
                          color: colors.onSurfaceVariant,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          _formatCount(item.playCount),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          tooltip: '播放',
                          onPressed: onPlay,
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            Icons.play_arrow_rounded,
                            color: colors.primary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BiliPopularCard extends StatelessWidget {
  const _BiliPopularCard({
    required this.item,
    required this.onTap,
    required this.onPlay,
  });

  final BiliSearchResult item;
  final VoidCallback onTap;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: .55)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Stack(
              children: [
                _MusicCover(
                  uri: item.coverUrl,
                  width: double.infinity,
                  height: 124,
                  source: 'bilibili',
                  radius: 0,
                ),
                Positioned(
                  left: 8,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: .55),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.smart_display_rounded,
                          size: 12,
                          color: Colors.white,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'B 站',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  right: 8,
                  bottom: 8,
                  child: _DurationBadge(duration: item.duration),
                ),
                Positioned(
                  right: 4,
                  top: 2,
                  child: Material(
                    color: Colors.black.withValues(alpha: .5),
                    shape: const CircleBorder(),
                    child: IconButton(
                      tooltip: '播放',
                      onPressed: onPlay,
                      icon: const Icon(
                        Icons.play_arrow_rounded,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(11, 9, 11, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${item.author} · ${_formatCount(item.playCount)}播放',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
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

class _DurationBadge extends StatelessWidget {
  const _DurationBadge({required this.duration});

  final Duration duration;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: .65),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        _formatDuration(duration),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w600,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class _LibrarySection extends StatelessWidget {
  const _LibrarySection({
    required this.title,
    required this.icon,
    required this.emptyText,
    required this.tracks,
    required this.favorite,
    required this.onToggleFavorite,
    required this.onPlay,
    this.onMore,
    this.moreTooltip = '查看全部',
    this.moreIcon = Icons.chevron_right_rounded,
  });

  final String title;
  final IconData icon;
  final String emptyText;
  final List<Track> tracks;
  final bool Function(Track track) favorite;
  final void Function(Track track) onToggleFavorite;
  final void Function(int index) onPlay;
  final VoidCallback? onMore;
  final String moreTooltip;
  final IconData moreIcon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(icon, size: 18, color: colors.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (onMore != null)
              IconButton(
                tooltip: moreTooltip,
                onPressed: onMore,
                visualDensity: VisualDensity.compact,
                icon: Icon(moreIcon, size: 20),
              ),
          ],
        ),
        const SizedBox(height: 6),
        if (tracks.isEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              emptyText,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.5,
              ),
            ),
          )
        else
          Column(
            children: [
              for (var index = 0; index < tracks.length.clamp(0, 5); index++)
                _CompactTrackRow(
                  track: tracks[index],
                  favorite: favorite(tracks[index]),
                  onPlay: () => onPlay(index),
                  onToggleFavorite: () => onToggleFavorite(tracks[index]),
                ),
            ],
          ),
      ],
    );
  }
}

class _CompactTrackRow extends StatelessWidget {
  const _CompactTrackRow({
    required this.track,
    required this.favorite,
    required this.onPlay,
    required this.onToggleFavorite,
  });

  final Track track;
  final bool favorite;
  final VoidCallback onPlay;
  final VoidCallback onToggleFavorite;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onPlay,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Row(
          children: [
            _MusicCover(
              uri: track.coverUrl,
              width: 40,
              height: 40,
              source: track.source,
              radius: 9,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    track.artist.isEmpty ? track.album : track.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: favorite ? '取消收藏' : '收藏',
              onPressed: onToggleFavorite,
              visualDensity: VisualDensity.compact,
              icon: Icon(
                favorite
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                size: 17,
                color: favorite ? colors.primary : colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SourceInfoCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colors.secondaryContainer.withValues(alpha: .8),
            colors.surfaceContainerLow,
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.lightbulb_outline_rounded,
                size: 18,
                color: colors.primary,
              ),
              const SizedBox(width: 8),
              Text(
                '小提示',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '收藏和最近播放会保存在本机；付费或版权受限的内容可能无法播放。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.55,
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadingPanel extends StatelessWidget {
  const _LoadingPanel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 28),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 10),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.errorContainer.withValues(alpha: .55),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Icon(Icons.cloud_off_rounded, color: colors.onErrorContainer),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: colors.onErrorContainer),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('重试')),
        ],
      ),
    );
  }
}

class _EmptyPanel extends StatelessWidget {
  const _EmptyPanel({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Center(
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ),
    );
  }
}

class _BiliVideoSheet extends StatefulWidget {
  const _BiliVideoSheet({required this.runtime, required this.item});

  final AppRuntime runtime;
  final BiliSearchResult item;

  @override
  State<_BiliVideoSheet> createState() => _BiliVideoSheetState();
}

class _BiliVideoSheetState extends State<_BiliVideoSheet> {
  BiliVideo? _video;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final video = await widget.runtime.musicSources.loadBiliVideo(
        widget.item.bvid,
      );
      if (!mounted) return;
      setState(() {
        _video = video;
        _loading = false;
      });
    } on MusicSourceException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    } catch (error, stack) {
      AppLog.instance.write(
        AppLogLevel.warning,
        'music',
        'Bilibili detail failed',
        error: error,
        stackTrace: stack,
      );
      if (!mounted) return;
      setState(() {
        _error = '视频信息加载失败，请稍后重试';
        _loading = false;
      });
    }
  }

  void _select(int index) {
    final video = _video;
    if (video == null || index < 0 || index >= video.parts.length) return;
    Navigator.of(context).pop(_BiliSelection(video, index));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .84,
      minChildSize: .45,
      maxChildSize: .95,
      builder: (context, controller) {
        return Material(
          color: colors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.outlineVariant,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 8, 4),
                child: Row(
                  children: [
                    const _SourceBadge(source: MusicSource.bilibili),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '视频详情',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: '关闭',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Expanded(child: _content(context, controller)),
            ],
          ),
        );
      },
    );
  }

  Widget _content(BuildContext context, ScrollController controller) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    if (_loading) {
      return ListView(
        controller: controller,
        padding: const EdgeInsets.all(20),
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Container(
              decoration: BoxDecoration(
                color: colors.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Center(child: CircularProgressIndicator()),
            ),
          ),
          const SizedBox(height: 18),
          Text('正在加载视频信息…', style: theme.textTheme.bodySmall),
        ],
      );
    }
    if (_error != null) {
      return ListView(
        controller: controller,
        padding: const EdgeInsets.all(20),
        children: [
          const SizedBox(height: 20),
          _ErrorPanel(message: _error!, onRetry: _load),
        ],
      );
    }
    final video = _video!;
    return ListView(
      controller: controller,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: Stack(
              fit: StackFit.expand,
              children: [
                _MusicCover(
                  uri: video.coverUrl,
                  width: double.infinity,
                  height: double.infinity,
                  source: 'bilibili',
                  radius: 0,
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Color(0x99000000)],
                    ),
                  ),
                ),
                Center(
                  child: FilledButton.icon(
                    onPressed: () => _select(0),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text(video.parts.length > 1 ? '播放全部' : '播放'),
                  ),
                ),
                Positioned(
                  right: 10,
                  bottom: 10,
                  child: _DurationBadge(duration: video.duration),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          video.title,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              video.author,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            _Stat(
              icon: Icons.play_circle_outline_rounded,
              value: _formatCount(video.viewCount),
            ),
            _Stat(
              icon: Icons.thumb_up_alt_outlined,
              value: _formatCount(video.likeCount),
            ),
            _Stat(
              icon: Icons.bookmark_border_rounded,
              value: _formatCount(video.favoriteCount),
            ),
          ],
        ),
        if (video.description.trim().isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            video.description,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.55,
            ),
          ),
        ],
        if (video.parts.length > 1) ...[
          const SizedBox(height: 18),
          Row(
            children: [
              Text(
                '分集',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${video.parts.length} 集',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (var index = 0; index < video.parts.length; index++)
            _PartTile(part: video.parts[index], onTap: () => _select(index)),
        ] else ...[
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => _select(0),
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('开始播放'),
          ),
        ],
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.value});

  final IconData icon;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: colors.onSurfaceVariant),
        const SizedBox(width: 4),
        Text(
          value,
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: colors.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _PartTile extends StatelessWidget {
  const _PartTile({required this.part, required this.onTap});

  final BiliPart part;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colors.primaryContainer.withValues(alpha: .75),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${part.page}',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: colors.onPrimaryContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    part.title.isEmpty ? '第 ${part.page} 集' : part.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  _formatDuration(part.duration),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 6),
                Icon(Icons.play_arrow_rounded, color: colors.primary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _formatDuration(Duration duration) {
  final seconds = duration.inSeconds < 0 ? 0 : duration.inSeconds;
  final hours = seconds ~/ 3600;
  final minutes = (seconds ~/ 60) % 60;
  final rest = (seconds % 60).toString().padLeft(2, '0');
  return hours > 0
      ? '$hours:${minutes.toString().padLeft(2, '0')}:$rest'
      : '$minutes:$rest';
}

String _formatCount(int value) {
  if (value <= 0) return '0';
  if (value >= 100000000) {
    return '${(value / 100000000).toStringAsFixed(1)}亿';
  }
  if (value >= 10000) {
    return '${(value / 10000).toStringAsFixed(value >= 100000 ? 0 : 1)}万';
  }
  return '$value';
}
