#!/bin/sh
# Lusion — one-line installer for OpenWrt / ImmortalWrt (23.05+, ucode LuCI)
# Fork: yousalovehanser/luci-theme-lusion (installs from the fork archive)
#
# Usage (on the router over SSH):
#   sh install.sh                     install fork main and enable Lusion
#   sh install.sh --version v0.2.3    install a specific tag
#   sh install.sh --branch main       install from a specific branch (default: main)
#   sh install.sh --files             copy files only (kept for compatibility)
#   sh install.sh --no-enable         install/upgrade but keep the current theme
#   sh install.sh --uninstall         remove Lusion and restore the previous theme
#
# Or directly:
#   wget -qO- https://raw.githubusercontent.com/yousalovehanser/luci-theme-lusion/main/install.sh | sh

REPO="yousalovehanser/luci-theme-lusion"
PKG="luci-theme-lusion"
BRANCH="${LUSION_BRANCH:-main}"

VERSION=""
ENABLE=1
UNINSTALL=0

TMP="/tmp/lusion-install.$$"

log() { printf '\033[1;35m[lusion]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[lusion]\033[0m %s\n' "$*"; }
die() { printf '\033[1;31m[lusion]\033[0m %s\n' "$*" >&2; exit 1; }

while [ $# -gt 0 ]; do
	case "$1" in
		--version|-v)
			[ -n "$2" ] || die "缺少版本号，例如 --version v0.2.3"
			VERSION="$2"; shift 2 ;;
		--version=*)
			VERSION="${1#*=}"; shift ;;
		--branch|-b)
			[ -n "$2" ] || die "缺少分支名，例如 --branch main"
			BRANCH="$2"; shift 2 ;;
		--branch=*)
			BRANCH="${1#*=}"; shift ;;
		--files)
			shift ;;
		--no-enable)
			ENABLE=0; shift ;;
		--uninstall)
			UNINSTALL=1; shift ;;
		-h|--help)
			sed -n '2,/^$/p' "$0" 2>/dev/null | sed 's/^# //; s/^#//' || true
			exit 0 ;;
		*)
			die "未知参数: $1（使用 --help 查看用法）" ;;
	esac
done

fetch() {
	# fetch <url> <dest>
	url="$1"; out="$2"
	if command -v curl >/dev/null 2>&1; then
		curl -fL --connect-timeout 15 -o "$out" "$url" 2>/dev/null && return 0
	fi
	if command -v wget >/dev/null 2>&1; then
		if wget -q -O "$out" "$url" 2>/dev/null; then return 0; fi
		if wget -q --no-check-certificate -O "$out" "$url" 2>/dev/null; then return 0; fi
	fi
	return 1
}

refresh_luci() {
	rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache /tmp/luci-sessions 2>/dev/null
	[ -x /etc/init.d/rpcd ] && /etc/init.d/rpcd reload >/dev/null 2>&1
	if [ -x /etc/init.d/uhttpd ]; then
		/etc/init.d/uhttpd restart >/dev/null 2>&1 || true
	fi
}

restore_theme() {
	uci -q delete luci.themes.Lusion
	if [ "$(uci -q get luci.main.mediaurlbase)" = "/luci-static/lusion" ]; then
		if [ -d /www/luci-static/bootstrap ]; then
			uci set luci.main.mediaurlbase=/luci-static/bootstrap
		elif [ -d /www/luci-static/argon ]; then
			uci set luci.main.mediaurlbase=/luci-static/argon
		else
			uci -q delete luci.main.mediaurlbase
		fi
	fi
	uci commit luci
}

do_uninstall() {
	log "正在卸载 Lusion ..."
	if command -v apk >/dev/null 2>&1 && apk info -e "$PKG" >/dev/null 2>&1; then
		apk del "$PKG"
	elif command -v opkg >/dev/null 2>&1 && opkg list-installed 2>/dev/null | grep -q "^${PKG} "; then
		opkg remove "$PKG"
	else
		if [ -f /usr/share/lusion/files.list ]; then
			while read -r f; do
				case "$f" in
					/www/luci-static/lusion/*|/www/luci-static/resources/menu-lusion.js|/www/luci-static/resources/view/lusion/*|/usr/share/ucode/luci/template/themes/lusion/*|/usr/libexec/lusion-*|/etc/uci-defaults/85_luci-theme-lusion|/usr/share/luci/menu.d/luci-theme-lusion.json|/usr/share/rpcd/acl.d/luci-theme-lusion.json|/usr/share/rpcd/ucode/luci.lusion|/usr/share/rpcd/ucode/luci.wolultra|/usr/share/lusion/*|/lib/upgrade/keep.d/luci-theme-lusion)
						rm -f "$f" ;;
				esac
			done < /usr/share/lusion/files.list
		fi
		rm -rf /www/luci-static/lusion /www/luci-static/resources/view/lusion /usr/share/ucode/luci/template/themes/lusion /usr/share/lusion 2>/dev/null
		rm -f /www/luci-static/resources/menu-lusion.js /usr/libexec/lusion-* /etc/uci-defaults/85_luci-theme-lusion \
		      /usr/share/luci/menu.d/luci-theme-lusion.json /usr/share/rpcd/acl.d/luci-theme-lusion.json \
		      /usr/share/rpcd/ucode/luci.lusion /usr/share/rpcd/ucode/luci.wolultra \
		      /lib/upgrade/keep.d/luci-theme-lusion 2>/dev/null
	fi
	restore_theme
	refresh_luci
	log "已卸载 Lusion，主题已切回原默认主题（/etc/config/lusion 与自定义壁纸目录保留）。"
	exit 0
}

[ "$UNINSTALL" = 1 ] && do_uninstall

mkdir -p "$TMP" || die "无法创建临时目录 $TMP"
cleanup() { rm -rf "$TMP"; }
trap cleanup EXIT INT TERM

log "Lusion 安装器 — 仓库: https://github.com/${REPO}"

if [ -n "$VERSION" ]; then
	case "$VERSION" in
		v*) TAG="$VERSION" ;;
		*) TAG="v$VERSION" ;;
	esac
	REF_NAME="$TAG"
	SRC_URL="https://github.com/${REPO}/archive/refs/tags/${TAG}.tar.gz"
else
	REF_NAME="$BRANCH"
	SRC_URL="https://github.com/${REPO}/archive/refs/heads/${BRANCH}.tar.gz"
fi

SRC="$TMP/lusion-src.tar.gz"
log "下载源码包（${REF_NAME}）: $SRC_URL"
fetch "$SRC_URL" "$SRC" || die "下载失败，请检查网络或指定 --version，例如 --version v0.2.3"
[ -s "$SRC" ] || die "源码包为空"

mkdir -p "$TMP/src"
tar -xzf "$SRC" -C "$TMP/src" || die "解压失败（需要足够空间与 /tmp 写权限）"
SRC_DIR=""
for d in "$TMP"/src/*; do
	[ -d "$d" ] && SRC_DIR="$d" && break
done
[ -n "$SRC_DIR" ] && [ -d "$SRC_DIR/htdocs/luci-static/lusion" ] || die "源码包结构异常（缺少 htdocs/luci-static/lusion）"

log "以文件方式安装（适用于 opkg / apk / 无包管理环境）..."
mkdir -p /www/luci-static/lusion /www/luci-static/resources/view/lusion \
	/usr/share/ucode/luci/template/themes/lusion /usr/share/lusion || die "无法创建安装目录"

CONFIG_BACKUP=""
if [ -f /etc/config/lusion ]; then
	CONFIG_BACKUP="$TMP/lusion.config.bak"
	cp -p /etc/config/lusion "$CONFIG_BACKUP" || die "无法备份 /etc/config/lusion"
fi

cp -a "$SRC_DIR/htdocs/luci-static/lusion/." /www/luci-static/lusion/ || die "复制主题静态资源失败"
cp -a "$SRC_DIR/htdocs/luci-static/resources/menu-lusion.js" /www/luci-static/resources/menu-lusion.js || die "复制菜单脚本失败"
cp -a "$SRC_DIR/htdocs/luci-static/resources/view/lusion/." /www/luci-static/resources/view/lusion/ || die "复制页面脚本失败"
cp -a "$SRC_DIR/ucode/template/themes/lusion/." /usr/share/ucode/luci/template/themes/lusion/ || die "复制模板失败"
cp -a "$SRC_DIR/root/." / || die "复制系统文件失败"

# 保留已有配置（全新安装则使用包内默认配置）
if [ -n "$CONFIG_BACKUP" ]; then
	cp -p "$CONFIG_BACKUP" /etc/config/lusion || warn "恢复 /etc/config/lusion 失败"
fi

chmod 755 /usr/libexec/lusion-* /etc/uci-defaults/85_luci-theme-lusion 2>/dev/null

# 生成文件清单，供文件方式卸载使用
FILES_LIST="/usr/share/lusion/files.list"
: > "$FILES_LIST"
( cd "$SRC_DIR/htdocs/luci-static/lusion" && find . -type f ) | sed 's#^\./#/www/luci-static/lusion/#' >> "$FILES_LIST"
echo "/www/luci-static/resources/menu-lusion.js" >> "$FILES_LIST"
( cd "$SRC_DIR/htdocs/luci-static/resources/view/lusion" && find . -type f ) | sed 's#^\./#/www/luci-static/resources/view/lusion/#' >> "$FILES_LIST"
( cd "$SRC_DIR/ucode/template/themes/lusion" && find . -type f ) | sed 's#^\./#/usr/share/ucode/luci/template/themes/lusion/#' >> "$FILES_LIST"
( cd "$SRC_DIR/root" && find . -type f ) | sed 's#^\./##; s#^#/#' >> "$FILES_LIST"

# Register / enable
if [ "$ENABLE" = 1 ]; then
	if [ -x /etc/uci-defaults/85_luci-theme-lusion ]; then
		/etc/uci-defaults/85_luci-theme-lusion
	else
		uci -q get luci.themes.Lusion >/dev/null 2>&1 || uci set luci.themes.Lusion=/luci-static/lusion
		uci set luci.main.mediaurlbase=/luci-static/lusion
		uci commit luci
	fi
else
	uci -q get luci.themes.Lusion >/dev/null 2>&1 || uci set luci.themes.Lusion=/luci-static/lusion
	uci commit luci
fi

refresh_luci

INSTALLED_VER=$(cat /usr/share/lusion/version 2>/dev/null || echo "?")
log "Lusion v${INSTALLED_VER}（${REF_NAME}）安装完成。"
if [ "$ENABLE" = 1 ]; then
	log "请刷新浏览器（建议强制刷新）并重新登录一次，然后打开  http://<路由器IP>/cgi-bin/luci/  、或直接访问 /cgi-bin/luci/admin/lusion/overview"
else
	log "已注册主题 luci.themes.Lusion，可在 系统 → 系统 → 语言和界面 中手动切换。"
fi
log "卸载命令: sh install.sh --uninstall"
exit 0