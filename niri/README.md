# Niri

Niri 26.04 的会话使用 kitty、Noctalia 和 Fcitx 5。登录时会启动 KDE Connect 指示器，PDF 默认用 Papers 打开，PNG 和 JPEG 用 Loupe。[默认应用](.config/niri-mimeapps.list)

## 新机部署

1. 安装 Niri、Noctalia、kitty 和 Fcitx 5，按 [Fcitx 5 与徐码](../fcitx5/README.md) 安装 Rime 所需的依赖。若要带入旧机词库，先按该指南恢复数据。
2. 从仓库根目录运行 `./install.sh niri`。两套桌面共用同一账号时也可用 `./install.sh all`。
3. 运行下列命令，下次登录 Niri 时会自动启动 Noctalia 和 Fcitx 5。顶栏的输入法状态指示器需另外编译，见 [Noctalia 设置](../noctalia/README.md)。

```bash
systemctl --user daemon-reload
systemctl --user enable noctalia.service fcitx5-niri.service
```

## 常用快捷键

| 按键 | 动作 |
|---|---|
| `Super+T`、`Super+D` | 打开 kitty、打开 Noctalia 启动器 |
| `Super+S`、`Super+N` | 打开控制中心、查看通知 |
| `Super+Y`、`Super+Shift+Y` | 打开剪贴板历史记录、标注剪贴板图片（需 wl-clipboard 的 `wl-paste`） |
| `Print`、`Ctrl+Print`、`Alt+Print` | 交互式截图、全屏截图、当前窗口截图 |
| `Super+Alt+L` | 用 swaylock 锁屏 |

修改快捷键、窗口规则或启动项时，编辑 [config.kdl](.config/niri/config.kdl)。
