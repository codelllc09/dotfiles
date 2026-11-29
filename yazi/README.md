# Yazi

Yazi 26.9.1 的终端预览、图片缩放与 Wayland 画廊共用一组[自定义键位](.config/yazi/keymap.toml)。[yazi.toml](.config/yazi/yazi.toml) 将预览尺寸上限设为 2000 × 2000。

## 新机部署

1. 安装 Yazi，从仓库根目录运行任一桌面模式的 `./install.sh`。
2. 运行 `ya pkg install`，按 [package.toml](.config/yazi/package.toml) 还原 9 个插件及其锁定版本。
3. 需要 Wayland 画廊与视频缩略图时，用 dnf 安装 `swayimg`、`ffmpegthumbnailer`。本机版本分别为 5.6 与 2.3。

## 看图

| 场景 | 操作 |
|---|---|
| 终端内预览 | `T` 最大化或还原预览，`j`／`k` 换图，`+`／`-` 缩放。 |
| Wayland 画廊 | `Ctrl+T` 打开 swayimg，`Enter` 切换画廊与单图，`Esc` 回到 Yazi。 |
| 单图浏览 | `PgDn`／`PgUp` 换图，方向键或拖动平移，换图时会重新计算缩放。 |

视频缩略图默认截取片长 10% 处的画面。
