import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/movie.dart';
import '../models/watch.dart';
import '../services/aggregate/source_api_pool.dart';
import '../services/movie_api.dart';
import '../services/new_episodes.dart';
import '../services/prefs.dart';
import '../theme/glass_card.dart';
import '../theme/tokens.dart';
import '../utils/responsive.dart';
import '../utils/route_observer.dart';
import '../widgets/movie_cover.dart';
import '../widgets/pill_choice.dart';
import '../widgets/section_header.dart';
import '../widgets/status_views.dart';
import 'detail_page.dart';
import 'player_route.dart';

/// Thứ tự sắp xếp của tab "Đang xem".
enum WatchSort {
  recent('Mới xem'),
  almostDone('Sắp xong'),
  title('Tên A→Z');

  final String label;
  const WatchSort(this.label);
}

/// Tab "Đang xem": danh sách phim đang xem dở, đọc từ `LocalWatchingStore`
/// (cục bộ, gom mọi nguồn). Dàn **hàng ngang** (poster trái, thông tin giữa,
/// tập + tiến độ phải) — port đúng bố cục danh sách của app đọc truyện.
///
/// Nhóm theo nguồn khi có >1 nguồn; vuốt trái để **ẩn** (kèm hoàn tác) — ẩn
/// chứ không xoá, vị trí phát dở còn nguyên và nhóm "Đang ẩn" luôn mở lại được.
class WatchingPage extends StatefulWidget {
  final MovieApi api;

  /// Kho facade theo nguồn — mở phim bằng đúng nguồn nó đến từ.
  final SourceApiPool pool;
  final Prefs prefs;
  final ValueListenable<int> refreshTrigger;

  /// AppShell truyền để nút "Xem phim ngay" nhảy được sang tab Phim mới.
  final VoidCallback? onEmptyAction;

  /// AppShell truyền để màn trống chỉ được đường sang tab Cài đặt — nơi duy
  /// nhất còn giữ Sao lưu & Đồng bộ.
  final VoidCallback? onOpenSettings;
  const WatchingPage({
    super.key,
    required this.api,
    required this.pool,
    required this.prefs,
    required this.refreshTrigger,
    this.onEmptyAction,
    this.onOpenSettings,
  });

  @override
  State<WatchingPage> createState() => _WatchingPageState();
}

class _WatchingPageState extends State<WatchingPage> with RouteAware {
  List<Watch> _items = const [];
  WatchSort _sort = WatchSort.recent;

  /// Có đang mở nhóm "Đang ẩn" ra xem không.
  bool _showHidden = false;

  /// Lượt soát tập mới — chạy ngầm sau khi danh sách đã hiện.
  late final NewEpisodeChecker _checker = NewEpisodeChecker(
    store: widget.prefs.localWatching,
    probe: _probeEpisodes,
  );

  /// Facade mượn theo nguồn cho lượt soát, dùng lại giữa các phim cùng nguồn và
  /// thả ra khi rời màn — dựng một facade cho mỗi phim là dựng 20 client HTTP
  /// cho một lượt.
  final Map<String, MovieApi> _probeApis = {};

  @override
  void initState() {
    super.initState();
    _reload();
    widget.refreshTrigger.addListener(_reload);
    // Kho là nguồn sự thật, `_items` chỉ là bản chụp. Nghe thẳng kho thay vì
    // rải `_reload()` ở từng chỗ ghi: player ghi tiến độ mỗi 5 giây, đồng bộ
    // kéo về, trộn sao lưu cũng ghi — không đường nào nhớ hết, mà quên một chỗ
    // là danh sách đứng hình đúng như lúc mở tab.
    widget.prefs.localWatching.addListener(_onStoreChanged);
    _checkNewEpisodes();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != null) appRouteObserver.subscribe(this, route);
  }

  /// Route đè lên vừa đóng và tab hiện ra trở lại — trả nợ mà [_onStoreChanged]
  /// đã hoãn trong lúc bị che.
  @override
  void didPopNext() {
    if (_pendingReload) _reload();
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    for (final api in _probeApis.values) {
      if (api != widget.api) api.dispose();
    }
    widget.refreshTrigger.removeListener(_reload);
    widget.prefs.localWatching.removeListener(_onStoreChanged);
    super.dispose();
  }

  /// Đi hỏi các nguồn xem phim nào ra thêm tập, rồi nạp lại danh sách để huy
  /// hiệu "N tập mới" hiện lên.
  ///
  /// Chạy ngầm và nuốt lỗi: không soát được thì màn hình vẫn y nguyên, người
  /// dùng không mất gì. Bộ soát tự siết TTL nên gọi thoải mái mỗi lần mở tab.
  Future<void> _checkNewEpisodes() async {
    final fresh = await _checker.run();
    // Danh sách đang hiện là bản chụp lúc nạp — số tập mới nằm trong kho, phải
    // đọc lại mới thấy.
    if (fresh > 0 && mounted) _reload();
  }

  /// Hỏi số tập đã ra của một phim. Nuốt lỗi thành `0` = không biết: một nguồn
  /// chết không được phép làm hỏng cả lượt soát.
  Future<int> _probeEpisodes(String sourceId, String movieId) async {
    final source = widget.api.sourceById(sourceId);
    if (source == null) return 0; // nguồn lạ (file sao lưu từ bản khác)
    final api = _probeApis.putIfAbsent(
      sourceId,
      () => sourceId == widget.api.source.id
          ? widget.api
          : MovieApi(source: source),
    );
    final movie = await api.fetchMovieDetail(movieId);
    return movie.episodeCurrent;
  }

  /// Kho đổi trong lúc trang bị route khác che (player, chi tiết) — nợ một lượt
  /// nạp, trả lúc quay ra.
  bool _pendingReload = false;

  void _onStoreChanged() {
    if (!mounted) return;
    // Player nằm đè lên tab này và ghi tiến độ mỗi 5 giây. Danh sách dựng eager
    // tới 200 hàng, dựng lại từng ấy cho một màn không ai nhìn thấy là phí —
    // ghi nợ rồi trả gọn một lần lúc back ra.
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) {
      _pendingReload = true;
      return;
    }
    _reload();
  }

  void _reload() {
    if (!mounted) return;
    _pendingReload = false;
    setState(() => _items = _sorted(widget.prefs.localWatching.all()));
  }

  /// Sắp xếp theo [_sort]. Trả list mới — `localWatching.all()` là bản chép nên
  /// sort tại chỗ cũng an toàn, nhưng đổi kiểu sắp xếp cần chạy lại từ danh
  /// sách hiện có nên tách hàm cho gọn.
  List<Watch> _sorted(List<Watch> list) {
    final out = [...list];
    switch (_sort) {
      case WatchSort.recent:
        out.sort(
          (a, b) => (b.updatedAt ?? DateTime(1970)).compareTo(
            a.updatedAt ?? DateTime(1970),
          ),
        );
      case WatchSort.almostDone:
        // Gần xong nhất lên đầu; hoà thì mới xem trước.
        out.sort((a, b) {
          final c = b.progress.compareTo(a.progress);
          if (c != 0) return c;
          return (b.updatedAt ?? DateTime(1970)).compareTo(
            a.updatedAt ?? DateTime(1970),
          );
        });
      case WatchSort.title:
        out.sort(
          (a, b) => a.movie.title.toLowerCase().compareTo(
            b.movie.title.toLowerCase(),
          ),
        );
    }
    return out;
  }

  void _setSort(WatchSort s) {
    if (s == _sort) return;
    setState(() {
      _sort = s;
      _items = _sorted(_items);
    });
  }

  /// Giấu một phim khỏi danh sách, kèm snackbar hoàn tác.
  ///
  /// Giấu chứ không xoá: vị trí phát dở còn nguyên, đổi ý là xem tiếp đúng chỗ.
  /// Xoá hẳn thì máy kia vẫn giữ bản cũ và dựng phim đó dậy ở vòng đồng bộ sau
  /// — dọn mãi không sạch.
  Future<void> _hide(Watch w) async {
    // Dismissible đòi mục đã vuốt phải rời cây ngay, nên bỏ khỏi bản chụp
    // trước rồi mới ghi kho.
    setState(() => _items = _items.where((e) => e != w).toList());
    await widget.prefs.localWatching.setHidden(w.source, w.movie.id, true);
    if (!mounted) return;
    _reload();
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text('Đã ẩn "${w.movie.title}" khỏi danh sách.'),
          action: SnackBarAction(
            label: 'Hoàn tác',
            onPressed: () => _restore(w),
          ),
        ),
      );
  }

  /// Hiện lại một phim đã giấu.
  Future<void> _restore(Watch w) async {
    await widget.prefs.localWatching.setHidden(w.source, w.movie.id, false);
    if (mounted) _reload();
  }

  /// Mở "Sao lưu & Đồng bộ" trong sheet thay vì ghim cố định trên đầu tab.
  ///
  /// Khối đó cao ~140px và **không đổi theo dữ liệu**: ghim trên đầu là mỗi lần
  /// mở tab lại phải cuộn qua nó mới thấy phim đang xem — trên điện thoại nó ăn
  /// mất một phần tư màn hình cho một việc mỗi tháng làm một lần.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Đang xem'),
            if (_items.isNotEmpty)
              Text(
                '${_items.length} phim',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: context.palette.textFaint,
                ),
              ),
          ],
        ),
      ),
      body: _items.isEmpty && !(_showHidden && _hiddenCount > 0)
          ? _empty()
          : _groupedList(),
    );
  }

  /// Rỗng: vẫn chỉ đường tới phần nhập sao lưu — người vừa cài lại máy rơi
  /// đúng vào màn này, và file backup cũ là cách duy nhất lấy lại tiến độ.
  /// Chỉ *chỉ đường*, không nhúng: nơi giữ sao lưu bây giờ là tab Cài đặt.
  Widget _empty() => ListView(
    padding: const EdgeInsets.only(bottom: AppSpace.section),
    children: [
      SizedBox(
        height: 320,
        child: EmptyView(
          icon: Icons.play_circle_outline,
          message: _hiddenCount > 0
              ? 'Danh sách trống — $_hiddenCount phim đang ẩn'
              : 'Chưa xem phim nào',
          hint: _hiddenCount > 0
              ? null
              : 'Vào "Phim mới" chọn một bộ và bắt đầu xem nhé.',
          action: _hiddenCount > 0
              ? FilledButton.tonalIcon(
                  onPressed: () => setState(() => _showHidden = true),
                  icon: const Icon(Icons.visibility_outlined),
                  label: const Text('Xem phim đã ẩn'),
                )
              : widget.onEmptyAction == null
              ? null
              : FilledButton(
                  onPressed: widget.onEmptyAction,
                  child: const Text('Xem phim ngay'),
                ),
        ),
      ),
      if (widget.onOpenSettings != null)
        Center(
          child: TextButton.icon(
            onPressed: widget.onOpenSettings,
            icon: const Icon(Icons.settings_backup_restore, size: 18),
            label: const Text('Có sao lưu cũ? Mở Cài đặt để nhập lại'),
          ),
        ),
    ],
  );

  /// Danh sách hàng ngang không cần rộng bằng lưới poster: quá 900px thì dòng
  /// tiêu đề trôi xa poster, mắt phải quét ngang cả gang tay mới đọc xong hàng.
  static const double _maxWidth = 900;

  /// Gom theo nguồn: chỉ hiện nhóm khi nhiều hơn 1 nguồn (nếu 1 nguồn thì
  /// thẳng danh sách đơn). Danh sách các nguồn luôn theo thứ tự đăng ký.
  Widget _groupedList() {
    final groups = <String, List<Watch>>{};
    for (final w in _items) {
      groups.putIfAbsent(w.source, () => []).add(w);
    }
    final moreThanOne = groups.length > 1;
    // Ưu tiên nguồn đã đăng ký (theo thứ tự registry); nguồn lạ xếp sau.
    final ordered = <String>[
      for (final s in widget.api.sources)
        if (groups.containsKey(s.id)) s.id,
      for (final k in groups.keys)
        if (widget.api.sourceById(k) == null) k,
    ];
    final gutter = Breakpoints.isWide(context)
        ? AppSpace.loose
        : AppSpace.normal;

    return ContentWidth(
      maxWidth: _maxWidth,
      child: ListView(
        padding: EdgeInsets.fromLTRB(gutter, 0, gutter, AppSpace.section),
        children: [
          if (_items.length > 1) _sortBar(gutter),
          if (_hiddenCount > 0) _hiddenBar(_hiddenCount),
          for (final key in ordered) ...[
            if (moreThanOne)
              SectionHeader(
                title: _sourceLabel(key),
                trailingText: '${groups[key]!.length} phim',
              ),
            for (final w in groups[key]!)
              _WatchRow(
                watch: w,
                showSource: !moreThanOne,
                onHide: () => _hide(w),
                onDetail: () => _openDetail(w),
                onContinue: () => _continue(w),
              ),
          ],
          if (_showHidden) ...[
            SectionHeader(title: 'Đã ẩn', trailingText: '$_hiddenCount phim'),
            for (final w in widget.prefs.localWatching.hiddenList())
              _WatchRow(
                watch: w,
                showSource: !moreThanOne,
                hidden: true,
                onHide: () => _restore(w),
                onDetail: () => _openDetail(w),
                onContinue: () => _continue(w),
              ),
          ],
        ],
      ),
    );
  }

  /// Dải sắp xếp. Tràn qua lề ngang của [ListView] đúng [gutter] mỗi bên để
  /// pill đầu/cuối vẫn cuộn sát mép — dải cuộn ngang bị thụt vào trông như đã
  /// hết chỗ vuốt. Đo theo bề ngang thật của cột (không phải cả màn hình) để
  /// pill đầu vẫn thẳng hàng với các hàng phim khi [ContentWidth] bóp cột lại.
  ///
  /// Chốt chiều cao bằng pill là bắt buộc: [ListView] cho con cao vô hạn, mà
  /// [OverflowBox] luôn chiếm hết chỗ được cho -> cao vô hạn. Bản debug nổ
  /// assert; bản release im lặng đẩy mọi hàng phim ra vô cực — header báo
  /// "5 phim" mà màn trắng trơn.
  Widget _sortBar(double gutter) => Padding(
    padding: EdgeInsets.fromLTRB(0, AppSpace.normal, 0, AppSpace.tight),
    child: SizedBox(
      height: AppControl.pillHeight,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth + gutter * 2;
          return OverflowBox(
            minWidth: width,
            maxWidth: width,
            child: PillBar(
              padding: EdgeInsets.symmetric(horizontal: gutter),
              children: [
                for (final s in WatchSort.values)
                  PillChoice(
                    label: s.label,
                    selected: s == _sort,
                    onTap: () => _setSort(s),
                  ),
              ],
            ),
          );
        },
      ),
    ),
  );

  /// Số phim đang giấu — đọc thẳng từ kho, không giữ bản chụp: `_items` đã lọc
  /// sạch phim ẩn nên không đếm được từ đó.
  int get _hiddenCount => widget.prefs.localWatching.hiddenCount;

  /// Thanh "Đang ẩn N phim" — lối vào duy nhất để lấy lại đồ đã giấu, nên nó
  /// phải nằm ngay trên danh sách chứ không nấp trong menu cài đặt.
  Widget _hiddenBar(int count) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.normal),
      child: Row(
        children: [
          Icon(
            Icons.visibility_off_outlined,
            size: 16,
            color: palette.textFaint,
          ),
          const SizedBox(width: AppSpace.tight + 2),
          Expanded(
            child: Text(
              'Đang ẩn $count phim',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: palette.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () => setState(() => _showHidden = !_showHidden),
            child: Text(_showHidden ? 'Thu lại' : 'Xem'),
          ),
        ],
      ),
    );
  }

  /// Nhãn nguồn cho tiêu đề nhóm — nguồn lạ dùng chính id.
  String _sourceLabel(String id) => widget.api.sourceById(id)?.label ?? id;

  void _openDetail(Watch w) {
    _markSeen(w);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DetailPage(
          // Danh sách "Đang xem" gom mọi nguồn — mở bằng đúng nguồn của
          // bản ghi, không phải nguồn đang chọn.
          api: widget.pool.of(w.source),
          pool: widget.pool,
          prefs: widget.prefs,
          movie: w.movie.withOrigin(w.source),
        ),
      ),
    );
  }

  /// Nút "Xem tiếp" mở thẳng player ở đúng tập đang dở.
  void _continue(Watch w) {
    _markSeen(w);
    Navigator.of(context).push(
      playerRoute(
        // Mở bằng đúng nguồn của bản ghi (như `_openDetail`): nguồn đang chọn
        // không biết id phim của nguồn khác, và tiến độ sẽ ghi nhầm chỗ.
        api: widget.pool.of(w.source),
        prefs: widget.prefs,
        movie: w.movie,
        episode: w.toEpisode(),
      ),
    );
  }

  /// Mở phim ra là đã nhìn thấy chỗ mới — tắt huy hiệu ngay, không đợi xem
  /// xong tập. Huy hiệu đỏ mãi sau khi đã xem thì lần sau không ai tin nó.
  Future<void> _markSeen(Watch w) async {
    if (w.freshEpisodes <= 0) return;
    await widget.prefs.localWatching.markSeen(w.source, w.movie.id);
    if (mounted) _reload();
  }
}

/// Một hàng phim trong "Đang xem": poster trái, thông tin giữa, tập + tiến độ
/// phải. Vuốt trái để ẩn. Bấm nút phát để xem tiếp (mở thẳng player).
class _WatchRow extends StatelessWidget {
  final Watch watch;

  /// Vuốt trái để ẩn — hoặc, ở nhóm "Đã ẩn", bấm nút mắt để hiện lại.
  final VoidCallback onHide;
  final VoidCallback onDetail;
  final VoidCallback onContinue;

  /// Hàng thuộc nhóm "Đã ẩn": mờ đi, không vuốt được nữa (vuốt tiếp thì ẩn cái
  /// đã ẩn — vô nghĩa), đổi nút phải thành nút hiện lại.
  final bool hidden;

  /// Hiện tên nguồn trong hàng. Khi danh sách đã chia nhóm theo nguồn thì tắt
  /// đi — nhắc lại "KKPhim" ở từng hàng dưới đúng cái tiêu đề "KKPhim" là rác.
  final bool showSource;

  const _WatchRow({
    required this.watch,
    required this.onHide,
    required this.onDetail,
    required this.onContinue,
    this.showSource = true,
    this.hidden = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final movie = watch.movie;
    // Màn hẹp: bỏ cột phải, dồn tập/nguồn xuống dòng phụ. Giữ nguyên cả ba khối
    // trên điện thoại thì tên phim chỉ còn ~40% bề ngang, cắt cụt ngay từ chữ
    // thứ tư.
    final narrow = MediaQuery.sizeOf(context).width < 400;
    return Semantics(
      button: true,
      label: _semanticLabel(),
      hint: 'Mở chi tiết phim',
      excludeSemantics: true,
      child: Dismissible(
        key: ValueKey('${watch.source}:${movie.id}'),
        direction: hidden ? DismissDirection.none : DismissDirection.endToStart,
        onDismissed: (_) => onHide(),
        background: _dismissBackground(theme, scheme),
        child: Opacity(
          opacity: hidden ? 0.6 : 1,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.tight),
            child: GlassCard(
              onTap: onDetail,
              padding: const EdgeInsets.all(12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Poster phim (dọc 2:3). Shadow của card bên ngoài, đừng thêm
                  // riêng ở đây để mỗi hàng chỉ một lớp shadow khi cuộn dài.
                  MovieCover(
                    url: movie.poster,
                    width: 66,
                    height: 99,
                    radius: 8,
                    placeholderIconSize: 22,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          movie.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            height: 1.25,
                          ),
                        ),
                        if (watch.freshEpisodes > 0) ...[
                          const SizedBox(height: 4),
                          _FreshPill(count: watch.freshEpisodes),
                        ],
                        const SizedBox(height: 3),
                        Text(
                          _subtitle(movie, narrow),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: context.palette.textFaint,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _ProgressRow(watch: watch),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (hidden)
                    IconButton(
                      tooltip: 'Hiện lại',
                      icon: const Icon(Icons.visibility_outlined),
                      onPressed: onHide,
                    )
                  else if (narrow)
                    _ContinueButton(scheme: scheme, onContinue: onContinue)
                  else
                    _Trailing(
                      watch: watch,
                      scheme: scheme,
                      showSource: showSource,
                      onContinue: onContinue,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Nền lộ ra khi vuốt — có **chữ** chứ không mỗi icon: người vuốt nửa chừng
  /// cần biết chắc mình đang ẩn chứ không phải xoá mất tiến độ.
  Widget _dismissBackground(ThemeData theme, ColorScheme scheme) => Container(
    margin: const EdgeInsets.symmetric(vertical: AppSpace.tight),
    decoration: BoxDecoration(
      color: scheme.errorContainer,
      borderRadius: BorderRadius.circular(AppCard.radius),
    ),
    alignment: Alignment.centerRight,
    padding: const EdgeInsets.only(right: AppSpace.section),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.visibility_off_outlined, color: scheme.onErrorContainer),
        const SizedBox(width: AppSpace.tight),
        Text(
          'Ẩn',
          style: theme.textTheme.labelLarge?.copyWith(
            color: scheme.onErrorContainer,
          ),
        ),
      ],
    ),
  );

  /// Một câu đọc liền cho trình đọc màn hình — mặc định nó sẽ đọc rời từng
  /// mẩu chữ ("Tên phim", "2023", "Tập 4", "0,42") mà không nói đó là gì.
  String _semanticLabel() {
    final movie = watch.movie;
    final percent = (watch.progress * 100).round();
    final parts = <String>[
      movie.title,
      if (movie.yearLabel.isNotEmpty) movie.yearLabel,
      // Huy hiệu là thứ vô hình với trình đọc màn hình nếu không nói ra — hàng
      // này đã `excludeSemantics` nên phải gộp vào chính câu mô tả.
      if (watch.freshEpisodes > 0) '${watch.freshEpisodes} tập mới',
      watch.episodeLabel,
      if (percent > 0) 'đã xem $percent phần trăm',
      if (showSource) 'nguồn ${SourceRegistry.byId(watch.source).label}',
    ];
    return parts.join(', ');
  }

  String _subtitle(Movie m, bool narrow) {
    final parts = <String>[
      if (m.yearLabel.isNotEmpty) m.yearLabel,
      if (m.lang.isNotEmpty) m.lang,
      if (m.quality.isNotEmpty) m.quality,
      if (m.genres.isNotEmpty) m.genres.first,
      // Màn hẹp không có cột phải nên nguồn phải đi nhờ dòng này.
      if (narrow && showSource) SourceRegistry.byId(watch.source).label,
    ];
    return parts.join(' · ');
  }
}

/// Hàng meta (icon tập + số chương / phim lẻ) + thanh tiến độ bên dưới.
class _ProgressRow extends StatelessWidget {
  final Watch watch;
  const _ProgressRow({required this.watch});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.labelSmall?.copyWith(
      color: context.palette.textSecondary,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.play_circle_outlined, size: 14, color: muted?.color),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                watch.episodeLabel,
                style: muted,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(value: watch.progress, minHeight: 3),
        ),
      ],
    );
  }
}

/// Nút tròn "Xem tiếp" — mở thẳng player ở đúng tập dở.
class _ContinueButton extends StatelessWidget {
  final ColorScheme scheme;
  final VoidCallback onContinue;
  const _ContinueButton({required this.scheme, required this.onContinue});

  @override
  Widget build(BuildContext context) {
    return IconButton.filled(
      onPressed: onContinue,
      tooltip: 'Xem tiếp',
      icon: const Icon(Icons.play_arrow_rounded),
      iconSize: 18,
      padding: const EdgeInsets.all(10),
      style: IconButton.styleFrom(
        backgroundColor: scheme.primary,
        foregroundColor: Colors.white,
        minimumSize: const Size(40, 40),
        shape: const CircleBorder(),
      ),
    );
  }
}

/// Bên phải mỗi hàng: tập đang dở (màu primary) + còn bao nhiêu tập + tên nguồn.
class _Trailing extends StatelessWidget {
  final Watch watch;
  final ColorScheme scheme;
  final bool showSource;
  final VoidCallback onContinue;
  const _Trailing({
    required this.watch,
    required this.scheme,
    required this.onContinue,
    this.showSource = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final movie = watch.movie;
    // "còn X tập" = tổng trừ đi tập đang dở (tập hiện tại gần nhất watch).
    final remaining =
        movie.hasSeries && movie.episodeTotal > 0 && watch.episodeIndex > 0
        ? (movie.episodeTotal - watch.episodeIndex).clamp(0, movie.episodeTotal)
        : 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          watch.episodeLabel,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelMedium?.copyWith(
            color: scheme.primary,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (remaining > 0)
          Text(
            'còn $remaining tập',
            style: theme.textTheme.labelSmall?.copyWith(
              color: context.palette.textSecondary,
            ),
          ),
        const SizedBox(height: 10),
        _ContinueButton(scheme: scheme, onContinue: onContinue),
        if (showSource) ...[
          const SizedBox(height: 8),
          Text(
            SourceRegistry.byId(watch.source).label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: context.palette.textFaint,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ],
    );
  }
}

/// Viên "N tập mới" — thứ duy nhất trong hàng dùng màu nền đặc, vì nó là lý do
/// người dùng mở lại tab này.
class _FreshPill extends StatelessWidget {
  final int count;
  const _FreshPill({required this.count});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        '$count tập mới',
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onPrimary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
