/// Kênh YouTube đăng hoạt hình AI (AI漫剧) **thuyết minh / Vietsub**.
///
/// Đọc qua RSS công khai của kênh (`/feeds/videos.xml?channel_id=`), không
/// cần API key; mỗi kênh trả 15 video mới nhất. Video thường là bản gộp một
/// phần của bộ dài 1–14 giờ; các phần cùng bộ được gom lại ([YouTubeSeries]).
///
/// Kênh AI hay bị YouTube xoá: kênh chết thì RSS trả 404, backend bỏ qua kênh
/// đó chứ không làm hỏng cả nguồn — nhưng nhớ dọn danh sách định kỳ.
class YouTubeChannel {
  const YouTubeChannel(this.id, this.name);

  /// Id kênh dạng `UC…` (không phải @handle — RSS chỉ nhận id).
  final String id;
  final String name;
}

/// Kiểm tra sống 2026-11-26 (RSS 200, có video trong tháng). Tên là tên hiển
/// thị trên thẻ phim — rút gọn khi tên kênh dài.
///
/// Mỗi lượt tải trang chủ/tab AI gọi RSS của **mọi** kênh song song; kênh nhiều
/// lên thì cân nhắc giới hạn số request đồng thời.
const List<YouTubeChannel> kYouTubeAiChannels = [
  YouTubeChannel('UCuJieQ2VOPxm1GVKvepWioA', 'Đậu Đậu Vietsub'),
  YouTubeChannel('UCWw04AdPsuaf59SSjQHTTnw', 'Sora Dub'),
  YouTubeChannel('UCoDbjVH_qTL7EvtEkTNpEzw', 'CibiiSub'),
  YouTubeChannel('UCN_B07LfBOUEnkONDeftqvA', 'Gà Vàng'),
  YouTubeChannel('UCwNB5MkpvMekejLSkgv8yBQ', 'PHIM HAY 3D'),
  YouTubeChannel('UCitGIROZ_grgO-ki_GZHs2A', 'Huyền Sư Tiểu Muội'),
  YouTubeChannel('UCN8LHEK4s40MgC1EWpRY23Q', 'Ngấm Vietsub'),
  YouTubeChannel('UC6iDNWwQ1Vjmkorz-reTa6g', 'Mộng Cảnh TV'),
  // Thêm 2026-11-26 — đã soi khung hình video: hoạt hình AI 3D kiểu Trung.
  YouTubeChannel('UCAwBulRL8xmo5atbyWKvCmg', 'BeenD Review'),
  YouTubeChannel('UCWHGD1C9gqS-TEZ1s1bwvzg', 'Phan Vietsub'),
  YouTubeChannel('UCZFxno6YgiW4rIJb534B6TQ', 'Não Phẳng Tu Tiên'),
  YouTubeChannel('UCX6GJ_ErLHnogg5Xhrvh8_Q', 'Anime 3D Trung Quốc'),
  YouTubeChannel('UCUuv0v8hJ1VC5G2SlepDspg', 'Mê Truyện AI'),
  YouTubeChannel('UC4O_QSlWy2sgvAW_XV9WREg', 'Thỏ Sub'),
  YouTubeChannel('UC5ZiCr8-lX5S_QlyXX-q6XA', 'Thỏ Sub 2'),
  YouTubeChannel('UCHUdzeYtm8tttRXw_q6KZtg', 'Tiểu Sói Hajiyue'),
  YouTubeChannel('UCqc7IhmC5wgimcX7NqSs9bg', 'Huyền Ảnh 3D'),
  YouTubeChannel('UC3zy0lJDugD9CFEaDNBAySw', 'Hải Anh Vietsub'),
  YouTubeChannel('UCmcl4kIua9nn2qrG5_sUdqA', 'Thuyết Minh Studio'),
  YouTubeChannel('UCOOTzcgULTFlNG2ZCp6OYOw', 'Lão Nhị Anime-AI'),
  YouTubeChannel('UCZEwVlZsAYVCcCpE_cWuBpA', 'Nâu Review Phim'),
  YouTubeChannel('UCXPDvQOb27pamZfQgjyE-zQ', 'Lâm Thuyết Minh'),
  // Hoạt hình 2D / chibi (沙雕动态漫).
  YouTubeChannel('UCoPNjcY27WOEec53VTr3hwg', 'Thiên Tuyết Vietsub'),
  YouTubeChannel('UCRk8Lwo2HmB1c2PfjvYny8Q', 'Hoạt Hình Minh Quân'),
  YouTubeChannel('UCGb92d__VZAy-WJfywGD5mQ', 'HH VietSub'),
  YouTubeChannel('UCZ4aN7aMrZvgt8hSS6uZwEQ', 'Panda Sub'),
  YouTubeChannel('UCH-5I7ZWbfWiPO5tX_Wv1ng', 'Thiết Review'),
  YouTubeChannel('UCwtbVy8thlF-qpUxJMNq6rg', 'ChipChip Review'),
  YouTubeChannel('UCaI0GSkfLxhWdJGh4WhNGsg', 'Thỏ Thúi Vietsub'),
  YouTubeChannel('UCAyHEjmSRhnfSr5C5a9rxDw', 'Ái Ái Vietsub'),
  // AI 3D gần như người thật, bối cảnh hiện đại / ngôn tình.
  YouTubeChannel('UC2CNANWQnKc0wC87nTDzjWw', 'Tiểu Tiểu Studio'),
  YouTubeChannel('UCCaPSbV04oA1jpaxmerYpCQ', 'Su Mio'),
  YouTubeChannel('UCgwhp06VimrsCOrMJKeWFlg', 'BonBon Vietsub'),
];
