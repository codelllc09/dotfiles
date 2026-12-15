# yazi 配置说明(自用速查)

> 本目录配置均在 2026-11-03 折腾并实测通过。改动前先读「踩坑记录」,别重复踩。

## 额外键位(keymap.toml)

| 键 | 功能 | 说明 |
|---|---|---|
| `<C-t>` | 缩略图画廊 | 调 swayimg gallery 模式看当前目录 |
| `T` | 预览面板最大化/还原 | 全屏快速预览,j/k 上下张 |
| `+` / `-` | 终端内预览图缩放 | zoom 插件 |
| `g` `o` | 用系统文件管理器打开当前目录 | xdg-open(跟随 xdg 默认) |
| `o` | 默认程序直接打开 | **不弹菜单**(26.x 就是这样) |
| `O` 或 `Shift+Enter` | 弹 opener 候选菜单 | 见下表 |
| `<C-o>` | 系统应用选择器 | 流程:按 C-o → 回车确认 → mimeopen 编号列表 → 输编号回车打开 |
| `X` | 手输任意命令打开 | open-with-cmd 插件,输入程序名回车 |

### `O` 菜单候选(yazi.toml 的 opener 配置)

| 文件类型 | 候选 |
|---|---|
| 图片 | Open(xdg-open→Loupe)/ **swayimg** / GIMP / Reveal |
| 视频/音频 | **mpv** / VLC(flatpak) / Reveal |

## 踩坑记录(yazi 26.x,改配置前必读)

1. **shell/opener 占位符是 `%h`/`%s` 系列**,旧的 `$0`/`$@`/`$1` 已废弃——
   旧写法会原样透传给 sh(`$0`→`"sh"`、`$@`→空参),命令静默失败,极难排查。
   - shell 命令模板:`%h`=hover 文件(展开自动加引号,中文/空格安全)
   - opener 的 run:`%s`=全部选中文件
   - 完整参数见 https://yazi-rs.github.io/docs/configuration/keymap/
2. **`--block` 与 `--confirm` 组合在部分终端(如 tmux)下静默不执行**——
   所以 `<C-o>` 只用 `--block`(多一步回车确认),别"优化"成 `--block --confirm`。
3. **增量规则挂在对应表下**:`[[open.prepend_rules]]`、`[[plugin.prepend_previewers]]`,
   不是顶层 `[[prepend_open_rules]]`(会报 kebab-case 错误)。
4. 改完配置**重启 yazi** 最稳(热重载对部分改动不生效)。

## 依赖

| 依赖 | 用途 | 状态 |
|---|---|---|
| mpv | 视频默认播放(opener) | ✅ 已装 |
| perl-File-MimeInfo | `<C-o>` 的 mimeopen | ✅ 已装 |
| open-with-cmd 插件 | `X` 手输命令打开 | ✅ 已装(ya pkg) |
| swayimg | `<C-t>` 画廊 + `O` 翻图 | ✅ 已装(配置见下) |
| gimp | `O` 修图 | ✅ 已装 |
| VLC | flatpak 版视频备选(`flatpak run org.videolan.VLC`) | ✅ 已装 |

## 相关文件

- `~/.config/swayimg/init.lua` —— swayimg 字体(Maple Mono NF CN,解决中文文件名变 ?)
  和 vim 键位(j/k 翻图、h/l 平移、`gg`/G 首末张、q 退出;gallery 模式 hjkl 选择)
- `~/.config/wezterm/wezterm.lua` —— 终端字体同为 Maple Mono NF CN
- xdg 默认文件管理器:`xdg-mime query default inode/directory`
  (想换:`xdg-mime default nemo.desktop inode/directory`)

## 常用维护命令

```bash
ya pkg list                       # 查看已装插件
ya pkg add yazi-rs/plugins:xxx    # 装官方插件
yazi --debug                      # 调试启动(配置报错会打印)
```
