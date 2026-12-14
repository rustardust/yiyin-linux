#!/usr/bin/env bash
# 用 rpmbuild 打包 dist/linux-unpacked，生成 RPM。
# electron-builder 自带的 fpm 1.9.3 与 Fedora 45 的 rpmbuild 4.20 不兼容
# （--define buildroot 被忽略，导致 "File not found"），故用本脚本直接调用 rpmbuild。
#
# 用法：scripts/build-rpm.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

APP_DIR="$ROOT/dist/linux-unpacked"
[ -x "$APP_DIR/yiyin" ] || { echo "缺少 $APP_DIR，请先运行 npm run build && npx electron-builder --linux --dir" >&2; exit 1; }

VERSION="$(node -p "require('./package.json').version")"
NAME=yiyin
INSTALL_DIR=/opt/yiyin
TOP="$ROOT/dist/rpmbuild"

rm -rf "$TOP"
mkdir -p "$TOP"/{SPECS,SOURCES,BUILD,RPMS,SRPMS}

cat > "$TOP/SPECS/$NAME.spec" <<SPEC
Name:           $NAME
Version:        $VERSION
Release:        1%{?dist}
Summary:        照片水印添加工具（壹印）
License:        GPL-3.0
URL:            https://github.com/ggchivalrous/yiyin
Vendor:         yiyin-linux fork
AutoReqProv:    no

Requires:       gtk3
Requires:       libnotify
Requires:       nss
Requires:       nspr
Requires:       libX11
Requires:       libXext
Requires:       libXcomposite
Requires:       libXdamage
Requires:       libXfixes
Requires:       libXrandr
Requires:       libXcursor
Requires:       libXScrnSaver
Requires:       libXtst
Requires:       libxkbcommon
Requires:       libdrm
Requires:       mesa-libGL
Requires:       mesa-libgbm
Requires:       alsa-lib
Requires:       at-spi2-core
Requires:       xdg-utils
Requires:       vips
Requires:       perl

%description
壹印是一款为照片添加相机参数水印的工具。这是针对 Linux 的移植版本，
使用系统 libvips 重建 sharp，支持 Fedora / Wayland (XWayland)。

%install
mkdir -p %{buildroot}$INSTALL_DIR
cp -a "$APP_DIR"/. %{buildroot}$INSTALL_DIR/
# Electron 沙箱需要 setuid
chmod 4755 %{buildroot}$INSTALL_DIR/chrome-sandbox
install -Dpm644 "$ROOT/scripts/$NAME.desktop" %{buildroot}/usr/share/applications/$NAME.desktop
install -Dpm644 "$ROOT/LICENSE" %{buildroot}/usr/share/licenses/$NAME/LICENSE
for s in 16 32 48 64 128 256 512 1024; do
  install -Dpm644 "$ROOT/build/icons/\${s}x\${s}.png" \\
    %{buildroot}/usr/share/icons/hicolor/\${s}x\${s}/apps/$NAME.png
done
mkdir -p %{buildroot}/usr/bin
ln -sf $INSTALL_DIR/$NAME %{buildroot}/usr/bin/$NAME

%post
update-desktop-database -q /usr/share/applications &>/dev/null || :
gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor &>/dev/null || :

%postun
update-desktop-database -q /usr/share/applications &>/dev/null || :
gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor &>/dev/null || :

%files
$INSTALL_DIR
/usr/bin/$NAME
/usr/share/applications/$NAME.desktop
/usr/share/licenses/$NAME/LICENSE
/usr/share/icons/hicolor/*/apps/$NAME.png
SPEC

printf '\n%%changelog\n* %s yiyin-linux fork <yi@localhost> - %s-1\n- Linux port of yiyin (system libvips, XWayland, RPM packaging)\n' \
  "$(LC_ALL=C date '+%a %b %d %Y')" "$VERSION" >> "$TOP/SPECS/$NAME.spec"

rpmbuild -bb --define "_topdir $TOP" "$TOP/SPECS/$NAME.spec"

RPM_FILE="$(find "$TOP/RPMS" -name '*.rpm' | head -1)"
mkdir -p "$ROOT/dist"
cp "$RPM_FILE" "$ROOT/dist/"
echo "已生成: $ROOT/dist/$(basename "$RPM_FILE")"
