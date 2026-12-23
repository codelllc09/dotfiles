# 复制模式 / 搜索模式 · 操作手册

2026-12-23 按 WezTerm nightly `20261221_020340_d3ea91de` 的 `wezterm show-keys` 核对。[模式入口](wezterm.lua) · [复制和搜索键表](copy_keys.lua)

## 总览

- 普通模式下用 `Shift+PageUp`／`Shift+PageDown` 翻页，`Ctrl+Shift+Home`／`Ctrl+Shift+End` 到顶／底。
- `Ctrl+Shift+X` 进入复制模式，`Ctrl+Shift+F` 直接搜索。标签栏右侧的黄色徽章显示 `COPY-MODE` 或 `SEARCH-MODE`。
- 复制模式中 `Esc` 或 `/` 打开搜索。搜索时 `Esc` 返回并清除选区，`Tab` 返回并保留匹配选区。
- 在复制模式按 `y` 复制后可继续浏览。按 `Q`（`Shift+Q`）清空搜索词并退出，保留视口位置。`q`、`:`、`Ctrl+G`、`Ctrl+C` 均无动作。

## 复制模式

| 键 | 作用 |
|---|---|
| `v` / `V` / `Ctrl+V` | 字符 / 行 / 块选区。再按同一选区键取消 |
| `h j k l` / 方向键 | 移动 |
| `w` `b` `e` | 词跳(前/后/词尾) |
| `0` / `^` / `$` | 行首 / 首字符 / 行尾 |
| `Ctrl+A` / `Ctrl+E` | 行首 / 行尾(readline 习惯) |
| `n` / `m` | 向下 / 向上半屏 |
| `Ctrl+u` / `Ctrl+d` | 上 / 下半屏(默认,vim 习惯) |
| `g` / `G` | 回滚区顶 / 底 |
| `f` 或 `F` 后接字符 | 行内向前或向后查找该字符。`;` 重复，`,` 反向 |
| `o` | 光标跳到选区另一端(扩选前先按它) |
| **`y`** | 复制到剪贴板和鼠标选区，清除高亮，留在复制模式 |
| `/` 或 `Esc` | 进搜索态 |
| **`Q`** | **退出**(留在原位,顺带清搜索词) |

## 搜索态

| 键 | 作用 |
|---|---|
| 直接打字 | 输入搜索词(子串即可) |
| `Enter` / `↑` / `Ctrl+P` | 上一个匹配 |
| `↓` / `Ctrl+N` | 下一个匹配 |
| `PageUp` / `PageDown` | 按页查找上一个 / 下一个匹配 |
| `Ctrl+U` | 清空搜索词 |
| `Ctrl+R` | [循环切换](https://github.com/wezterm/wezterm/blob/d3ea91de7c80dbf1d4833c1e636ca4c9efe42630/wezterm-gui/src/overlay/copy.rs#L687-L695)区分大小写、忽略大小写、智能大小写、正则表达式 |
| **`Esc`** | 返回复制模式，清除匹配选区，可用 `v` 重新选取 |
| **`Tab`** | 返回复制模式，保留匹配选区，可直接按 `y` 复制 |

## 典型流程

- 手动选取　`Ctrl+Shift+X` → `v` → 移动 → `y` → `Q`。
- 复制匹配词　`Ctrl+Shift+F` → 输入搜索词 → `↑`／`↓` 选匹配 → `Tab` → `y` → `Q`。
- 搜索后重新选取　`Ctrl+Shift+X` → `/` → 输入搜索词 → `Esc` → `v` → 移动 → `y` → `Q`。
- 返回底部　退出复制模式后按 `Ctrl+Shift+End`。

## 注意事项

- 从普通模式进入会清空旧搜索词并将光标移到当前视口中间。复制模式内用 `/` 或 `Ctrl+Shift+F` 再次搜索会保留搜索词。
- 搜索时 `y` 会输入字母，`Ctrl+Y` 无动作。先用 `Tab` 保留选区或用 `Esc` 清除选区。`o` 可切换扩选的一端。
- `Ctrl+Shift+V` 是终端粘贴键。复制模式的 `Ctrl+V` 用来选择矩形，在 Pi 输入框中则用于粘贴图片。
- 修改键表后用 `wezterm show-keys --lua --key-table copy_mode` 和 `wezterm show-keys --lua --key-table search_mode` 核对。2026-09-09 的按键设计和模式切换记录见 [copy_keys.lua](copy_keys.lua)。

## 与 Vim 的对应

复制模式只读终端历史。`hjkl`、`v`、`y` 和 `/` 沿用 Vim 习惯，`d`、`c`、`x` 和 `:q` 不可用。按 `Q` 回到前台程序，程序内的 Vim 模式由它自己管理。
