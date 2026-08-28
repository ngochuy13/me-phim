import 'dart:ui';

import 'package:flutter/material.dart';

import '../models/episode.dart';
import '../models/movie.dart';
import '../services/movie_api.dart';
import '../services/prefs.dart';
import '../theme/tokens.dart';
import '../utils/responsive.dart';
import '../widgets/movie_cover.dart';
import '../widgets/related_movies.dart';
import '../widgets/resume_bar.dart';
import '../widgets/skeleton.dart';
import '../widgets/status_views.dart';
import 'player_page.dart';

/// Trang chi tiết phim: thông tin đầy đủ + danh sách tập.
///
/// UI theo DNA "Grid" (port cùng hệ với `me-truyen-chu`): header bìa phóng to
/// làm mờ + gradient, poster nổi lên, meta/status là pill, tóm tắt gấp mở
/// "Xem thêm", danh sách tập là các dòng (tile) cuộn vô hạn. Mọi màu từ token
/// qua `context.palette` — không gõ hex trong widget. Desktop: 2 cột.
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
  final ScrollController _scroll = ScrollController();
  final List<Episode> _episodes = [];
  final Set<String> _episodeIds = {}; // chống trùng khi API lặp trang

  /// Bấm để ResumeBar đọc lại tiến độ sau khi quay về từ player.
  final ValueNotifier<int> _resumeRefresh = ValueNotifier(0);

  late Movie _movie = widget.movie;
  bool _loadingDetail = true;
  String? _detailError;

  bool _loadingEpisodes = false;
  bool _hasMoreEpisodes = true;
  String? _episodeError;

  /// Có thể mở tập số [index] không (khoá theo nguồn, giảm dần — xem TODO đọc).
  bool _canOpen(int index) => true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _loadDetail();
    _loadMoreEpisodes();
  }

  @override
  void dispose() {
    _resumeRefresh.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 400) {
      _loadMoreEpisodes();
    }
  }

  /// Tải chi tiết đầy đủ hơn. Lỗi mạng không chặn cả trang — giữ bản từ danh
  /// sách và báo banner để người dùng biết số liệu có thể đang cũ.
  Future<void> _loadDetail() async {
    setState(() => _detailError = null);
    try {
      final full = await widget.api.fetchMovieDetail(_movie.id);
      // Giữ lại số liệu đã có cho nguồn nào trang chi tiết mỏng hơn.
      if (mounted && full.title.isNotEmpty) {
        setState(() => _movie = full);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _detailError = _friendlyError(e));
      }
    } finally {
      if (mounted) setState(() => _loadingDetail = false);
    }
  }

  Future<void> _loadMoreEpisodes() async {
    if (_loadingEpisodes || !_hasMoreEpisodes) return;
    setState(() => _loadingEpisodes = true);
    try {
      final list = await widget.api.fetchEpisodes(_movie.id);
      if (!mounted) return;
      // API gom mọi tập vào một lượt; chống trùng phòng nguồn lặp dữ liệu.
      final fresh = list.where((e) => _episodeIds.add(_idOf(e))).toList();
      setState(() {
        _episodes.addAll(fresh);
        _episodeError = null;
        // API gom mọi tập một lượt; hết khi trang không trả thêm tập mới.
        _hasMoreEpisodes = fresh.isNotEmpty;
        _loadingEpisodes = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _episodeError = _friendlyError(e);
        _loadingEpisodes = false;
      });
    }
  }

  /// Không lặp: id tập sinh từ mùa + chỉ số (id thô của nguồn có thể rỗng).
  static String _idOf(Episode e) => '${e.season}:${e.index}';

  static String _friendlyError(Object e) =>
      e is ApiException ? e.message : 'Có lỗi xảy ra. Vui lòng thử lại sau.';

  /// Mở phim liên quan: đẩy trang chi tiết mới của phim đó.
  void _openMovie(Movie m) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DetailPage(
          api: widget.api,
          prefs: widget.prefs,
          movie: m,
        ),
      ),
    );
  }

  /// Mọi đường mở player đều đi qua đây — sau khi pop thì cho ResumeBar đọc lại
  /// tiến độ vừa cập nhật (SharedPreferences cập nhật cache bộ nhớ đồng bộ khi
  /// `setString` nên đọc ngay sau pop là thấy giá trị mới).
  void _pushPlayer(Episode ep, {bool restart = false}) {
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => PlayerPage(
              api: widget.api,
              prefs: widget.prefs,
              movie: _movie,
              episode: ep,
              startFromBeginning: restart,
            ),
          ),
        )
        .then((_) {
          if (mounted) _resumeRefresh.value++;
        });
  }

  void _openEpisode(Episode ep) {
    if (!_canOpen(ep.index)) {
      _snack('Tập này đang khoá — chưa phát được.');
      return;
    }
    _pushPlayer(ep);
  }

  /// "Tiếp tục xem" từ dải resume — mở đúng tập đang dở, player tự seek chỗ cũ.
  void _resume(Episode ep) => _pushPlayer(ep);

  /// "Xem từ đầu" — mở tập 1 và bỏ qua tiến độ đã lưu (player không seek).
  void _restart() {
    final first = _episodes.isEmpty
        ? null
        : _episodes.firstWhere(
            (e) => e.index == 1,
            orElse: () => _episodes.first,
          );
    if (first == null) {
      _snack('Chưa có tập nào để phát.');
      return;
    }
    _pushPlayer(first, restart: true);
  }

  /// Dải "Xem tiếp dở" — hiện đầu trang chi tiết khi phim đang xem dở.
  Widget _resumeBar() => ResumeBar(
    key: ValueKey('resume:${_movie.id}'),
    prefs: widget.prefs,
    movie: _movie,
    // Khóa theo đúng nguồn đang xem ở trang này — nhất quán với nơi player ghi.
    sourceId: widget.api.source.id,
    refresh: _resumeRefresh,
    onResume: _resume,
    onRestart: _restart,
  );

  void _snack(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  // ----- Bố cục -----

  @override
  Widget build(BuildContext context) {
    // Desktop: 2 cột (thông tin trái | danh sách tập phải).
    if (MediaQuery.sizeOf(context).width >= Breakpoints.expanded) {
      return _buildWide();
    }
    return _buildNarrow();
  }

  Widget _buildNarrow() {
    return Scaffold(
      body: ContentWidth(
        maxWidth: 920,
        child: CustomScrollView(
          controller: _scroll,
          slivers: [
            _buildHeader(),
            SliverToBoxAdapter(child: _resumeBar()),
            SliverToBoxAdapter(
              child: _InfoSection(
                movie: _movie,
                loading: _loadingDetail,
                detailError: _detailError,
                onRetryDetail: _loadDetail,
              ),
            ),
            SliverToBoxAdapter(
              child: RelatedMovies(
                // Key theo id — mở liên quan đẩy DetailPage mới nên state này
                // tạo lại, nhưng giữ key phòng trường hợp tái dùng cùng state.
                key: ValueKey('related:${_movie.id}'),
                api: widget.api,
                movie: _movie,
                onTap: _openMovie,
              ),
            ),
            SliverToBoxAdapter(child: _episodesHeader()),
            _buildEpisodeSliver(),
            const SliverToBoxAdapter(child: SizedBox(height: 8)),
          ],
        ),
      ),
      bottomNavigationBar: _playBar(),
    );
  }

  Widget _buildWide() {
    return Scaffold(
      appBar: AppBar(
        title: Text(_movie.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(width: 400, child: _leftPane()),
          const VerticalDivider(width: 1),
          Expanded(child: _rightPane()),
        ],
      ),
    );
  }

  Widget _leftPane() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RepaintBoundary(child: _LeftHero(movie: _movie)),
                _resumeBar(),
                _InfoSection(
                  movie: _movie,
                  loading: _loadingDetail,
                  detailError: _detailError,
                  onRetryDetail: _loadDetail,
                ),
              ],
            ),
          ),
        ),
        _widePlayBar(),
      ],
    );
  }

  Widget _rightPane() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _episodesHeader(),
        Expanded(
          child: CustomScrollView(
            controller: _scroll,
            slivers: [
              _buildEpisodeSliver(),
              // Dải phim liên quan nằm cuối danh sách tập, cuộn chung.
              SliverToBoxAdapter(
                child: RelatedMovies(
                  key: ValueKey('related:${_movie.id}'),
                  api: widget.api,
                  movie: _movie,
                  onTap: _openMovie,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ----- Header -----

  Widget _buildHeader() {
    final p = context.palette;
    return SliverAppBar(
      pinned: true,
      expandedHeight: 320,
      stretch: true,
      foregroundColor: Colors.white,
      backgroundColor: p.accent,
      surfaceTintColor: Colors.transparent,
      flexibleSpace: FlexibleSpaceBar(
        stretchModes: const [StretchMode.zoomBackground],
        titlePadding: const EdgeInsets.symmetric(horizontal: 56, vertical: 14),
        title: LayoutBuilder(
          builder: (context, c) {
            // Chỉ hiện tên khi đã thu gọn thành thanh appbar.
            final collapsed = c.maxHeight <= kToolbarHeight + 32;
            return AnimatedOpacity(
              opacity: collapsed ? 1 : 0,
              duration: AppMotion.hover,
              curve: AppMotion.curve,
              child: Text(
                _movie.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16,
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            );
          },
        ),
        background: RepaintBoundary(child: _HeaderBackground(movie: _movie)),
      ),
    );
  }

  // ----- Danh sách tập -----

  Widget _episodesHeader() {
    final theme = Theme.of(context);
    final total = _movie.episodeTotal;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
      child: Row(
        children: [
          Text(
            'Danh sách tập',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 8),
          if (total > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: context.surface.accentWash,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '$total',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: context.palette.accentOnSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEpisodeSliver() {
    if (_episodes.isEmpty && _loadingEpisodes) {
      return const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.fromLTRB(14, 8, 14, 24),
          child: Column(
            children: [
              EpisodeRowSkeleton(),
              EpisodeRowSkeleton(),
              EpisodeRowSkeleton(),
              EpisodeRowSkeleton(),
            ],
          ),
        ),
      );
    }
    if (_episodes.isEmpty && _episodeError != null) {
      return SliverToBoxAdapter(
        child: ErrorView(message: _episodeError!, onRetry: _loadMoreEpisodes),
      );
    }
    if (_episodes.isEmpty) {
      return const SliverToBoxAdapter(
        child: EmptyView(
          icon: Icons.video_library_outlined,
          message: 'Chưa có tập nào cho phim này.',
          hint: 'Nguồn chưa cập nhật tập — thử lại sau nhé.',
        ),
      );
    }
    return SliverList.separated(
      itemCount: _episodes.length + 1,
      separatorBuilder: (_, _) =>
          const Divider(height: 1, indent: 62, endIndent: 16),
      itemBuilder: (context, index) {
        if (index == _episodes.length) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Center(
              child: _hasMoreEpisodes
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    )
                  : Text(
                      '— Hết ${_episodes.length} tập —',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
            ),
          );
        }
        final ep = _episodes[index];
        return _EpisodeTile(episode: ep, onTap: () => _openEpisode(ep));
      },
    );
  }

  // ----- Bar phát (narrow: ghim đáy; wide: đáy cột trái) -----

  Widget? _playBar() {
    // Nút phát dựng ngay khi có chỗ phát — không chờ episodes về để tránh
    // pop-in dời layout. Đang tải thì giữ nguyên chiều cao 1 nút bằng skeleton.
    final noEpisodes = _episodes.isEmpty && !_loadingEpisodes;
    if (noEpisodes && _movie.episodeCurrent == 0) {
      return _movie.hasSeries ? null : _playBarContent();
    }
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: _playBarContent(),
      ),
    );
  }

  Widget _widePlayBar() {
    final noEpisodes = _episodes.isEmpty && !_loadingEpisodes;
    if (noEpisodes && _movie.episodeCurrent == 0) {
      return _movie.hasSeries ? const SizedBox.shrink() : _playBarContent();
    }
    return Container(
      decoration: BoxDecoration(
        color: context.palette.windowBg,
        border: Border(top: BorderSide(color: context.palette.divider)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: _playBarContent(),
        ),
      ),
    );
  }

  Widget _playBarContent() {
    final loading = _episodes.isEmpty && _loadingEpisodes;
    if (loading) {
      return const SkeletonBox(
        height: 44,
        borderRadius: BorderRadius.all(Radius.circular(10)),
      );
    }
    final ep = _defaultEpisode();
    return FilledButton.icon(
      onPressed: ep == null ? null : () => _openEpisode(ep),
      icon: const Icon(Icons.play_arrow_rounded),
      label: Text(ep == null ? 'Chưa có tập' : 'Xem ngay'),
    );
  }

  /// Tập mở khi bấm "Xem ngay": ưu tiên tập hiện tại (đang ra dở / đã xem),
  /// không có thì tập đầu. `null` khi chưa có tập nào để phát.
  Episode? _defaultEpisode() {
    final idx = _movie.episodeCurrent;
    if (idx > 0) {
      for (final e in _episodes) {
        if (e.season == 1 && e.index == idx) return e;
      }
    }
    return _episodes.isEmpty ? null : _episodes.first;
  }
}

/// Nền header: poster phóng to + làm mờ + gradient, cùng poster nhỏ nổi lên.
class _HeaderBackground extends StatelessWidget {
  final Movie movie;
  const _HeaderBackground({required this.movie});

  @override
  Widget build(BuildContext context) {
    final url = movie.backdrop.isNotEmpty ? movie.backdrop : movie.poster;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (url.isNotEmpty)
          // Ảnh nền làm mờ -> giải mã cỡ nhỏ là đủ (disk cache qua MovieCover).
          MovieCover(url: url, fit: BoxFit.cover, placeholderIconSize: 44),
        BackdropFilter(
          // Blur toàn vùng là nguồn drop-frame chính khi cuộn header pinned
          // (phải composite cả vùng). Hạ sigma từ mặc định để mượt trên máy yếu
          // mà mắt thường khó thấy khác biệt — blur nhẹ đủ vì sau là ảnh cùng
          // một sắc.
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(color: Colors.black.withValues(alpha: 0.35)),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: 0.15),
                Colors.black.withValues(alpha: 0.75),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 64, 16, 18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Poster nổi lên trên nền — bo góc + bóng tách khỏi backdrop.
              _poster(context),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      movie.title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      movie.originTitle.isNotEmpty
                          ? movie.originTitle
                          : movie.lang.isNotEmpty
                          ? movie.lang
                          : movie.quality,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                      ),
                    ),
                    if (movie.status.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      _statusPill(movie.status),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _poster(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x55000000),
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: RepaintBoundary(
        child: MovieCover(
          url: movie.poster,
          width: 110,
          height: 152,
          fit: BoxFit.cover,
          radius: 12,
          placeholderIconSize: 32,
        ),
      ),
    );
  }

  Widget _statusPill(String status) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Header dọc cho cột trái desktop.
class _LeftHero extends StatelessWidget {
  final Movie movie;
  const _LeftHero({required this.movie});

  @override
  Widget build(BuildContext context) {
    final url = movie.backdrop.isNotEmpty ? movie.backdrop : movie.poster;
    // Không đặt chiều cao cố định: Stack tự co theo cột nội dung -> không tràn.
    return Stack(
      children: [
        Positioned.fill(
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (url.isNotEmpty)
                MovieCover(
                  url: url,
                  fit: BoxFit.cover,
                  placeholderIconSize: 48,
                ),
              BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                child: Container(color: Colors.black.withValues(alpha: 0.4)),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.1),
                      Colors.black.withValues(alpha: 0.7),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              MovieCover(
                url: movie.poster,
                width: 140,
                height: 196,
                radius: 12,
                placeholderIconSize: 40,
              ),
              const SizedBox(height: 14),
              Text(
                movie.title,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                movie.originTitle.isNotEmpty ? movie.originTitle : movie.lang,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
              if (movie.status.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    movie.status,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Phần thông tin: chất lượng/ngôn ngữ, thể loại, tóm tắt (gấp mở), meta.
class _InfoSection extends StatelessWidget {
  final Movie movie;
  final bool loading;
  final String? detailError;
  final VoidCallback onRetryDetail;
  const _InfoSection({
    required this.movie,
    required this.loading,
    required this.detailError,
    required this.onRetryDetail,
  });

  @override
  Widget build(BuildContext context) {
    if (loading) return const DetailHeroSkeleton();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (detailError != null)
            _ErrorBanner(message: detailError!, onRetry: onRetryDetail),
          _MetaRow(movie: movie),
          if (movie.genres.isNotEmpty) ...[
            const SizedBox(height: 14),
            _Genres(genres: movie.genres),
          ],
          if (movie.description.isNotEmpty) ...[
            const SizedBox(height: 4),
            _Synopsis(description: movie.description),
          ],
        ],
      ),
    );
  }
}

/// Banner nhẹ báo lỗi tải chi tiết — số liệu đang hiện có thể là bản cũ từ danh
/// sách. Có nút thử lại; ẩn khi tải lại thành công.
class _ErrorBanner extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorBanner({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: scheme.errorContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(AppControl.radius),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 18,
              color: scheme.onErrorContainer,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Không tải được chi tiết: $message',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onErrorContainer,
                ),
              ),
            ),
            TextButton(onPressed: onRetry, child: const Text('Thử lại')),
          ],
        ),
      ),
    );
  }
}

/// Dòng chất lượng · năm · ngôn ngữ · danh sách quốc gia.
class _MetaRow extends StatelessWidget {
  final Movie movie;
  const _MetaRow({required this.movie});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    final tags = <String>[
      if (movie.quality.isNotEmpty) movie.quality,
      if (movie.yearLabel.isNotEmpty) movie.yearLabel,
      if (movie.lang.isNotEmpty) movie.lang,
      ...movie.countries,
    ];
    return Wrap(
      spacing: 12,
      runSpacing: 6,
      children: [
        for (final t in tags)
          Text(
            t,
            style: theme.textTheme.bodySmall?.copyWith(color: p.textSecondary),
          ),
      ],
    );
  }
}

class _Genres extends StatelessWidget {
  final List<String> genres;
  const _Genres({required this.genres});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final g in genres)
          Chip(
            label: Text(g),
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
      ],
    );
  }
}

/// Tóm tắt gấp mở — AnimatedSize cho mượt, không nhảy cache khi parent rebuild.
class _Synopsis extends StatefulWidget {
  final String description;
  const _Synopsis({required this.description});

  @override
  State<_Synopsis> createState() => _SynopsisState();
}

class _SynopsisState extends State<_Synopsis> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = widget.description.trim();
    if (text.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Giới thiệu',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        AnimatedSize(
          duration: AppMotion.swap,
          alignment: Alignment.topCenter,
          child: Text(
            text,
            maxLines: _expanded ? null : 4,
            overflow: _expanded ? null : TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(height: 1.6),
          ),
        ),
        // Chỉ hiện nút khi nội dung thực sự dài hơn 4 dòng.
        LayoutBuilder(
          builder: (context, c) {
            final span = TextPainter(
              text: TextSpan(
                text: text,
                style: theme.textTheme.bodyMedium?.copyWith(height: 1.6),
              ),
              maxLines: 4,
              textDirection: Directionality.of(context),
            )..layout(maxWidth: c.maxWidth);
            if (!span.didExceedMaxLines) return const SizedBox.shrink();
            return Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: () => setState(() => _expanded = !_expanded),
                child: Text(_expanded ? 'Thu gọn' : 'Xem thêm'),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// Một dòng tập trong danh sách: số tập trong ô bo góc + tên + server + chevron.
class _EpisodeTile extends StatelessWidget {
  final Episode episode;
  final VoidCallback onTap;
  const _EpisodeTile({required this.episode, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    return ListTile(
      onTap: onTap,
      dense: true,
      leading: Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: context.surface.accentWash,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          '${episode.index}',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ),
      title: Row(
        children: [
          Flexible(
            child: Text(
              episode.name.isEmpty ? episode.label : episode.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium,
            ),
          ),
          if (episode.serverName.isNotEmpty) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: p.cardBg,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                episode.serverName,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: p.textSecondary,
                ),
              ),
            ),
          ],
        ],
      ),
      trailing: Icon(Icons.chevron_right, size: 18, color: p.textFaint),
    );
  }
}
