import 'package:flutter_test/flutter_test.dart';
import 'package:me_phim/services/sources/youtube/youtube_title.dart';

/// Tên video thật (đã bỏ đuôi tên kênh) của các kênh trong danh sách, 11/2026.
void main() {
  void expectTitle(
    String title, {
    required String series,
    String? label,
    String channel = '',
  }) {
    final t = YouTubeTitle.parse(title, channel: channel);
    expect(t.series, series, reason: title);
    expect(t.label, label, reason: title);
  }

  group('dấu hiệu ở đầu tên', () {
    test('Mùa / Phần / giờ', () {
      expectTitle(
        'MÙA 1| TÀ MÔN ĐỆ TỬ - TA DẠY SƯ MUỘI TU LUYỆN.',
        series: 'TÀ MÔN ĐỆ TỬ - TA DẠY SƯ MUỘI TU LUYỆN.',
        label: 'Mùa 1',
      );
      expectTitle(
        'MÙA 9 + 10 | TU SỸ VẠN NĂM QUAY VỀ HIỆN ĐẠI LÀM SHIPPER.',
        series: 'TU SỸ VẠN NĂM QUAY VỀ HIỆN ĐẠI LÀM SHIPPER.',
        label: 'Mùa 9+10',
      );
      expectTitle(
        '7H| XUYÊN KHÔNG TU TIÊN - TA CƯỚP ĐOẠT KHÍ VẬN',
        series: 'XUYÊN KHÔNG TU TIÊN - TA CƯỚP ĐOẠT KHÍ VẬN',
      );
      expectTitle(
        'Phần 1- 2 | HỆ THỐNG NHÀN NHÃ, CÀNG LƯỜI BIẾN GIA TỘC CÀNG BÁ ĐẠO',
        series: 'HỆ THỐNG NHÀN NHÃ, CÀNG LƯỜI BIẾN GIA TỘC CÀNG BÁ ĐẠO',
        label: 'Phần 1–2',
      );
      expectTitle(
        'PHẦN 2 | Full | TRỌNG SINH VỀ THẬP NIÊN 70',
        series: 'TRỌNG SINH VỀ THẬP NIÊN 70',
        label: 'Phần 2',
      );
      expectTitle(
        'Full Mùa 2+3  | Toàn Dân Sinh Tồn Ta Lái Xe Ba Bánh',
        series: 'Toàn Dân Sinh Tồn Ta Lái Xe Ba Bánh',
        label: 'Mùa 2+3',
      );
      expectTitle(
        '10 GIỜ THỎA MÃN | Quỷ Dị Sinh Tồn:Ta Thức Tỉnh Đạo Cụ Sư',
        series: 'Quỷ Dị Sinh Tồn:Ta Thức Tỉnh Đạo Cụ Sư',
      );
    });

    test('Full Version / P / Bộ / Số / [Full-S]', () {
      expectTitle(
        'Full Version 1 l Xuyên Thành Phản Diện Trẻ Trâu',
        series: 'Xuyên Thành Phản Diện Trẻ Trâu',
        label: 'Phần 1',
      );
      expectTitle(
        'Full Version 3-End | Bảo Bối Tình Cũ À',
        series: 'Bảo Bối Tình Cũ À',
        label: 'Phần 3 · Hết',
      );
      expectTitle(
        'Full Version l 8 Năm Thầm Yêu, Cuối Cùng Tổng Tài Cũng Thuộc Về Tôi',
        series: '8 Năm Thầm Yêu, Cuối Cùng Tổng Tài Cũng Thuộc Về Tôi',
      );
      expectTitle(
        'Full P2 01~247 | Xuyên Không Đến Thế Giới Cửu Nhật',
        series: 'Xuyên Không Đến Thế Giới Cửu Nhật',
        label: 'Phần 2',
      );
      expectTitle(
        'Full Bộ 01~80 | Thức Tỉnh sách cấm Trấn Hồn Thư',
        series: 'Thức Tỉnh sách cấm Trấn Hồn Thư',
        label: 'Tập 1–80',
      );
      expectTitle(
        'Full 1-20 | Sở Hữu Cửu Môn , Tôi Trở Thành Thiên Tài Móc Túi',
        series: 'Sở Hữu Cửu Môn , Tôi Trở Thành Thiên Tài Móc Túi',
        label: 'Tập 1–20',
      );
      expectTitle(
        'FULL | Số 2 | Trở Về Sau 3 Năm , Tổng Tài Bắt Tôi Đòi Con Trai | • Ái Ái Vietsub',
        series: 'Trở Về Sau 3 Năm , Tổng Tài Bắt Tôi Đòi Con Trai',
        label: 'Phần 2',
        channel: 'Ái Ái Vietsub',
      );
      expectTitle(
        '[Full-S2] Nữ Y Xuyên Không Thành Tiểu Hồ Ly',
        series: 'Nữ Y Xuyên Không Thành Tiểu Hồ Ly',
        label: 'Mùa 2',
      );
      expectTitle(
        '[Full] Chuyện Tình 3000 Năm: Cô Gái Hiện Đại Chinh Phục Pharaoh',
        series: 'Chuyện Tình 3000 Năm: Cô Gái Hiện Đại Chinh Phục Pharaoh',
      );
      expectTitle(
        '(FULL) Hệ Thống Xuyên Sách |•Ái Ái Vietsub',
        series: 'Hệ Thống Xuyên Sách',
        channel: 'Ái Ái Vietsub',
      );
      expectTitle(
        'Phần 2 ( End) Bị Ông Nội Ép Ở Rể , Thiếu Gia Kiêu Ngạo',
        series: 'Bị Ông Nội Ép Ở Rể , Thiếu Gia Kiêu Ngạo',
        label: 'Phần 2 · Hết',
      );
    });
  });

  group('dấu hiệu ở đuôi tên', () {
    test('Tập a-b, phụ đề đổi theo phần thì bỏ', () {
      expectTitle(
        'Trùng Sinh Theo Đuổi Sư Tôn - Tập 13-20 | Đồ Đệ Cưa Đổ Nữ Đế | Phim Hoạt Hình 3D',
        series: 'Trùng Sinh Theo Đuổi Sư Tôn',
        label: 'Tập 13–20',
      );
      expectTitle(
        'Mạn Tự Phản Phái - Tập 20 | Nghịch Mệnh Tu Tiên Cùng Sư Tỷ',
        series: 'Mạn Tự Phản Phái',
        label: 'Tập 20',
      );
      expectTitle(
        'Ta Là Tà Đế | Tập 13 - 14',
        series: 'Ta Là Tà Đế',
        label: 'Tập 13–14',
      );
    });

    test('P1 / PHẦN 1 / Phần 1 không có vạch', () {
      expectTitle(
        'Game Kinh Dị Vô Hạn: Ta Thức Tỉnh Nhân Cách Thứ Hai! | P1 | 3H',
        series: 'Game Kinh Dị Vô Hạn: Ta Thức Tỉnh Nhân Cách Thứ Hai!',
        label: 'Phần 1',
      );
      expectTitle(
        'Sinh Tồn Toàn Dân: Ta Thức Tỉnh Pháp Sư Minecraft! | P1+2+3',
        series: 'Sinh Tồn Toàn Dân: Ta Thức Tỉnh Pháp Sư Minecraft!',
        label: 'Phần 1+2+3',
      );
      expectTitle(
        'Sinh Tồn Tầng Lầu Vô Hạn: Càn Quét Cả Zombie! Phần 1',
        series: 'Sinh Tồn Tầng Lầu Vô Hạn: Càn Quét Cả Zombie!',
        label: 'Phần 1',
      );
    });
  });

  group('tên bộ trong ngoặc vuông', () {
    test('số tập trước dấu hai chấm, phụ đề sau thì bỏ', () {
      expectTitle(
        '[Sư Phụ Ta Là Chủ Hồn] Tập 126-135: Tranh Tài Trận Pháp',
        series: 'Sư Phụ Ta Là Chủ Hồn',
        label: 'Tập 126–135',
      );
      expectTitle(
        '[Phu Quân] Tập 31 (END Mùa 2): Giải Cứu Mỹ Nhân Gặp Nạn',
        series: 'Phu Quân',
        label: 'Mùa 2 · Tập 31 · Hết',
      );
      expectTitle(
        '[Bách Thế Thi Sinh] Tập 29 - END Mùa 1: Cương Thi Chuyển Thế',
        series: 'Bách Thế Thi Sinh',
        label: 'Mùa 1 · Tập 29 · Hết',
      );
      expectTitle(
        '[Nghịch Sinh Xuyên Việt: Bắt Đầu Từ Con Số 0] Mùa 1: Hệ Thống Song Tu',
        series: 'Nghịch Sinh Xuyên Việt: Bắt Đầu Từ Con Số 0',
        label: 'Mùa 1',
      );
    });
  });

  test('tên không đánh số giữ nguyên, số giữa tên không bị cắt', () {
    expectTitle(
      'Dị Thường Mang Số Hiệu 006 Hóa Thần',
      series: 'Dị Thường Mang Số Hiệu 006 Hóa Thần',
    );
    expectTitle(
      'Tôi Cùng Nữ Hoàng Zombie Sinh Tồn Thời Tận Thế',
      series: 'Tôi Cùng Nữ Hoàng Zombie Sinh Tồn Thời Tận Thế',
    );
  });

  test('kiểu đánh số của các kênh khác', () {
    expectTitle(
      'HOÀN TẤT | Cửu Hoàng Tử Bị Lưu Đày – Thức Tỉnh Hệ Thống',
      series: 'Cửu Hoàng Tử Bị Lưu Đày – Thức Tỉnh Hệ Thống',
    );
    expectTitle(
      'Trọn Bộ | 【Bị Coi Là Phàm Nhân, Một Mình Khuất Phục Trăm Vạn Tu Sĩ!】',
      series: 'Bị Coi Là Phàm Nhân, Một Mình Khuất Phục Trăm Vạn Tu Sĩ!',
    );
    expectTitle(
      '[ Tập 244 ] Quỷ Ăn Thịt Mạnh Nhất, Thần Tự Chi Vương',
      series: 'Quỷ Ăn Thịt Mạnh Nhất, Thần Tự Chi Vương',
      label: 'Tập 244',
    );
    expectTitle(
      '[ Full Dài 1 - 34 ] Ta Là Đệ Tử 5 Đại Sư Nương - Thiên Tuyết Vietsub',
      series: 'Ta Là Đệ Tử 5 Đại Sư Nương',
      label: 'Tập 1–34',
      channel: 'Thiên Tuyết Vietsub',
    );
    expectTitle(
      '[ 50 Tiếng ] Biết Trước Tương Lai, Tôi Xây Dựng Quốc Gia',
      series: 'Biết Trước Tương Lai, Tôi Xây Dựng Quốc Gia',
    );
    expectTitle(
      'P1, Ngự Thú Sư Thức Tỉnh Thiên Phú Cấm Kỵ',
      series: 'Ngự Thú Sư Thức Tỉnh Thiên Phú Cấm Kỵ',
      label: 'Phần 1',
    );
    expectTitle(
      'Phần 2(1-450): Truyền Thuyết Tà Đỉnh Vô Sỉ',
      series: 'Truyền Thuyết Tà Đỉnh Vô Sỉ',
      label: 'Phần 2',
    );
    expectTitle(
      'Phần 6-P4 (881-940): Mang Linh Căn Tầm Thường',
      series: 'Mang Linh Căn Tầm Thường',
      label: 'Phần 6 · P4',
    );
    expectTitle(
      'Phần 4-Part 3 (850): Mang Linh Căn Tầm Thường',
      series: 'Mang Linh Căn Tầm Thường',
      label: 'Phần 4 · P3',
    );
    expectTitle(
      'Phần 4- Part 5: Mang Linh Căn Tầm Thường',
      series: 'Mang Linh Căn Tầm Thường',
      label: 'Phần 4 · P5',
    );
    expectTitle(
      'Phần 5 -P2(500): Sinh Ra Mang Lời Nguyền Chết Yểu',
      series: 'Sinh Ra Mang Lời Nguyền Chết Yểu',
      label: 'Phần 5 · P2',
    );
  });

  test('khoá so khớp bỏ dấu và hoa thường', () {
    expect(
      YouTubeTitle.parse('[Full-S1] Nữ Y Xuyên Không, Tiểu Hồ Ly').key,
      YouTubeTitle.parse('[Full-S2] NỮ Y XUYÊN KHÔNG - TIỂU HỒ LY').key,
    );
  });
}
