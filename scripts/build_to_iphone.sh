#!/usr/bin/env bash
#
# Build bản Release rồi cài THẲNG lên iPhone — một phát.
#
#   scripts/build_to_iphone.sh [device] [cờ...]
#     device : tên/UDID iPhone (mặc định: tự dò máy đang cắm)
#
#   Cờ:
#     --no-launch  Không tự mở app sau khi cài
#     --clean      `flutter clean` trước khi build (chậm hơn; dùng khi build lỗi lạ)
#     -h|--help    In hướng dẫn
#
#   Ghi đè bằng biến môi trường: DEVICE, BUNDLE_ID
#
# LƯU Ý: đây là bản ký DEVELOPMENT (tài khoản dev free) -> app sống ~7 ngày,
# hết hạn thì chỉ cần chạy lại script này. Muốn bản KHÔNG hết hạn (~1 năm) cần
# Apple Distribution cert + Ad Hoc profile, ký bằng team 2WTM2C3J46 trong Xcode.
#
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="$(dirname "$SCRIPT_DIR")"
APP_PATH="$APP_DIR/build/ios/iphoneos/Runner.app"

# Phải khớp PRODUCT_BUNDLE_IDENTIFIER trong ios/Runner.xcodeproj/project.pbxproj
BUNDLE_ID="${BUNDLE_ID:-ai.autonomous.mephim}"

# shellcheck source=lib/detect_iphone.sh
source "$SCRIPT_DIR/lib/detect_iphone.sh"

usage() { sed -n '3,17p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; }

# --- Đọc tham số ---
DEVICE_ARG=""
DO_LAUNCH=1
DO_CLEAN=0
for arg in "$@"; do
  case "$arg" in
    --no-launch) DO_LAUNCH=0 ;;
    --clean)     DO_CLEAN=1 ;;
    -h|--help)   usage; exit 0 ;;
    -*)          echo "❌ Cờ không hiểu: $arg" >&2; usage >&2; exit 1 ;;
    *)           DEVICE_ARG="$arg" ;;
  esac
done

# --- Điều kiện cần ---
command -v flutter >/dev/null 2>&1 || { echo "❌ Không thấy 'flutter' trong PATH." >&2; exit 1; }
command -v xcrun   >/dev/null 2>&1 || { echo "❌ Không thấy 'xcrun' (cần Xcode)." >&2; exit 1; }
[[ -d "$APP_DIR/ios" ]] || { echo "❌ Không thấy thư mục ios/: $APP_DIR/ios" >&2; exit 1; }

# --- Dò máy ---
DEVICE="${DEVICE_ARG:-${DEVICE:-$(detect_iphone || true)}}"
if [[ -z "$DEVICE" ]]; then
  echo "❌ Không tìm thấy iPhone. Cắm máy (đã mở khoá + tin tưởng) rồi thử lại," >&2
  echo "   hoặc truyền UDID: $0 <udid>" >&2
  exit 1
fi
echo "📱 iPhone: $DEVICE"

# --- Build ---
cd "$APP_DIR"
if (( DO_CLEAN )); then
  echo "🧹 flutter clean…"
  flutter clean >/dev/null
fi
echo "🔨 flutter build ios --release … (mất ~1–2 phút)"
if ! flutter build ios --release; then
  echo "❌ Build thất bại. Thử lại với: $0 --clean" >&2
  exit 1
fi
[[ -d "$APP_PATH" ]] || { echo "❌ Build xong nhưng không thấy: $APP_PATH" >&2; exit 1; }

# --- Hạn chữ ký (cảnh báo khi app sắp/đã hết hạn) ---
print_expiry() {
  local profile="$APP_PATH/embedded.mobileprovision" exp_raw exp_epoch now_epoch days
  [[ -f "$profile" ]] || return 0
  exp_raw="$(security cms -D -i "$profile" 2>/dev/null \
    | plutil -extract ExpirationDate raw - 2>/dev/null || true)"
  [[ -n "$exp_raw" ]] || return 0
  exp_epoch="$(date -j -f "%Y-%m-%dT%H:%M:%SZ" "$exp_raw" +%s 2>/dev/null || true)"
  [[ -n "$exp_epoch" ]] || { echo "🔑 Hết hạn chữ ký: $exp_raw"; return 0; }
  now_epoch="$(date +%s)"
  days=$(( (exp_epoch - now_epoch) / 86400 ))
  echo "🔑 Chữ ký hết hạn: $exp_raw  (còn ~${days} ngày)"
  (( days <= 2 )) && echo "   ⚠️  Sắp hết hạn — cứ chạy lại script này để gia hạn."
  return 0
}

# --- Cài lên máy ---
echo "📦 Cài lên iPhone…"
INSTALL_LOG="$(mktemp)"
if ! xcrun devicectl device install app --device "$DEVICE" "$APP_PATH" >"$INSTALL_LOG" 2>&1; then
  # In LÝ DO THẬT máy báo về. Trước đây chỗ này nuốt stderr rồi đoán bừa
  # "chưa mở khoá / chưa tin tưởng" — sai bệnh, tốn hàng giờ đi mò cáp.
  echo "❌ Cài thất bại. Máy báo về:" >&2
  grep -iE 'RecoverySuggestion|FailureReason|maximum number|cannot be installed' "$INSTALL_LOG" \
    | sed 's/^ *//; s/^/   /' | head -3 >&2
  case "$(cat "$INSTALL_LOG")" in
    *"maximum number of installed apps"*)
      echo "   → Tài khoản dev MIỄN PHÍ chỉ cho 3 app trên một máy." >&2
      echo "     Xoá bớt một app dev trên iPhone rồi chạy lại." >&2 ;;
    *"provisioning profile cannot be installed"*)
      echo "   → iPhone chưa nằm trong provisioning profile. Đăng ký nó bằng:" >&2
      echo "     cd ios && xcodebuild -workspace Runner.xcworkspace -scheme Runner \\" >&2
      echo "       -destination 'id=<udid>' -allowProvisioningDeviceRegistration build" >&2 ;;
    *"not paired"*|*"locked"*)
      echo "   → Mở khoá màn hình rồi bấm Tin cậy máy tính này." >&2 ;;
  esac
  echo "   (log đầy đủ: $INSTALL_LOG)" >&2
  exit 1
fi
rm -f "$INSTALL_LOG"
print_expiry

# --- Mở app ---
if (( DO_LAUNCH )); then
  echo "🚀 Mở app…"
  if ! xcrun devicectl device process launch --device "$DEVICE" "$BUNDLE_ID" >/dev/null 2>&1; then
    echo "   (không tự mở được — máy đang khoá, hoặc profile dev chưa được tin tưởng:"
    echo "    Cài đặt → Cài đặt chung → VPN & Quản lý thiết bị → Tin cậy, rồi bấm icon app)"
  fi
fi

echo
echo "✅ Xong: đã build + cài lên iPhone."
