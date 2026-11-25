import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:me_phim/services/api_types.dart';
import 'package:me_phim/services/sources/maccms/maccms_backend.dart';
import 'package:me_phim/services/sources/maccms/maccms_site.dart';

/// Fixture cắt từ response thật 2026-11-25 (mỗi nhóm server giữ 3 tập đầu).
/// `bfzy_search.json` có thêm một mục `type_id: 6` tự chèn — tìm kiếm MacCMS
/// trả lẫn phim mục khác, backend phải lọc.
String _fixture(String name) =>
    File('test/fixtures/maccms/$name.json').readAsStringSync();

MacCmsBackend _backend(MacCmsSite site, String body, List<Uri> calls) =>
    MacCmsBackend(
      site: site,
      client: MockClient((req) async {
        calls.add(req.url);
        return http.Response.bytes(
          utf8.encode(body),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );

void main() {
  final calls = <Uri>[];
  setUp(calls.clear);

  group('Lượng Tử (lzi)', () {
    late MacCmsBackend backend;
    setUp(() => backend = _backend(kLziAiSite, _fixture('lzi_list'), calls));
    tearDown(() => backend.dispose());

    test('danh sách: gọi ac=detail đúng mục AI漫剧 + trang', () async {
      final movies = await backend.fetchMovies(
        filter: const MovieFilter(),
        page: 3,
      );

      expect(calls.single.path, '/api.php/provide/vod/');
      expect(calls.single.queryParameters, {
        'ac': 'detail',
        't': '52',
        'pg': '3',
      });
      expect(movies.map((m) => m.title), ['百草追凶', '永夜之王', '天幕直播：古人每周来我家第四季']);
    });

    test('phim: số tập đếm từ nhóm m3u8, trạng thái/thể loại/ngày', () async {
      final [done, ongoing, single] = await backend.fetchMovies(
        filter: const MovieFilter(),
      );

      expect(done.id, '167663');
      expect(done.type, 2);
      expect(done.episodeCurrent, 3); // fixture giữ 3 tập m3u8
      expect(done.episodeTotal, 20); // vod_total
      expect(done.status, 'Hoàn thành');
      expect(done.genres, ['悬疑', '传记']);
      expect(done.countries, ['Trung Quốc']);
      expect(done.lang, 'Tiếng Trung');
      expect(done.updatedAt, DateTime(2026, 11, 25, 12, 32, 56));
      expect(done.poster, startsWith('https://p.lzp261118.com/'));

      expect(ongoing.status, 'Đang ra');
      // "更新至第31集": số tập lấy từ link m3u8, tổng theo vod_total.
      expect(ongoing.episodeCurrent, 3);
      expect(ongoing.episodeTotal, 40);

      // Một tập -> phim lẻ, màn chi tiết hiện "Xem ngay".
      expect(single.type, 1);
    });

    test('tập: bỏ nhóm trang chia sẻ (liangzi), lấy nhóm m3u8', () async {
      final eps = await backend.fetchEpisodes('167663');

      expect(calls.single.queryParameters, {'ac': 'detail', 'ids': '167663'});
      expect(eps.map((e) => e.index), [1, 2, 3]);
      expect(eps.first.name, '第01集');
      expect(eps.first.movieId, '167663');
      expect(
        eps.first.streamUrl,
        'https://v.lzcdn27.com/20261123/22493_9211bea0/index.m3u8',
      );
      expect(eps.every((e) => e.streamUrl!.endsWith('.m3u8')), isTrue);
    });
  });

  group('Bạo Phong (bfzy)', () {
    late MacCmsBackend backend;
    setUp(
      () => backend = _backend(kBfzyAiSite, _fixture('bfzy_search'), calls),
    );
    tearDown(() => backend.dispose());

    test('tìm: gửi wd + t, lọc bỏ phim của mục khác', () async {
      final movies = await backend.searchMovies(' 玫瑰 ');

      expect(calls.single.queryParameters['wd'], '玫瑰');
      expect(calls.single.queryParameters['t'], '68');
      expect(movies.map((m) => m.title), ['玫瑰引忠犬']);
    });

    test(
      'cả bộ gộp một file "全集" -> một tập, phim lẻ, mô tả giữ chỗ bị bỏ',
      () async {
        final movie = await backend.fetchMovieDetail('174393');
        final eps = await backend.fetchEpisodes('174393');

        expect(movie.type, 1);
        expect(movie.episodeTotal, 1);
        expect(movie.description, ''); // "暂无简介，敬请期待"
        expect(eps.single.name, '全集');
        expect(eps.single.index, 1);
      },
    );

    test('từ khoá rỗng không gọi mạng', () async {
      expect(await backend.searchMovies('  '), isEmpty);
      expect(calls, isEmpty);
    });
  });
}
