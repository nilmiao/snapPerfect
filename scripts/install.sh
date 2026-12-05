#!/usr/bin/env bash
# 一行安装：克隆源码、构建、安装到 /Applications/SnapPerfect.app 并启动。
#   curl -fsSL https://raw.githubusercontent.com/nilmiao/snapPerfect/main/scripts/install.sh | bash
# 前置：Apple 芯片 Mac、macOS 14+、已安装 Xcode 或命令行工具（xcode-select --install）。
# 重复运行即升级。
set -euo pipefail

[[ "$(uname -m)" == "arm64" ]] || { echo "需要 Apple 芯片（arm64）的 Mac"; exit 1; }
command -v swift >/dev/null || { echo "缺少 Swift：先运行 xcode-select --install，装完再跑本脚本"; exit 1; }

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
git clone --depth 1 https://github.com/nilmiao/snapPerfect.git "$WORK/snapPerfect"
"$WORK/snapPerfect/scripts/build.sh" --install
open /Applications/SnapPerfect.app
echo "已安装并启动。菜单栏右上角出现图标即成功；首次截图会请求「屏幕录制」权限。"
