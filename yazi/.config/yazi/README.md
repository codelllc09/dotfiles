# Yazi 26.9.1 速查

## 键位

| 按键 | 操作 |
|---|---|
| `T` | 最大化或还原预览，`j`／`k` 换图，`+`／`-` 缩放。预览上限 2000 × 2000。 |
| `Ctrl+T` | Wayland 下打开 swayimg 画廊，优先显示选中项，其次是光标所在目录或当前列表。 |
| `g` `o` | 用系统文件管理器打开当前目录。用 `xdg-mime query default inode/directory` 查看默认应用。 |
| `o` | 用默认程序打开。 |
| `O` 或 `Shift+Enter` | 选择打开方式。图片可选系统默认、swayimg、GIMP，视频可选 mpv、VLC，两类均可定位文件。音频沿用默认规则。 |
| `Ctrl+O` | 按回车确认，在 mimeopen 列表中输入应用编号，再按回车。 |
| `X` | 通过 open-with-cmd 输入命令打开文件。 |

## 看图

- swayimg 中按 `Enter` 切换画廊与单图，`Esc` 返回 Yazi。单图用 `PgDn`／`PgUp` 换图，方向键或拖动平移，换图时重新计算缩放。
- 本机另有 `~/.config/swayimg/init.lua`，使用 Maple Mono NF CN 显示中文文件名。画廊用 `hjkl` 移动，单图用 `j/k` 换图、`h/l` 平移，`gg`／`G` 跳首尾，`q` 退出。
- 视频缩略图由 ffmpegthumbnailer 默认截取片长 10% 处的画面。

## 维护

- [keymap.toml](keymap.toml) 的 shell 命令用 `%h` 表示光标文件，[yazi.toml](yazi.toml) 的 opener 用 `%s` 表示选中文件。这里的 `$0`、`$1`、`$@` 会由 shell 解释。
- 本机在 tmux 下曾遇到 `--block --confirm` 组合不执行。`Ctrl+O` 保留 `--block` 和回车确认。
- 增量规则写在 `[[open.prepend_rules]]` 和 `[[plugin.prepend_previewers]]` 下。修改后重启 Yazi。
- `ya pkg list` 查看插件，`ya pkg add` 添加插件。重装用 [install-plugins.sh](scripts/install-plugins.sh)，它会恢复 Office 预览补丁。
