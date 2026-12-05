#!/usr/bin/env bash
# 构建 SnapPerfect.app（arm64，release），可选安装到 /Applications。
#
# 用法：
#   scripts/build.sh            构建到 build/SnapPerfect.app 并自检
#   scripts/build.sh --install  构建、自检后安装到 /Applications/SnapPerfect.app
#   scripts/build.sh --test     只跑单元测试
#
# 自检内容：Info.plist 语法、可执行文件架构为 arm64、签名校验、Dock 解析非空。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/build/SnapPerfect.app"
DEST="/Applications/SnapPerfect.app"
BUNDLE_ID="app.snapperfect.SnapPerfect"
# 签名身份优先级：环境变量 > 本机自签名证书（scripts/create-signing-cert.sh 生成）> ad-hoc。
# 固定身份能让「屏幕录制」「辅助功能」权限在重新构建后不失效；ad-hoc 每次构建都会让权限作废。
LOCAL_ID="SnapPerfect Local Signing"
if [[ -n "${SNAPPERFECT_SIGN_ID:-}" ]]; then
    SIGN_ID="$SNAPPERFECT_SIGN_ID"
elif security find-identity -p codesigning 2>/dev/null | grep -q "$LOCAL_ID"; then
    SIGN_ID="$LOCAL_ID"
else
    SIGN_ID="-"
    echo "提示：未找到「$LOCAL_ID」，使用 ad-hoc 签名，重新构建后系统权限会失效（运行 scripts/create-signing-cert.sh 解决）"
fi

cd "$ROOT"

if [[ "${1:-}" == "--test" ]]; then
    swift test
    exit 0
fi

echo "==> swift build (release, arm64)"
swift build -c release --arch arm64
BIN="$(swift build -c release --arch arm64 --show-bin-path)/SnapPerfect"

echo "==> 组装 $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/SnapPerfect"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
[[ -f "$ROOT/Resources/AppIcon.icns" ]] && cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/"

echo "==> 签名（身份: $SIGN_ID）"
codesign --force --options runtime --sign "$SIGN_ID" "$APP"

echo "==> 自检"
plutil -lint "$APP/Contents/Info.plist"
ARCH="$(lipo -archs "$APP/Contents/MacOS/SnapPerfect")"
[[ "$ARCH" == "arm64" ]] || { echo "FAIL: 架构是 $ARCH，期望 arm64"; exit 1; }
echo "arch=$ARCH"
codesign --verify --strict "$APP" && echo "codesign=ok"
echo "requirement=$(codesign -d -r- "$APP" 2>&1 | grep designated)"
"$APP/Contents/MacOS/SnapPerfect" --dump-dock | head -1

if [[ "${1:-}" == "--install" ]]; then
    if [[ -e "$DEST" ]]; then
        EXISTING="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$DEST/Contents/Info.plist" 2>/dev/null || true)"
        if [[ "$EXISTING" != "$BUNDLE_ID" ]]; then
            echo "FAIL: $DEST 已存在但不是 SnapPerfect（$EXISTING），不覆盖"
            exit 1
        fi
        pkill -x SnapPerfect 2>/dev/null || true
        rm -rf "$DEST"
    fi
    ditto "$APP" "$DEST"
    xattr -dr com.apple.quarantine "$DEST" 2>/dev/null || true
    echo "==> 已安装到 $DEST"
fi
