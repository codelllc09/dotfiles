# kitty 操作对照

2026-12-23 核对 · Fedora 45 · Niri 26.04 · kitty 0.51.1 · WezTerm nightly `20261221_020340_d3ea91de`。

两边均使用 12 pt Maple Mono NF CN、斜体文楷、底部标签栏和 20,000 行回滚。`TERM` 在 WezTerm 为 `xterm-256color`，在 kitty 为 `xterm-kitty`。表中“—”表示未绑定该动作。

## 通用快捷键

- `Ctrl+Shift+Enter` 向右分割，`Ctrl+Shift+E` 向下分割，`Ctrl+Shift+方向键` 切到对应的相邻窗格。`Ctrl+Shift+W` 确认后关闭当前窗格，`F8` 移到新窗口。
- `Ctrl+Shift+T` 新建标签页，`Ctrl+Shift+N` 新窗口，`Ctrl+Tab`／`Ctrl+Shift+Tab` 切下一页／上一页。
- `Ctrl+Shift+C`／`Ctrl+Shift+V` 复制到剪贴板／从剪贴板粘贴。`Ctrl+Shift+Home`／`Ctrl+Shift+End` 滚动到顶部／底部。
- `Ctrl+Shift+O` 开工作区菜单。方向键选择，`Tab` 补全，`Enter` 切换或创建，`Esc` 取消。
- `Ctrl+Shift+I` 开中文缓冲窗口。保存并离开编辑器后，草稿贴回原窗格，再手动发送。空稿直接关闭，回填失败可重试或复制草稿。

## Pi 多图粘贴

Pi 1.10.0、`pi-img-paste` 0.2.0，在两边的 Pi 全屏界面实测。

- 每次复制一张图片，按 `Ctrl+V` 粘贴。连续三次得到 `[fig1][fig2][fig3]`。缩略图在输入框上方排列，窄窗自动换行。悬停预览，单击放大，`Esc` 返回。离线核对三份附件的顺序和内容均与原图一致。
- 草稿缩略图需要开启图片显示并由 Pi 识别到 Kitty 图形协议。两边都满足。键盘协议独立，WezTerm 使用 `modifyOtherKeys`，kitty 使用 Kitty 键盘协议，`Shift+Enter` 和 `Ctrl+J` 均可换行。
- `Ctrl+Shift+V` 由终端处理。复制多文件得到的 URI 列表与逐张复制图片不同，本次 WezTerm 测试只粘贴了文本。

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

WezTerm 的搜索和复制细节见 `~/.config/wezterm/copy-mode.md`。kitty 使用 `less` 分页，已有选区时 `Ctrl+Shift+/` 会搜索选中的文本。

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
| 普通终端左键拖选文字 | 同时写入鼠标选区和剪贴板，覆盖刚复制的图片 | 只更新鼠标选区，剪贴板原图保留。按 `Ctrl+Shift+C` 才复制文字 |
| 矩形选取 | `Alt`＋左键拖动 | `Ctrl+Alt`＋左键拖动。应用程序接管鼠标时再加 `Shift` |
| 扩大选取 | `Shift`＋左键。矩形扩选再加 `Alt` | 右键或 `Shift`＋左键。应用程序接管鼠标时，用 `Shift`＋右键扩选 |
| 打开链接 | 未形成选区时左键点击 | `Ctrl`＋左键。默认的 `Shift`／`Ctrl+Shift`＋左键也可打开 |
| 拖动窗口 | `Ctrl+Shift` 或 `Super`＋左键拖动 | 窗口由 niri 移动。标签页可在标签栏上拖动重排 |
| 触摸板／滚轮 | 未开启鼠标上报时，普通屏幕按 0.5 倍累积整行，备用屏幕每格发送两次方向键 | 触摸板 0.5 倍，滚轮 2.5 倍，按整行滚动，关闭像素和惯性滚动 |

- kitty 另可用 Alt＋左键三击从行首选取，Ctrl+Alt＋左键三击从点击位置开始。应用程序接管鼠标时，再加 Shift。
- kitty 的 `Ctrl+Shift`＋右键可显示被点击的命令输出。标签栏支持单击切换、双击改名、中键关标签页。双击空白或点 `+` 新建。 [kitty 鼠标与标签页操作](https://sw.kovidgoyal.net/kitty/overview/)
- WezTerm 使用 mux **工作区**，选择器最多接收 32 个可打印 ASCII 字符。kitty 按进程管理 session，标签栏只列当前 session。[名称](terminal_state.py) 最多 32 个可打印字符，可用中文，不能含 `/`。
- **分屏**为一左两右时，kitty 标签栏显示“旧”。WezTerm 当前缺少布局图标，分屏本身正常。
- 两边的 **Rime** 徽章和四种光标色一致。kitty 直接更新光标色，WezTerm 在复制或搜索期间延后变色。

## Agent 提醒

两边按终端画面识别 Pi、Claude 和 Codex 的状态。以下在隔离桌面模拟 Pi 从工作中转为空闲，记录未读数与 `notify-send` 调用。

| Pi 所在位置 | WezTerm | kitty |
|---|---|---|
| 另一窗口的活动窗格 | 0 条未读，无通知请求 | 1 条未读，请求通知 |
| 当前窗口的非活动窗格 | 1 条未读，请求通知 | 1 条未读，请求通知 |

Pi 1.10.0 的扩展选择框会漏报。提示行 `↑↓ navigate` 前有一格空白，两边都要求从第一列匹配。去掉空格后均识别为等待决定。

WezTerm 快照在 `~/.local/state/wezterm-herd/current.json`。[kitty 监视器](agent_monitor.py) 按进程写入 `${XDG_STATE_HOME:-$HOME/.local/state}/kitty-herd/current.<pid>.json`。两边的状态变化都记在各自目录的 `transitions.jsonl`。

## 文件与部署

[kitty.conf](kitty.conf) 是入口。此目录由 dotfiles 的 `kitty/.config/kitty/` 管理，以符号链接部署到 `~/.config/kitty/`。核对实际键位可用 kitty 命令面板和 `wezterm show-keys`。
