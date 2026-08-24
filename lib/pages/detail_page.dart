import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../models/episode.dart';
import '../models/movie.dart';
import '../services/movie_api.dart';
import '../services/prefs.dart';
import '../widgets/status_views.dart';
import 'player_page.dart';

/// Màn chi tiết phim: backdrop, mô tả, danh sách tập theo server. "Đang xem" chỉ
/// có nghĩa khi có chỗ phát, nên đây là cửa ngõ chính sinh tiến độ xem.
class DetailPage extends StatefulWidget {
  final MovieApi api;
  final Prefs prefs;
  final Movie movie;
  const DetailPage({
    super.key,
    required this.api,
    required this.prefs,
    required this.movie,
  });

  @override
  State<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends State<DetailPage> {
  late Movie _movie;
  List<Episode> _episodes = const [];
  bool _loadingEpisodes = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _movie = widget.movie;
    _loadDetail();
  }

  /// Tải lại chi tiết (có thể đầy đủ hơn bản từ danh sách) + danh sách tập.
  Future<void> _loadDetail() async {
    setState(() {
      _loadingEpisodes = true;
      _error = null;
    });
    try {
      // Giữ song song hai lời gọi nhưng tách thành 2 Future có kiểu — tránh
      // `Future.wait(List<dynamic>)` rồi cast bừa gây TypeError khó đọc.
      final detailF = _fetchDetailSafe();
      final episodesF = widget.api.fetchEpisodes(_movie.id);
      await Future.wait([detailF, episodesF]);
      // `episodesF` đã hoàn thành — await không tốn thêm thời gian, chỉ lấy giá trị.
      final eps = await episodesF;
      if (!mounted) return;
      setState(() {
        _episodes = eps;
        _loadingEpisodes = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingEpisodes = false;
        _error = e;
      });
    }
  }

  /// Chi tiết lỗi thì không chặn danh sách tập — giữ bản từ danh sách.
  Future<void> _fetchDetailSafe() async {
    try {
      final detail = await widget.api.fetchMovieDetail(_movie.id);
      if (mounted & detail.title.isNotEmpty) {
        setState(() => _movie = detail);
      }
    } catch (_) {
      // Giữ bản hiện có.
    }
  }

  void _openEpisode(Episode ep) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PlayerPage(
          api: widget.api,
          prefs: widget.prefs,
          movie: _movie,
          episode: ep,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 220,
            pinned: true,
            flexibleSpace: FlexibleSpaceBar(
              background: _backdrop(scheme),
              title: Text(
                _movie.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          SliverToBoxAdapter(child: _info(scheme)),
          SliverToBoxAdapter(child: _episodesSection(scheme)),
          const SliverToBoxAdapter(child: SizedBox(height: 32)),
        ],
      ),
    );
  }

  Widget _backdrop(ColorScheme scheme) {
    if (_movie.backdrop.isEmpty) {
      return Container(color: scheme.surfaceContainerHighest);
    }
    return CachedNetworkImage(
      imageUrl: _movie.backdrop,
      fit: BoxFit.cover,
      memCacheWidth: 800,
      placeholder: (_, _) => Container(color: scheme.surfaceContainerHighest),
      errorWidget: (_, _, _) =>
          Container(color: scheme.surfaceContainerHighest),
    );
  }

  Widget _info(ColorScheme scheme) {
    final theme = Theme.of(context);
    final tags = <String>[
      if (_movie.quality.isNotEmpty) _movie.quality,
      if (_movie.yearLabel.isNotEmpty) _movie.yearLabel,
      if (_movie.status.isNotEmpty) _movie.status,
      ..._movie.countries,
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_movie.originTitle.isNotEmpty &&
              _movie.originTitle != _movie.title)
            Text(
              _movie.originTitle,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.outline,
              ),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final t in tags)
                Chip(label: Text(t), visualDensity: VisualDensity.compact),
            ],
          ),
          if (_movie.genres.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(_movie.genres.join(' · '), style: theme.textTheme.bodyMedium),
          ],
          if (_movie.description.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(_movie.description, style: theme.textTheme.bodyMedium),
          ],
        ],
      ),
    );
  }

  Widget _episodesSection(ColorScheme scheme) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Danh sách tập', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          if (_loadingEpisodes)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            ErrorView(error: _error!, onRetry: _loadDetail)
          else if (_episodes.isEmpty)
            const EmptyView(
              icon: Icons.video_library_outlined,
              title: 'Chưa có tập',
              hint: 'Nguồn chưa cập nhật tập cho phim này.',
            )
          else
            _episodeGrid(),
        ],
      ),
    );
  }

  Widget _episodeGrid() {
    // Gom theo server cho nhìn gọn; ở đây nguồn trả 1 server / tập nên hiện lưới.
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 2.4,
      ),
      itemCount: _episodes.length,
      itemBuilder: (context, i) {
        final ep = _episodes[i];
        return OutlinedButton(
          onPressed: () => _openEpisode(ep),
          child: Text(
            ep.index.toString(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        );
      },
    );
  }
}
