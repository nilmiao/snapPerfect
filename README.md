# SnapPerfect

macOS 菜单栏小工具，给只支持 Intel 的老牌 Snap 做的 Apple 芯片替代，并增加了截图联动。

- 修饰键 + 数字键切换 Dock 里的应用，已在前台再按一次就隐藏；修饰键 + ` 切换访达。Dock 顺序变了，快捷键自动跟随。
- 呼出面板：Dock 里第 11 个以后的应用也能两键到达，字母按应用名（中文按拼音）分配。
- 手动绑定：给不在 Dock 里的应用单独设快捷键，录制时会提示冲突。
- 截图到剪贴板：区域或全屏，完成后显示缩略图和像素尺寸，可选自动粘贴到截图前所在的应用。

默认修饰键是 Option，截图是 ⌥A（区域）和 ⌥⇧A（全屏），都可以在设置里改。

## 安装

要求：Apple 芯片 Mac，macOS 14 及以上。

方式一，一行命令（需要先装命令行工具：`xcode-select --install`）：

```bash
curl -fsSL https://raw.githubusercontent.com/nilmiao/snapPerfect/main/scripts/install.sh | bash
```

方式二，不想装开发工具：到 [Releases](https://github.com/nilmiao/snapPerfect/releases) 下载 `SnapPerfect.zip`，解压后拖进「应用程序」，然后在终端运行一次：

```bash
xattr -dr com.apple.quarantine /Applications/SnapPerfect.app
```

这一步是因为应用没有 Apple 公证，系统默认会拦。不运行的话，也可以右键应用选「打开」并确认。

升级：重新运行方式一，或下载新版覆盖。

## 权限

首次使用按提示授权，每台机器各授一次：

- 屏幕录制：截图需要。系统设置 > 隐私与安全性 > 屏幕录制。
- 辅助功能：只有打开「自动粘贴」才需要。

登录时自启动在设置的「通用」里打开。

## 从源码构建

```bash
git clone https://github.com/nilmiao/snapPerfect.git
cd snapPerfect
scripts/build.sh --install     # 构建、自检、安装到 /Applications
scripts/build.sh --test        # 单元测试
```

默认用临时签名，每次重新构建后系统会把它当成新应用，授权会失效。自己反复构建的话，先运行一次 `scripts/create-signing-cert.sh` 生成本机签名证书，之后授权可以保留。

排查：日志在 `~/Library/Logs/SnapPerfect/events.log`。授权明明开着却不生效，通常是旧签名留下的残余记录，运行 `tccutil reset ScreenCapture app.snapperfect.SnapPerfect`（辅助功能把 `ScreenCapture` 换成 `Accessibility`）后重新授权。

## 限制

- 只支持 Apple 芯片，不支持 Intel。
- 修饰键用 Command 时会和浏览器、终端的切标签页冲突，所以默认是 Option。
- Option 加数字在输入框里本来会打出特殊符号，开启后会被快捷键占用。
