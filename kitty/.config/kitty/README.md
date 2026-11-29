# kitty 操作对照

Fedora 44／niri · kitty 0.50.0 · WezTerm 20260901 nightly · 2026-11-12 核对。

以下比较这台机器的终端键位，合并同一键的大小写与符号别名。表中的“—”表示未绑定该终端动作。

## 通用快捷键

- `Ctrl+Shift+Enter` 向右分割，`Ctrl+Shift+E` 向下分割，`Ctrl+Shift+方向键` 切到对应的相邻窗格。`Ctrl+Shift+W` 确认后关闭当前窗格，`F8` 移到新窗口。
- `Ctrl+Shift+T` 新建标签页，`Ctrl+Shift+N` 新窗口，`Ctrl+Tab`／`Ctrl+Shift+Tab` 切下一页／上一页。
- `Ctrl+Shift+C`／`Ctrl+Shift+V` 复制到剪贴板／从剪贴板粘贴。`Ctrl+Shift+Home`／`Ctrl+Shift+End` 滚动到顶部／底部。
- `Ctrl+Shift+O` 开工作区菜单。方向键选择，`Tab` 补全，`Enter` 切换或创建，`Esc` 取消。
- `Ctrl+Shift+I` 开中文缓冲窗口。保存并离开编辑器后，草稿贴回原窗格，再手动发送。空稿直接关闭，回填失败可重试或复制草稿。

## 窗口、标签页与窗格

| 操作 | WezTerm | kitty |
|---|---|---|
| 依次切换窗格 | — | `Ctrl+Shift+[`／`Ctrl+Shift+]` |
| 按编号跳转 | `Ctrl+Shift+1`～`8` 跳标签页，`Ctrl+Shift+9` 跳最后一页 | `Ctrl+Shift+1`～`9`、`Ctrl+Shift+0` 跳标签页内的第 1～10 个窗格 |
| 按提示选窗格／交换窗格 | — | `Ctrl+Shift+F7`／`Ctrl+Shift+F8` |
| 调整窗格大小 | `Ctrl+Alt+Shift+方向键` | `Ctrl+Shift+R` 进入调整模式 |
| 放大／还原当前窗格 | `Ctrl+Shift+Z` | —，同键跳到上一个 shell 提示符 |
| 重排窗格 | — | `Ctrl+Shift+F`／`Ctrl+Shift+B` 向前／向后移，`Ctrl+Shift+反引号` 移到第一个 |
| 切上一／下一标签页的备用键 | `Ctrl+PageUp`／`Ctrl+PageDown` | 用 `Ctrl+Shift+Tab`／`Ctrl+Tab` |
| 左／右移标签页 | `Ctrl+Shift+PageUp`／`Ctrl+Shift+PageDown` | `Ctrl+Shift+,`／`Ctrl+Shift+.` |
| 关闭整个标签页 | `Super+W` | `Ctrl+Shift+Q` |
| 重命名标签页 | — | `Ctrl+Alt+Shift+T`，或双击标签页 |
| 全屏 | `Alt+Enter` | `Ctrl+Shift+F11` |
| 最大化／隐藏窗口 | `Ctrl+Shift+M` 隐藏 | `Ctrl+Shift+F10` 最大化，隐藏交给桌面 |
| 放大／缩小／重置字体 | `Ctrl+=`／`Ctrl+-`／`Ctrl+0`，也接受 Shift | `Ctrl+Shift+=`／`Ctrl+Shift+-`／`Ctrl+Shift+Backspace` |

WezTerm 另有 `Ctrl+Alt+Shift+5` 向右分割、`Ctrl+Alt+Shift+'` 向下分割。kitty 用上面的通用分屏快捷键。
关整个标签页时，WezTerm 会询问确认。kitty 默认根据窗格中是否有命令在运行来决定是否询问。

## 滚动历史、搜索与剪贴板

| 操作 | WezTerm | kitty |
|---|---|---|
| 向上／下滚动一页 | `Shift+PageUp`／`Shift+PageDown` | `Ctrl+Shift+PageUp`／`Ctrl+Shift+PageDown` |
| 向上／下滚动一行 | — | `Ctrl+Shift+K`／`Ctrl+Shift+J` |
| 清除滚动历史 | `Ctrl+Shift+K` | —。`Ctrl+Shift+Delete` 是重置终端 |
| 搜索历史输出 | `Ctrl+Shift+F` 在原窗格搜索 | `Ctrl+Shift+/` 打开分页器搜索，`Ctrl+Shift+F` 改为前移窗格 |
| 键盘浏览与复制 | `Ctrl+Shift+X` 进复制模式，`Esc` 与搜索切换，`y` 复制，`Q` 退出 | `Ctrl+Shift+H` 在分页器浏览历史输出。`Ctrl+Shift+X` 跳下一个 shell 提示符 |
| 看上一条命令输出 | — | `Ctrl+Shift+G`。跳提示符和取命令输出依赖 shell 集成 |
| 粘贴鼠标选区（Primary Selection） | 中键。配置已释放 `Ctrl+Insert`／`Shift+Insert` | 中键、`Ctrl+Shift+S` 或 `Shift+Insert` |
| 选 Unicode 字符 | `Ctrl+Shift+U`，选后复制到剪贴板及选区 | `Ctrl+Shift+U`，选后插入当前窗格 |

WezTerm 的搜索和复制细节见 `~/.config/wezterm/copy-mode.md`。kitty 用内置分页器，鼠标选取后可按 `Ctrl+Shift+C` 复制。WezTerm 也绑定键盘上的专用 Copy／Paste 键。

## 命令、设置与提示选取

| 操作 | WezTerm | kitty |
|---|---|---|
| 命令面板 | `Ctrl+Shift+P` | `Ctrl+Shift+F3` |
| 重载配置 | `Ctrl+Shift+R` | `Ctrl+Shift+F5`，也已启用自动重载 |
| 调试 | `Ctrl+Shift+L` 开调试覆盖层 | `Ctrl+Shift+F6` 显示配置，`Ctrl+Shift+Esc` 开 kitty 控制命令窗口 |
| 打开说明／编辑配置 | — | `Ctrl+Shift+F1`／`Ctrl+Shift+F2` |
| 轮换布局 | — | `Ctrl+Shift+L`。本配置只启用 splits，没有其他布局可轮换 |

kitty 的 `Ctrl+Shift+P` 是提示选取前缀。接 `F` 插入路径、`Shift+F` 打开路径、`C`／`D` 选文件／目录、`L` 插入行、`W` 插入词、`H` 插入哈希值、`N` 打开文件的指定行、`Y` 打开超链接。WezTerm 配置已禁用 QuickSelect。 [kitty 动作参考](https://sw.kovidgoyal.net/kitty/actions/)

kitty 另带 `Ctrl+Shift+A` 后接 `M`／`L`／`1`／`D` 的透明度键，目前动态透明度未启用。

## 鼠标与工作区行为

| 操作 | WezTerm | kitty |
|---|---|---|
| 左键选取后 | 自动复制到剪贴板和选区 | 保留鼠标选区，用 `Ctrl+Shift+C` 写入剪贴板 |
| 矩形选取 | `Alt`＋左键拖动 | `Ctrl+Alt`＋左键拖动。应用程序接管鼠标时再加 `Shift` |
| 扩大选取 | `Shift`＋左键。矩形扩选再加 `Alt` | 右键或 `Shift`＋左键。应用程序接管鼠标时，用 `Shift`＋右键扩选 |
| 打开链接 | 未形成选区时左键点击 | `Ctrl`＋左键。默认的 `Shift`／`Ctrl+Shift`＋左键也可打开 |
| 拖动窗口 | `Ctrl+Shift` 或 `Super`＋左键拖动 | 窗口由 niri 移动。标签页可在标签栏上拖动重排 |
| 触摸板／滚轮 | 普通滚动倍率为 0.5。全屏程序的替代画面步进为 2 | 触摸板 0.5 倍，鼠标滚轮倍率 2.5。由 kitty 的按整行滚动处理，禁用像素和惯性滚动 |

- kitty 另可用 Alt＋左键三击从行首选取，Ctrl+Alt＋左键三击从点击位置开始。应用程序接管鼠标时，再加 Shift。
- kitty 的 `Ctrl+Shift`＋右键可显示被点击的命令输出。标签栏支持单击切换、双击改名、中键关标签页。双击空白或点 `+` 新建。 [kitty 鼠标与标签页操作](https://sw.kovidgoyal.net/kitty/overview/)
- **工作区**在 WezTerm 是 mux workspace，在 kitty 是当前进程内的原生 session。kitty 标签栏随 session 筛选。另开独立 kitty 进程时，各自管理工作区。kitty 的名称最多 32 字且不可包含斜线。
- **Rime** 的徽章和四种光标色一致。kitty 直接更新光标色。niri 下使用 Fcitx 5 状态、Rime 状态文件和系统 Caps Lock 指示灯。
- **Agent** 状态点、未读数及通知由定时扫描更新。kitty 以实际取得焦点的窗格判定已读和抑制通知。状态存于 `~/.local/state/kitty-herd/`（或 XDG_STATE_HOME 下），每个进程各有 `current.<pid>.json`，历史为 `transitions.jsonl`。
- **字体**沿用 Maple Mono NF CN 和斜体文楷。kitty 通过 Fontconfig 补缺字，WezTerm 使用配置中的回退顺序。

## 文件与部署

[kitty.conf](kitty.conf) 是入口。此目录由 dotfiles 的 `kitty/.config/kitty/` 管理，以符号链接部署到 `~/.config/kitty/`。核对实际键位可用 kitty 命令面板和 `wezterm show-keys`。
