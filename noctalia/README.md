# Noctalia

Noctalia 管理 Niri 的顶栏、启动器、剪贴板与空闲时触发的操作。顶栏显示 CPU、内存、网速与输入法状态。新机先按 [Niri 会话](../niri/README.md) 部署并启用服务。

## 顶栏输入状态

在 Fedora 安装 `gcc`、`pkgconf-pkg-config` 和 `glib2-devel` 后，从仓库根目录编译中英文输入状态指示器。顶栏的 [panel-status 插件](.local/share/noctalia/plugins/panel-status/) 会调用生成的可执行文件。

```bash
mkdir -p ~/.local/libexec
cc -O2 noctalia/.local/share/noctalia/plugins/panel-status/fcitx-mode.c \
  $(pkg-config --cflags --libs gio-2.0) -o ~/.local/libexec/waybar-fcitx-mode
```

## 泡泡屏保

将泡泡视频复制到 `~/Videos/bubbles-loop.webm`。若要自行生成视频，安装 NumPy、Pillow 及支持 libvpx 的 FFmpeg，从仓库根目录运行：

```bash
mkdir -p ~/Videos
python3 noctalia/.local/share/bubble-screensaver/render.py ~/Videos/bubbles-loop.webm
```

空闲 10 分钟后会播放，也可运行 `~/.local/bin/screensaver` 试播。移动鼠标、点击或按键即可退出。播放需要 GJS、GTK 3 layer-shell 和 GStreamer 的 Matroska、VP8 与 gtkwaylandsink 支持。[播放脚本](.local/bin/screensaver)

## 修改配置

顶栏与空闲时触发的操作写在 [config.toml](.config/noctalia/config.toml)。在图形界面所做的修改会写入 `~/.local/state/noctalia/settings.toml`，同名设置以该文件为准。
