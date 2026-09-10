import 'package:flutter/material.dart';

import '../models/episode.dart';
import '../models/movie.dart';
import '../services/aggregate/source_api_pool.dart';
import '../services/movie_api.dart';
import '../services/prefs.dart';
import '../theme/tokens.dart';
import '../utils/responsive.dart';
import '../widgets/mirror_source_bar.dart';
import '../widgets/load_more_footer.dart';
import '../widgets/related_movies.dart';
import '../widgets/resume_bar.dart';
import '../widgets/section_header.dart';
import '../widgets/skeleton.dart';
import '../widgets/status_views.dart';
import 'category_movies_page.dart';
import 'detail/detail_header.dart';
import 'detail/episode_list.dart';
import 'detail/info_section.dart';
import 'player_page.dart';

/// Trang chi tiết phim: thông tin đầy đủ + danh sách tập.
///
/// UI theo DNA "Grid" (port cùng hệ với `me-truyen-chu`): header bìa phóng to
/// làm mờ + gradient, poster nổi lên, meta/status là pill, tóm tắt gấp mở
/// "Xem thêm", danh sách tập là các dòng (tile) cuộn vô hạn. Mọi màu từ token
/// qua `context.palette` — không gõ hex trong widget. Desktop: 2 cột.
///
/// Các mảnh giao diện nằm ở `pages/detail/` (header, info, danh sách tập); file
/// này chỉ giữ state + bố cục.
class DetailPage extends StatefulWidget {
  /// Facade của **nguồn mà phim này thuộc về** — không nhất thiết là nguồn đang
  /// chọn, vì trang chủ gom mọi nguồn đang bật.
  final MovieApi api;

  /// Kho facade theo nguồn, để đổi sang xem phim ở nguồn khác.
  final SourceApiPool pool;
  final Prefs prefs;
  final Movie movie;
  const DetailPage({
    super.key,
    required this.api,
    required this.pool,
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

  /// Tiến độ từng tập (`"mùa:tập"` -> 0..1), đọc một lần rồi tra bảng.
  Map<String, double> _progress = const {};

  // ----- Bộ lọc danh sách tập -----
  String? _server;
  String _epQuery = '';
  bool _descending = false;

  /// Từ ngần này tập trở lên mới hiện ô tìm + nút đảo thứ tự; ít hơn thì cuộn
  /// một cái là thấy hết, thêm công cụ chỉ tổ rối.
  static const int _toolsThreshold = 12;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _readProgress();
    _loadDetail();
    // Nguồn metadata (không phát được) không có tập để tải.
    if (_canStream) _loadMoreEpisodes();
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

  void _readProgress() {
    _progress = widget.prefs.watchProgress.movieProgress(
      widget.api.source,
      _movie.id,
    );
  }

  /// Tải chi tiết đầy đủ hơn. Lỗi mạng không chặn cả trang — giữ bản từ danh
  /// sách và báo banner để người dùng biết số liệu có thể đang cũ.
  Future<void> _loadDetail() async {
    setState(() => _detailError = null);
    try {
      final full = await widget.api.fetchMovieDetail(_movie.id);
      // Giữ lại số liệu đã có cho nguồn nào trang chi tiết mỏng hơn — và giữ cả
      // nguồn gốc + danh sách nguồn trùng, thứ backend không hề biết tới.
      if (mounted && full.title.isNotEmpty) {
        setState(() => _movie = full.fillGapsFrom(_movie));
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

  /// Mở phim liên quan (cùng nguồn): đẩy trang chi tiết mới của phim đó.
  void _openMovie(Movie m) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DetailPage(
          api: widget.api,
          pool: widget.pool,
          prefs: widget.prefs,
          movie: m.withOrigin(widget.api.source.id),
        ),
      ),
    );
  }

  /// Xem đúng phim này nhưng ở **nguồn khác**.
  ///
  /// `pushReplacement` chứ không `push`: đổi qua lại vài nguồn rồi bấm quay lại
  /// mà phải bấm năm lần mới thoát được trang phim là hỏng điều hướng.
  void _openMirror(Movie picked) {
    final siblings = <Movie>[
      _movie.withOrigin(_movie.sourceId.isEmpty
          ? widget.api.source.id
          : _movie.sourceId),
      for (final other in _movie.mirrors)
        if (other.sourceId != picked.sourceId) other,
    ];
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => DetailPage(
          api: widget.pool.of(picked.sourceId),
          pool: widget.pool,
          prefs: widget.prefs,
          movie: picked.withOrigin(picked.sourceId, mirrors: siblings),
        ),
      ),
    );
  }

  void _openGenre(String genre) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CategoryMoviesPage(
          api: widget.api,
          pool: widget.pool,
          prefs: widget.prefs,
          genre: genre,
        ),
      ),
    );
  }

  /// Mọi đường mở player đều đi qua đây — sau khi pop thì cho ResumeBar đọc lại
  /// tiến độ vừa cập nhật (SharedPreferences cập nhật cache bộ nhớ đồng bộ khi
  /// `setString` nên đọc ngay sau pop là thấy giá trị mới).
  void _pushPlayer(Episode ep, {bool restart = false}) {
    // Phòng hờ: mọi lối vào play bar/tập đều đã gât theo `streams`, nhưng nếu
    // vô tình ai đó gọi thì không push vào player của nguồn metadata.
    if (!_canStream) return;
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => PlayerPage(
              api: widget.api,
              prefs: widget.prefs,
              movie: _movie,
              episode: ep,
              episodes: _episodes,
              startFromBeginning: restart,
            ),
          ),
        )
        .then((_) {
          if (!mounted) return;
          _resumeRefresh.value++;
          // Dấu "đã xem" trên danh sách tập phải khớp ngay khi quay ra, kể cả
          // khi người dùng nhảy sang tập khác ngay trong player.
          setState(_readProgress);
        });
  }

  void _openEpisode(Episode ep) => _pushPlayer(ep);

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
            SliverToBoxAdapter(child: _sourceBar()),
            SliverToBoxAdapter(child: _resumeBar()),
            SliverToBoxAdapter(child: _infoSection()),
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
            // Nguồn không phát được thì không có danh sách tập — chỉ thông tin.
            if (_canStream) ...[
              SliverToBoxAdapter(child: _episodesHeader()),
              SliverToBoxAdapter(child: _episodeToolbar()),
              _buildEpisodeSliver(),
              const SliverToBoxAdapter(child: SizedBox(height: 8)),
            ],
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

  /// Dải chọn nguồn khi phim có mặt ở nhiều nguồn — tự ẩn khi chỉ có một.
  Widget _sourceBar() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpace.loose),
    child: MirrorSourceBar(movie: _movie, onPick: _openMirror),
  );

  Widget _infoSection() => DetailInfoSection(
    movie: _movie,
    loading: _loadingDetail,
    detailError: _detailError,
    onRetryDetail: _loadDetail,
    onGenreTap: _openGenre,
  );

  Widget _leftPane() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RepaintBoundary(child: DetailLeftHero(movie: _movie)),
                _resumeBar(),
                _sourceBar(),
                _infoSection(),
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
        // Nguồn không phát được thì không có danh sách tập — chỉ phim liên quan.
        if (_canStream) ...[
          _episodesHeader(),
          _episodeToolbar(),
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
        ] else
          Expanded(
            child: SingleChildScrollView(
              child: RelatedMovies(
                key: ValueKey('related:${_movie.id}'),
                api: widget.api,
                movie: _movie,
                onTap: _openMovie,
              ),
            ),
          ),
      ],
    );
  }

  // ----- Header -----

  Widget _buildHeader() {
    final p = context.palette;
    // Header cao 320 trên màn 640 (điện thoại nằm ngang / cửa sổ thấp) là chiếm
    // trọn khung nhìn: không thấy nổi nút phát nào cho tới khi cuộn.
    final height = MediaQuery.sizeOf(context).height < 640 ? 220.0 : 320.0;
    return SliverAppBar(
      pinned: true,
      expandedHeight: height,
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
        background: RepaintBoundary(
          child: DetailHeaderBackground(movie: _movie),
        ),
      ),
    );
  }

  // ----- Danh sách tập -----

  /// Các máy chủ có trong danh sách tập, theo thứ tự gặp đầu tiên.
  List<String> get _servers {
    final out = <String>[];
    for (final e in _episodes) {
      if (e.serverName.isNotEmpty && !out.contains(e.serverName)) {
        out.add(e.serverName);
      }
    }
    return out;
  }

  /// Danh sách tập sau khi lọc máy chủ + từ khoá, đảo chiều nếu đang xếp ngược.
  List<Episode> get _visibleEpisodes {
    final q = _epQuery.trim().toLowerCase();
    final out = <Episode>[
      for (final e in _episodes)
        if ((_server == null || e.serverName == _server) &&
            (q.isEmpty ||
                '${e.index}' == q ||
                e.name.toLowerCase().contains(q) ||
                e.label.toLowerCase().contains(q)))
          e,
    ];
    return _descending ? out.reversed.toList() : out;
  }

  Widget _episodesHeader() {
    final total = _movie.episodeTotal;
    final shown = _visibleEpisodes.length;
    // Đang lọc thì đếm số đang hiện, không phải tổng — "412 tập" trên một danh
    // sách vừa lọc còn 3 dòng là con số vô nghĩa.
    final filtered = _server != null || _epQuery.trim().isNotEmpty;
    final label = filtered
        ? '$shown tập khớp'
        : (total > 0 ? '$total tập' : (shown > 0 ? '$shown tập' : null));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.loose),
      child: SectionHeader(title: 'Danh sách tập', trailingText: label),
    );
  }

  Widget _episodeToolbar() => EpisodeToolbar(
    servers: _servers,
    server: _server,
    onServer: (s) => setState(() => _server = s),
    descending: _descending,
    onToggleOrder: () => setState(() => _descending = !_descending),
    query: _epQuery,
    onQuery: (q) => setState(() => _epQuery = q),
    showTools: _episodes.length >= _toolsThreshold,
  );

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

    final visible = _visibleEpisodes;
    if (visible.isEmpty) {
      return SliverToBoxAdapter(
        child: EmptyView(
          icon: Icons.filter_alt_off_outlined,
          message: 'Không có tập nào khớp',
          hint: 'Bỏ bớt bộ lọc để thấy lại đủ ${_episodes.length} tập.',
          action: FilledButton.tonal(
            onPressed: () => setState(() {
              _server = null;
              _epQuery = '';
            }),
            child: const Text('Bỏ lọc'),
          ),
        ),
      );
    }

    final current = _defaultEpisode();
    return SliverList.separated(
      itemCount: visible.length + 1,
      separatorBuilder: (_, _) =>
          const Divider(height: 1, indent: 62, endIndent: 16),
      itemBuilder: (context, index) {
        if (index == visible.length) {
          return LoadMoreFooter(
            loading: _loadingEpisodes,
            hasMore: _hasMoreEpisodes || _episodeError != null,
            // Tải thêm hỏng giữa chừng: cho nút bấm lại thay vì spinner vĩnh cửu.
            onLoadMore: _episodeError != null ? _loadMoreEpisodes : null,
            total: visible.length,
            unitLabel: 'tập',
          );
        }
        final ep = visible[index];
        return EpisodeTile(
          episode: ep,
          progress: _progress['${ep.season}:${ep.index}'] ?? 0,
          isCurrent: current != null && _idOf(current) == _idOf(ep),
          onTap: () => _openEpisode(ep),
        );
      },
    );
  }

  // ----- Bar phát (narrow: ghim đáy; wide: đáy cột trái) -----

  /// Nguồn metadata thuần (OMDb) không phát được — tắt hẳn play bar + không tải
  /// danh sách tập vô ích, chỉ hiện thông tin phim.
  bool get _canStream => widget.api.can.streams;

  Widget? _playBar() {
    if (!_canStream) return null;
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
    if (!_canStream) return const SizedBox.shrink();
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
    // Nhãn nói rõ sẽ mở tập nào — "Xem ngay" trên bộ 400 tập không cho biết
    // mình sắp rơi vào tập mấy.
    final label = ep == null
        ? 'Chưa có tập'
        : (_movie.hasSeries ? 'Xem ${ep.label}' : 'Xem ngay');
    return FilledButton.icon(
      onPressed: ep == null ? null : () => _openEpisode(ep),
      icon: const Icon(Icons.play_arrow_rounded),
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
  }

  /// Tập mở khi bấm "Xem ngay": ưu tiên tập đang xem dở, rồi tập hiện tại của
  /// phim (đang ra tới), cuối cùng là tập đầu. `null` khi chưa có tập nào.
  Episode? _defaultEpisode() {
    if (_episodes.isEmpty) return null;
    // Tập dở gần nhất = tập có tiến độ > 0 mà chưa xem xong, chỉ số lớn nhất.
    Episode? inProgress;
    for (final e in _episodes) {
      final done = _progress['${e.season}:${e.index}'] ?? 0;
      if (done > 0 && done < 0.92) {
        if (inProgress == null || e.index > inProgress.index) inProgress = e;
      }
    }
    if (inProgress != null) return inProgress;

    final idx = _movie.episodeCurrent;
    if (idx > 0) {
      for (final e in _episodes) {
        if (e.season == 1 && e.index == idx) return e;
      }
    }
    return _episodes.first;
  }
}
