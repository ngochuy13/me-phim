/// Kênh YouTube đăng hoạt hình AI (AI漫剧) **thuyết minh / Vietsub**.
///
/// Đọc qua RSS công khai của kênh (`/feeds/videos.xml?channel_id=`), không
/// cần API key; mỗi kênh trả 15 video mới nhất. Video thường là bản gộp cả bộ
/// dài 1–14 giờ, nên mỗi video là một "phim lẻ".
///
/// Kênh AI hay bị YouTube xoá: kênh chết thì RSS trả 404, backend bỏ qua kênh
/// đó chứ không làm hỏng cả nguồn — nhưng nhớ dọn danh sách định kỳ.
class YouTubeChannel {
  const YouTubeChannel(this.id, this.name);

  /// Id kênh dạng `UC…` (không phải @handle — RSS chỉ nhận id).
  final String id;
  final String name;
}

/// Kiểm tra sống 2026-11-26 (RSS 200, có video trong tháng).
const List<YouTubeChannel> kYouTubeAiChannels = [
  YouTubeChannel('UCuJieQ2VOPxm1GVKvepWioA', 'Đậu Đậu Vietsub'),
  YouTubeChannel('UCWw04AdPsuaf59SSjQHTTnw', 'Sora Dub'),
  YouTubeChannel('UCoDbjVH_qTL7EvtEkTNpEzw', 'CibiiSub'),
  YouTubeChannel('UCN_B07LfBOUEnkONDeftqvA', 'Gà Vàng'),
  YouTubeChannel('UCwNB5MkpvMekejLSkgv8yBQ', 'PHIM HAY 3D'),
  YouTubeChannel('UCitGIROZ_grgO-ki_GZHs2A', 'Huyền Sư Tiểu Muội'),
  YouTubeChannel('UCN8LHEK4s40MgC1EWpRY23Q', 'Ngấm Vietsub'),
  YouTubeChannel('UC6iDNWwQ1Vjmkorz-reTa6g', 'Mộng Cảnh TV'),
];
