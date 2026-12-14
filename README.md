# 壹印 yiyin · Linux 移植版

[壹印](https://github.com/ggchivalrous/yiyin)（yiyin）是一款为照片添加相机参数水印的工具：读取 EXIF，
生成「模糊背景 + 居中水印文字」的成片，可写作品集、打卡照配图。

本目录是上游 `master` 分支（v1.6.0）的 **Linux 适配版本**，在本机（Fedora 45 / x86_64 / Wayland + XWayland）完成
构建、安装与端到端验证。上游仅发布 Windows / macOS 安装包，因此这里补上了 Linux 依赖、字体、
打包与启动逻辑。

- 本移植仓库：https://github.com/rustardust/yiyin-linux
- 上游项目：https://github.com/ggchivalrous/yiyin （GPL-3.0），上游原始 README 见 `README.upstream.md`
- 技术栈：Electron 24 + Svelte 4 + Vite 5 + sharp + exiftool + ffmpeg

## 快速使用

已构建并安装到本机：

```bash
# 从桌面菜单启动「壹印」，或：
/usr/bin/yiyin
```

- 安装位置：`/opt/yiyin`，可执行文件 `/usr/bin/yiyin`，桌面项 `/usr/share/applications/yiyin.desktop`
- 配置：`~/.config/yiyin/config.json`；默认输出目录 `~/Pictures/watermark`；缓存 `/tmp/yiyin`
- 已安装 RPM：`dist/yiyin-1.6.0-1.fc45.x86_64.rpm`

## 环境依赖

```bash
# 运行时（RPM 已声明为 Requires）
sudo dnf install gtk3 libnotify nss nspr libX11 libXext libXcomposite libXdamage \
  libXfixes libXrandr libXcursor libXScrnSaver libXtst libxkbcommon libdrm \
  mesa-libGL mesa-libgbm alsa-lib at-spi2-core xdg-utils vips perl

# 构建时额外需要
sudo dnf install gcc-c++ make python3 rpm-build libxcrypt-compat
# Node.js 22（本机 v22.23.4）
```

### 为什么改用系统 libvips

上游使用 `sharp@0.32.6` 的预编译包。该包内的 `libvips-cpp.so` 静态嵌入了 glib 并导出
`g_object_ref`，而 Electron 自身链接系统 glib/GTK，运行时符号插入（interposition）导致 vips 对象
被破坏，首次图像操作即断言崩溃：

```
ERROR:../../vendor/8.14.5/linux-x64/include/vips/VImage8.h:136:
vips::VObject& vips::VObject::operator=(const vips::VObject&):
assertion failed: (!a.vobject || VIPS_IS_OBJECT( a.vobject ))
Bail out!
```

（同样的写法在纯 Node 下正常，只在 Electron 中崩溃；Electron 33 / `ELECTRON_RUN_AS_NODE` 亦复现。）

因此本项目改为 **用系统 libvips 从源码重建 sharp 0.33.5**，版本与纯 Node 环境一致：

```bash
sudo dnf install vips-devel gcc-c++ make python3
export SHARP_FORCE_GLOBAL_LIBVIPS=1
npm install --no-audit --no-fund
npm rebuild sharp --build-from-source --foreground-scripts
```

重建后 `sharp.versions` 只包含 `vips: 8.18.3, sharp: 0.33.5`（无内置 libvips），产物
`node_modules/sharp/src/build/Release/sharp-linux-x64.node`。注意 `node-addon-api` 必须锁在
`7.1.1`（8.x 编译报 `HasExtendedFinalizer` 错误），并显式加入 `node-gyp`。

> 升级 sharp / 换机时若出现上述崩溃，请重复 `npm rebuild sharp --build-from-source`。
> 若 `npm install` 卡在下载预编译包，请先开 Clash 代理并设置 `http_proxy/https_proxy`。

## 构建

```bash
git clone https://github.com/rustardust/yiyin-linux.git
cd yiyin-linux
cp .env.example .env.local && sed -i "s|/absolute/path/to/yiyin-linux|$PWD|" .env.local   # 仅开发态需要绝对路径
npm install            # 首次（见上方 sharp 说明）
npm run build          # vite build → dist-electron
npm run dist           # electron-builder --linux --dir → dist/linux-unpacked
npm run dist:rpm       # 再调用 scripts/build-rpm.sh → dist/*.rpm
```

网络受限时：

```bash
export http_proxy=http://127.0.0.1:7897 https_proxy=http://127.0.0.1:7897
export ELECTRON_MIRROR=https://npmmirror.com/mirrors/electron/
export ELECTRON_BUILDER_BINARIES_MIRROR=https://npmmirror.com/mirrors/electron-builder-binaries/
```

### 打包说明

electron-builder 自带的 `fpm 1.9.3` 与 Fedora 45 的 `rpmbuild 4.20` 不兼容（`--define buildroot`
被忽略，BUILDROOT 未填充，报一片 `File not found`），所以 RPM 改由 `scripts/build-rpm.sh`
用自带 spec 直接调用 `rpmbuild` 生成：

- 安装到 `/opt/yiyin`，`/usr/bin/yiyin` 为符号链接
- `chrome-sandbox` 置为 4755（setuid 沙箱）
- 附带 hicolor 多尺寸图标、`yiyin.desktop`、LICENSE
- 刷新 desktop database / icon cache 的 post 脚本

安装：

```bash
sudo dnf install -y dist/yiyin-1.6.0-1.fc45.x86_64.rpm
```

## 相对上游的改动

| 文件 | 改动 |
| --- | --- |
| `electron/src/config.ts` | 默认字体 `PingFang SC` → `Noto Sans CJK SC`；Linux 下旧配置自动迁移并写回 |
| `web/components/font-select/index.svelte` | 默认选中字体改为 `Noto Sans CJK SC` |
| `web/modules/text-tool/index.ts` | 字体回退链 `"PingFang SC", "Noto Sans CJK SC", sans-serif` |
| `electron/main/app.ts` | Linux 跳过更新检查（上游无 Linux 包）；窗口补 `icon` |
| `icon/icon.png`、`web/public/icon.png`、`build/icons/*` | 由 `icon.ico` 派生的 Linux 图标（16–1024） |
| `package.json` | `sharp@0.33.5`；`node-gyp`、`node-addon-api@7.1.1`；`productName: yiyin`（避免中文安装路径）、`linux` 段（icon/executableName/desktop）、`dist` / `dist:rpm` 脚本 |
| `scripts/build-rpm.sh`、`scripts/yiyin.desktop` | 自写 RPM 打包（绕过 fpm 兼容问题）、桌面项 |
| `.env` / `.env.example` / `.env.local` | 版本号（构建必需）与开发态本机路径模板 |

## 已知限制

- 窗口为无边框窗口，拖动由 `-webkit-app-region: drag` 实现，在 XWayland 下正常；若切换到原生
  Wayland（`--ozone-platform=wayland`）拖动行为可能受限，本机默认走 XWayland。
- 上游的「检查更新」在 Linux 上直接跳过，不会提示下载 Windows/macOS 安装包。
- 输出格式沿用上游（jpg），EXIF 依赖随包的 exiftool（Perl 脚本）。
- 未生成 AppImage / deb 包；`deb` 目标同样依赖 fpm，若有需要可按同一思路补 spec。

## 验证记录

- `vite build` 通过；Electron 24 下 sharp `CREATE_OK` / `FILE_OK`
- 通过主进程 API 端到端生成水印：`addTask` + `startTask` → `~/Pictures/watermark/*.jpg`，
  中文水印、模糊背景、EXIF 文本均正常
- 安装后的 RPM 版本同样端到端生成成功，`desktop-file-validate` 无报错
