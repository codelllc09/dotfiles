# Yazi

Yazi 26.9.1 · [操作速查](.config/yazi/README.md) · [键位](.config/yazi/keymap.toml) · [预览与打开方式](.config/yazi/yazi.toml) · [标签配色](.config/yazi/theme.toml)

## 部署

1. 安装 Yazi 和 Git，在仓库根目录运行任一桌面模式的 `./install.sh`。
2. 运行 [`~/.config/yazi/scripts/install-plugins.sh`](.config/yazi/scripts/install-plugins.sh)，按 [package.toml](.config/yazi/package.toml) 安装 9 个插件。自定义 XDG 配置目录时，从对应的 `yazi/scripts/` 运行。

插件源码由 `ya` 下载。脚本调用 `ya pkg install`，再将 office.yazi 的 `ya.preview_widgets` 改为 `ya.preview_widget`。重复安装也用此脚本，直接运行 `ya pkg install` 会因本地修改中止。升级 Office 插件时，需核对脚本里的版本和校验值。

## 按需安装

| 功能 | 依赖 |
|---|---|
| Wayland 画廊、视频缩略图 | swayimg、ffmpegthumbnailer |
| 打开方式 | mimeopen（Fedora 的 perl-File-MimeInfo）、GIMP、mpv、VLC（Flatpak） |
| Office 预览 | LibreOffice、pdftoppm |
| EPUB、CBZ、CBR 预览 | gnome-epub-thumbnailer、unzip、unrar |
| [SQLite 预览](.config/yazi/scripts/sqlite-preview.py) | Python 3 标准库 |
