/// Cấu hình đường đi + query của AniList API — gom mọi magic string, không rải
/// trong backend/mapper.
///
/// AniList là **GraphQL POST-only** (khác Kitsu/omdb GET truyền thống): mọi truy
/// vấn là một POST JSON `{query, variables}` tới một endpoint duy nhất, không cần
/// key. Data nằm trong `data.Page.media[]` (danh sách/tìm) hay `data.Media`
/// (object đơn cho chi tiết theo id). Lỗi — dù query sai hay rate-limit — về trong
/// body `errors[]` chứ **không** phải HTTP status (luôn 200).
library;

/// Endpoint AniList — POST GraphQL. `_search/_uri` của SourceHttp ghép base + path
/// thành `.../anilist.co/` nên dùng base không có hậu `/` để URL về đúng host gốc.
const String kAnilistBaseUrl = 'https://graphql.anilist.co';

/// Chọn field `type:ANIME` ngoài mọi query — tự tránh nhầm ANNIME truyện/MANGA
/// khi cùng title, giữ nguồn này thuần anime metadata.
const String kAnilistType = 'ANIME';

/// Số phim mỗi trang. AniList trả ổn định; 20 vừa đủ feed/tìm mà không tốn nhiều
/// request (rate-limit ~90/phút, cờ `healthy` tự lo khi nghẽn).
const int kAnilistPerPage = 20;

// ----------------------------------------------------- Truy vấn GraphQL
// AniList là POST-only, mọi request gửi `{query, variables}`; gom câu GraphQL về
// đây để backend chỉ lấp `variables`, không dựng chuỗi query rải rác.

/// Field chung mọi query — chọn theo nhu cầu: `description(asHtml:false)` để mô
/// tả sạch thẻ, `format` để quy type lẻ/bộ, `episodes` để dán nhãn "Tập x/x",
/// `startDate.year` cho lọc năm & thẻ.
const String kAnilistMediaFields = '''
id
title{romaji english}
coverImage{large extraLarge color}
bannerImage
description(asHtml:false)
averageScore
format
episodes
startDate{year}
''';

const String kAnilistSearchQuery =
    '''
query(\$s: String, \$page: Int, \$year: Int, \$formats: [MediaFormat]) {
  Page(perPage: $kAnilistPerPage, page: \$page) {
    media(search: \$s, type: ANIME, sort: POPULARITY_DESC,
          seasonYear: \$year, format_in: \$formats) {
      $kAnilistMediaFields
    }
  }
}
''';

/// Sort `POPULARITY`/`START_DATE`/`TRENDING` — map sort cố định sẽ bỏ qua field
/// `search` cho discovery, không cần biến query riêng.
const String kAnilistDiscoverQuery =
    '''
query(\$s: String, \$sort: [MediaSort], \$page: Int, \$year: Int, \$formats: [MediaFormat]) {
  Page(perPage: $kAnilistPerPage, page: \$page) {
    media(search: \$s, type: ANIME, sort: \$sort,
          seasonYear: \$year, format_in: \$formats) {
      $kAnilistMediaFields
    }
  }
}
''';

/// Chi tiết theo id số — một query `Media` object đơn (khác danh sách bọc `Page`).
const String kAnilistDetailQuery =
    '''
query(\$id: Int) {
  Media(id: \$id, type: ANIME) {
    $kAnilistMediaFields
  }
}
''';
