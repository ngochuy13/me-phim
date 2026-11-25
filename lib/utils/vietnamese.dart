/// Chuẩn hoá chữ tiếng Việt để **so khớp**, không phải để hiển thị.
library;

/// Chữ không dấu -> mọi biến thể có dấu của nó.
///
/// Khai theo nhóm (không phải hai chuỗi song song) để không bao giờ lệch được:
/// hai chuỗi cùng độ dài là thứ đọc bằng mắt không kiểm được, thêm một ký tự
/// vào giữa là cả bảng dịch sai mà không ai thấy.
const Map<String, String> _kMarks = {
  'a': 'àáạảãâầấậẩẫăằắặẳẵ',
  'e': 'èéẹẻẽêềếệểễ',
  'i': 'ìíịỉĩ',
  'o': 'òóọỏõôồốộổỗơờớợởỡ',
  'u': 'ùúụủũưừứựửữ',
  'y': 'ỳýỵỷỹ',
  'd': 'đ',
};

/// Bản đồ tra cứu dựng một lần — [stripDiacritics] chạy trên hàng trăm tên
/// truyện mỗi lượt gom nguồn, không dựng lại bảng mỗi lời gọi. Gồm cả chữ hoa
/// (sinh tự động từ [_kMarks]) để không phải khai bảng thứ hai.
final Map<int, String> _kPlainOf = {
  for (final entry in _kMarks.entries)
    for (final marked in entry.value.split('')) ...{
      marked.codeUnitAt(0): entry.key,
      marked.toUpperCase().codeUnitAt(0): entry.key.toUpperCase(),
    },
};

/// Bỏ dấu tiếng Việt: `"Đấu Phá Thương Khung"` -> `"Dau Pha Thuong Khung"`.
String stripDiacritics(String input) {
  final out = StringBuffer();
  for (final unit in input.codeUnits) {
    out.write(_kPlainOf[unit] ?? String.fromCharCode(unit));
  }
  return out.toString();
}

/// Dạng chuẩn hoá dùng làm **khoá so khớp**: bỏ dấu, thường hoá, mọi thứ không
/// phải chữ-số quy về một khoảng trắng.
///
/// Nhờ vậy `"Đấu La Đại Lục (Bản Dịch)"` và `"dau-la-dai-luc"` cùng quy về
/// dạng so được với nhau — khớp không còn phụ thuộc cách mỗi site gõ dấu câu.
///
/// Giữ chữ của **mọi hệ chữ** (`\p{L}`), không chỉ a–z: tên Hán/Nhật như
/// `"百草追凶"` mà lọc theo a–z là ra chuỗi rỗng, và bộ gộp coi thẻ tên rỗng là
/// thẻ hỏng rồi bỏ — cả tab Hoạt hình AI từng chỉ hiện đúng một phim (phim có
/// chữ số "2" trong tên).
String foldForMatch(String input) => stripDiacritics(input)
    .toLowerCase()
    .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
    .trim();
