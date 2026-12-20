#!/usr/bin/env bash
# Собирает мобильное приложение (Flutter) в Docker и кладёт файлы для скачивания на сайт:
#   frontend/web/public/downloads/hotel-booking.apk  (+ .aab с флагом --aab) и manifest.json.
# Flutter и Android SDK ставить не нужно — нужен только Docker.
#
#   ./scripts/build_mobile.sh                    # APK с адресом этого компьютера в локальной сети
#   ./scripts/build_mobile.sh --aab              # ещё и Android App Bundle для Google Play
#   SERVER_URL=http://192.168.1.5:3000 ./scripts/build_mobile.sh
#
# После сборки пересоберите сайт: docker compose up --build -d web
# iOS (.ipa) так собрать нельзя: нужен Mac с Xcode (flutter build ipa).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IMAGE="${FLUTTER_IMAGE:-ghcr.io/cirruslabs/flutter:stable}"
OUT="$ROOT/frontend/web/public/downloads"
AAB=false
for arg in "$@"; do
  case "$arg" in
    --aab) AAB=true ;;
    *) echo "Неизвестный параметр: $arg" >&2; exit 2 ;;
  esac
done

# Адрес сайта (прокси /api) для приложения: телефон должен быть в той же Wi-Fi сети.
if [ -z "${SERVER_URL:-}" ]; then
  IP="$(ip route get 1.1.1.1 2>/dev/null | awk '{for (i = 1; i <= NF; i++) if ($i == "src") print $(i + 1)}' | head -n1 || true)"
  [ -z "$IP" ] && IP="$(ipconfig getifaddr en0 2>/dev/null || true)"   # macOS
  SERVER_URL="http://${IP:-10.0.2.2}:3000"
fi
API_BASE="${SERVER_URL%/}/api"
echo "Адрес сервера в приложении: $API_BASE (поменять можно в приложении: Профиль → Сервер)"

# Flutter в образе может быть старее, чем нужно pubspec.yaml, поэтому из образа берём только Java и Android SDK,
# а актуальный stable Flutter один раз скачиваем в Docker-том hbs-flutter-sdk.
RELEASES=https://storage.googleapis.com/flutter_infra_release/releases
FLUTTER_URL="${FLUTTER_URL:-$RELEASES/$(curl -fsSL "$RELEASES/releases_linux.json" | python3 -c '
import json, sys
d = json.load(sys.stdin)
h = d["current_release"]["stable"]
print(next(r["archive"] for r in d["releases"] if r["hash"] == h))')}"

docker run --rm \
  -v "$ROOT/frontend/mobile:/app" \
  -v hbs-gradle-cache:/root/.gradle \
  -v hbs-pub-cache:/root/.pub-cache \
  -v hbs-android-keys:/root/.android \
  -v hbs-flutter-sdk:/opt/hbs-flutter \
  -v hbs-android-sdk:/opt/android-sdk-linux \
  -e API_BASE="$API_BASE" -e AAB="$AAB" -e FLUTTER_URL="$FLUTTER_URL" \
  -e HOST_UID="$(id -u)" -e HOST_GID="$(id -g)" \
  -w /app "$IMAGE" bash -euc '
    trap "chown -R \"$HOST_UID:$HOST_GID\" /app" EXIT
    SDK=/opt/hbs-flutter/$(basename "$FLUTTER_URL" .tar.xz)
    if [ ! -x "$SDK/flutter/bin/flutter" ]; then
      echo "Скачиваю Flutter: $FLUTTER_URL"
      rm -rf "$SDK.tmp" && mkdir -p "$SDK.tmp"
      curl -fL --retry 5 "$FLUTTER_URL" | tar -xJ -C "$SDK.tmp"
      mv "$SDK.tmp" "$SDK"
    fi
    export PATH="$SDK/flutter/bin:$PATH"
    git config --global --add safe.directory "*"
    flutter config --no-analytics >/dev/null 2>&1 || true
    flutter --version | head -n1
    [ -f .env ] || cp .env.example .env
    flutter pub get
    # Только ARM (все реальные телефоны): без x86_64 файл почти вдвое меньше.
    flutter build apk --release --target-platform android-arm,android-arm64 --dart-define=API_BASE="$API_BASE"
    if [ "$AAB" = true ]; then flutter build appbundle --release --dart-define=API_BASE="$API_BASE"; fi
  '

mkdir -p "$OUT"
cp "$ROOT/frontend/mobile/build/app/outputs/flutter-apk/app-release.apk" "$OUT/hotel-booking.apk"
if [ "$AAB" = true ]; then
  cp "$ROOT/frontend/mobile/build/app/outputs/bundle/release/app-release.aab" "$OUT/hotel-booking.aab"
fi

python3 - "$OUT" "$API_BASE" "$ROOT/frontend/mobile/pubspec.yaml" <<'PY'
import datetime, json, os, re, sys
out, api_base, pubspec = sys.argv[1:]
version = re.search(r"^version:\s*([\w.+-]+)", open(pubspec, encoding="utf-8").read(), re.M).group(1)
files = {}
for kind in ("apk", "aab", "ipa"):
    name = f"hotel-booking.{kind}"
    if os.path.exists(os.path.join(out, name)):
        files[kind] = {"file": name, "size": os.path.getsize(os.path.join(out, name))}
manifest = {
    "version": version.split("+")[0],
    "built_at": datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds"),
    "api_base": api_base,
    "files": files,
}
with open(os.path.join(out, "manifest.json"), "w", encoding="utf-8") as f:
    json.dump(manifest, f, ensure_ascii=False, indent=2)
print("Готово:", ", ".join(f"{k} {v['size'] / 1048576:.1f} МБ" for k, v in files.items()))
PY
echo "Файлы в $OUT. Пересоберите сайт: docker compose up --build -d web"
