# Dolphin

Niri 与 GNOME 共用 Dolphin 26.08.1（Qt 6.11 / KF6）。[kdeglobals](.config/kdeglobals) 指定 Papirus-Dark 图标主题，并将 kitty 设为终端，[dolphinrc](.config/dolphinrc) 管理 Dolphin 的偏好设置，[FileManager1 服务](.local/share/dbus-1/services/org.freedesktop.FileManager1.service) 将 D-Bus 的文件管理请求交给 Dolphin。

## GNOME 窗口按钮

1. 用 `./install.sh gnome` 或 `./install.sh all` 部署后，运行 `~/.local/bin/dolphin-gnome-restore`。它会创建 Breeze 影子主题，将最小化、最大化、还原和关闭按钮换成 Adwaita 图标。缺少 Papirus 时会提示安装方式。[外观恢复脚本](.local/bin/dolphin-gnome-restore)
2. 重新打开 Dolphin 查看按钮。Fedora 或 GNOME 大版本升级后，可重新运行脚本并检查外观。
3. 要还原 Breeze 按钮，运行 `~/.local/bin/dolphin-gnome-restore --uninstall`，再重新打开 Dolphin。

## 修改配置

KConfig 会沿符号链接写回 `kdeglobals` 和 `dolphinrc`。Dolphin 也会自动更新 `Version` 与 `ViewPropsTimestamp`，提交前用 `git diff` 核对。
