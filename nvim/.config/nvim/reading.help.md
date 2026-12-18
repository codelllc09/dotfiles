# 代码阅读

普通模式按 **空格 r** 看菜单。下文的 `ro` 表示依次按空格、`r`、`o`。其他以 `r` 开头的键同理。

想从库函数追到实现，直接看[标准库源码](#标准库源码)。查快捷键看[导航](#导航)和[中文辅助](#中文辅助)。

## 四种语言试读

任选一条，光标会落在 `return total` 的 `total` 上。

```bash
nvim '+call cursor(11,10)' ~/dotfiles/nvim/tests/reading/flow.ts
nvim '+call cursor(16,10)' ~/dotfiles/nvim/tests/reading/flow.lua
nvim '+call cursor(11,12)' ~/dotfiles/nvim/tests/reading/flow.c
nvim '+call cursor(11,12)' ~/dotfiles/nvim/tests/reading/flow.py
```

1. `ru` 看来源。沿 `total = total + 5` 回溯折扣，`Ctrl+l` 展开，`Ctrl+h` 收起。`Tab` 从选中位置反查，`Esc` 退出。
2. `rd` 看返回值流向 `amount`。`Enter` 进入，`Ctrl+o` 返回。
3. `rn` 显示参数名和推断类型，再按关闭。`[R` 跳到写入，`]r` 跳到同一行的读取。`rf` 看 `checkout` 内的四处引用。
4. 在调用的函数名上按 `rp`。移到另一个函数名，停留约 340 毫秒看右侧文档。再按 `rp` 关闭。

## 真实项目

[Primes](https://github.com/PlummersSoftwareLLC/Primes/tree/0bb2acaa5006a083af045c3f6462774bbd73387d) 本机试读点。前三条按 `ru`，最后一条按 `rf`。

```bash
nvim '+call cursor(282,13)' ~/Work/Primes/PrimeLua/solution_3/prog.lua
nvim '+call cursor(144,40)' ~/Work/Primes/tools/src/commands/benchmark.ts
nvim '+call cursor(72,26)' ~/Work/Primes/PrimePython/solution_1/PrimePY.py
nvim '+call cursor(496,12)' ~/Work/Primes/PrimeC/solution_2/sieve_8of30_msubra_extend.c
```

Lua 追到 `l1_sieve.lua:255`，TS 看六个返回分支，Python 区分同一行的五处 `factor`，C 查看 `count` 的读写。clangd 按当前编译条件给出引用，数据流保留条件编译的候选分支。

## 一分钟试读

从任意目录运行（按本机仓库路径）。

```bash
nvim '+call cursor(23, 9)' ~/dotfiles/nvim/tests/reading/profile.py
```

1. 在 `report` 上按 `ro`。输入 `lookup`，按 `Ctrl+l` 展开，再按 `Ctrl+j` 预览 `cache.py` 的 `get_cached`。
2. 在同一个列表输入 `len`，按 `Tab`。第 71 行的两个 `len` 分列在 29、44 列。按两次 `Ctrl+j` 选中后者，回车进入，`Ctrl+o` 回到 `report`。
3. 输入 `84G0f.l` 定位 `statistics.mean`。按 `rk` 看中文文档，`o` 切换原文，`p` 固定到右侧。用 `Ctrl+w l` 进入右窗，按 `q` 关闭。
4. 输入 `31G0fezt` 停在 `entries`。亮蓝底是读，琥珀底加粗是写，淡紫底表示读写未区分。按 `rf`，用 `Tab` 分别看声明、读、写。
5. 输入 `5G`，按 `rt` 翻译注释，`rr` 重译，`rc` 清除。输入 `58Gzt`，顶部显示 `Leaderboard › report` 及可容纳的签名。

## 导航

| 按键 | 操作 |
|---|---|
| `ro` / `ri` | 它调用谁 / 谁调用它。首项显示所查函数的位置，下方列出被调用者或调用者 |
| `rf` | 引用按文件和函数分组计数，`Ctrl+h/l` 收展，`Tab` 切用途，`Ctrl+g` 切项目、测试、外部 |
| `[r` / `]r` | 本文件上一处 / 下一处引用。大写 `[R` / `]R` 只跳写入，支持次数和循环，无需空格 |
| `ru` / `rd` | 查值的来源 / 去向，包含赋值、实参、形参和返回值 |
| `rn` | 按文件开关行内提示。Lua、TS、C 用语言服务原生提示，Python 用 Pyright 的签名和类型。C 示例已声明类型，仅补参数名 |
| `rl` | 开关读写高亮。默认停留 300 毫秒触发，仅使用已连接的语言服务 |
| `rs` / `rw` | 文件大纲 / 输入名称搜索全项目符号，例如 `get_cached` |
| `rh` | 开关当前窗口的顶部函数名，代码窗口默认开启 |
| `rm` / `rb` | 新建、编辑书签 / 浏览项目书签 |
| `rj` | 按文件、函数或附近代码搜索阅读停留点和跳转记录 |

列表用 `Ctrl+j` 向下、`Ctrl+k` 向上，`Ctrl+f` / `Ctrl+b` 滚动预览，回车进入，`Esc` 退出。原生 `Ctrl+o` 后退，`Ctrl+i` 前进。语言服务就绪后，`Ctrl+]` 跳到定义，`Ctrl+t` 返回。

**调用树**　`Ctrl+l` 展开或进入子项，`Ctrl+h` 折叠或退回父项，`Tab` 展开或收起带 × 次数的调用点，`Ctrl+g` 只看项目或恢复全部。搜索后展开会清空搜索，显示完整路径。每个方向记住最近一棵树，修改源码后重新查询。↻ 表示递归。

Python 别名逐层列出赋值和实现，默认选中实现。`Ctrl+j/k` 选择任一行，回车进入。多个候选按类名和位置区分，`Ctrl+l` 展开。别名不计入调用次数，无法确认时保留原始定义。

在 Python 方法调用处，若 Pyright 只返回一个方法，另查最多 8 个定义位置，核对后按实现去重。下游同一个调用点对应多个目标时，列表用「候選」标出各处声明或实现。预览会保留定义前一行的装饰器。

**书签**　输入 `[主线] 参数解析` 指定分组，直接输入名称放入默认组。编辑时清空可删除。删行使多个书签重合时，按 `rm` 先选择要编辑的书签。`rb` 中按 `Tab` 切分组，`Ctrl+↑↓` 调整组内顺序。按 Git 仓库或所在目录存入 `stdpath('state')/reading/`。阅读停留点只在本次会话保留最近 80 处。

未保存时，书签预览跟随缓冲区，写入源文件后才同步已有书签的位置。新增书签会尝试定位到磁盘上的未改动行。若所在行是新增或改写的，或文件、缓冲区任一超过 512 KiB，则记录当前坐标，放弃编辑后可能需要重新定位。

TypeScript 接口和抽象方法签名作为调用树根节点时，保留原声明，并核对语言服务给出的前 8 个实现位置。支持 512 KiB 以内的 .ts、.mts、.cts 方法定义，按类型或对象名区分候选。调用处的实际分派仍需结合上下文判断。

C/C++ 的调用树根节点会用 clangd 的符号 ID 核对实现。clangd 新连接文件后，下一次根查询会在 250 毫秒后复查一次，减少初始索引不全的影响。跨文件实现可能要等语言服务索引到对应源文件后，回到调用处重新打开。只有原型时显示「聲明」。宏调用保留语言服务给出的目标，避免跳到同名宏。

**语义范围**　Python 用 Pyright，Lua、JS/TS、C/C++ 按需启动本机语言服务。调用和读写取决于语言服务，动态调用可能漏报。引用按路径区分测试和项目，按位置匹配声明与读写。最多补查 10 个其他文件，缺少依据的标为「引用」。修改容器内容时，变量本身可能属于读。TS、JS、C 和 C++ 在有解析器时会核对赋值目标。缓冲区超过 512 KiB 时不强制同步解析，语法树未就绪前沿用语言服务的分类。

**数据流**　用 Tree-sitter 静态分析 Python、Lua、TS、C。只读当前文件及项目内可解析的直接依赖链，最多 7 个文件、单文件 200 KiB、合计 512 KiB。支持相邻 Python 导入、Lua 模块、TS 相对具名导入、C 本地头文件和同名实现。循环展开一轮，分支和未解析调用显示候选。动态派发、指针别名和跨项目调用可能漏报。

## 标准库源码

任选一条，光标依次对应 `len`、`string.upper`、`strlen`、`Array.map`。

```bash
nvim '+call cursor(71,29)' ~/dotfiles/nvim/tests/reading/profile.py
nvim '+call cursor(2,24)' ~/dotfiles/nvim/tests/reading/runtime/probe.lua
nvim '+call cursor(4,13)' ~/dotfiles/nvim/tests/reading/runtime/probe.c
nvim '+call cursor(6,22)' ~/dotfiles/nvim/tests/reading/runtime/probe.ts
```

1. 按 **空格 ro**，看标题里的运行时版本和首项的实现文件。回车进入，`Ctrl+o` 回到原调用行。
2. 按 **空格 ri** 查谁调用了它。选中带 `×` 的调用者，按 `Tab` 逐处查看。Python 示例中同一行的两个 `len` 分开显示。
3. 看到「聲明」说明只定位到接口。「調用處」指向实际调用行，目标实现尚未确定。「通用實現」是 glibc 的通用源码，CPU 可能执行专用版本。

### 环境与缓存

每次打开 `ri` 或 `ro` 都重新检测环境。新建 uv 项目环境或切换 Node 版本后，关闭列表再打开，核对标题。项目同名函数优先按语言服务返回的实际位置解析。

| 语言服务 | 如何选择源码 |
|---|---|
| Python · Pyright | 依次查 Pyright 显式配置、已激活环境、项目 `.venv`、PATH。优先查看 `.py`，内置函数按 CPython 完整版本查 C 源码 |
| Lua · LuaLS | Neovim 配置默认用内嵌 LuaJIT。其他项目结合 `.luarc.json[c]` 和 PATH 查实际解释器。用定义、引用和 Tree-sitter 还原调用 |
| C / C++ · clangd | 按本机 Linux glibc 版本、架构和库文件匹配导出符号。识别到交叉编译或自定义 sysroot 时跳过本机索引 |
| TS / JS · TypeScript Language Server | 按 `.nvmrc`、`.node-version`、`.tool-versions` 或 Volta 的数字版本匹配本机 Node，未指定时查 PATH。可追到部分 Node 模块和 V8 的 C++、Torque 实现 |

首次查到需要外部源码的声明时，自动下载对应版本并校验。索引工具需 Python 3.11+ 和 `curl`，glibc 还需 `gpgv`、`nm`。下载或匹配失败时保留声明。

用 `:echo stdpath('cache')` 查看缓存根目录。CPython 索引在 `reading/cpython/`，其余在 `reading/runtime-1/`。同一环境跨会话复用。若提示索引损坏，移走提示中的版本目录，再次查询即可重建。

## 中文辅助

| 按键 | 操作 |
|---|---|
| `rk` | 快速文档。原生 `K` 保留，签名及围栏代码沿用原文 |
| `rp` | 开关右侧跟随文档。只自动查本机语言服务和译文缓存，手动 `rk` 才翻译缺失内容。侧栏内 `f` 锁定或恢复，`o` 切原文，`q` 关闭 |
| `rt` / `rv` | 翻译当前注释或选区 / 本屏完整的英文注释和文档字符串 |
| `re` | 原地解释函数、类或选区，找不到时解释当前行。先看概览，再看编号步骤、注意点和示例。青色突出代码 |
| `rr` | 在已有译注的原文上重做，将原文和上一版交给模型，失败保留旧版 |
| `rc` | 清除本文件译注并停止请求，保留缓存 |

`rt`、`re` 再按一次收起。译注只显示在虚拟行，编辑时清除。`rt`、`rv`、`rk` 按正文哈希共用 `stdpath('cache')/reading/v1/` 下的 JSON，只存译文。解释只留在内存。

Python 注释和文档字符串只需要 Python 解析器，无需额外高亮查询。普通模式识别模块、类和函数开头的单个字符串。长文档可在任意一行按 `rt`，`rv` 只取本屏完整片段。缺少解析器时可先选中文本再按 `rt`。

仅缺少缓存或重做时运行 `pi --print`，默认模型可能联网计费。首次发送需确认，授权限本次会话和项目。禁用工具、项目上下文和会话保存。每次原文最多 20 段、12,000 字节。

## 回归测试

本机使用 Neovim 0.12.6、Snacks `882c996`、Pyright 1.1.414、LuaLS 3.19.1、TypeScript Language Server 6.0.0、clangd 23.1.6。在 `dotfiles/nvim` 下运行，需要四种语言的解析器和语言服务。

三项独立测试（`edge_cases.lua`、`clang_locations.lua`、`typescript_locations.lua`）保留 `-l` 启动时的屏幕尺寸。Neovim 0.12.6 在此模式下直接增大 `columns` 或 `lines` 不会同步扩大网格，分屏重绘可能触发断言。需要测试宽窄变化时，用实际终端缩放或附加 UI 的 `nvim_ui_try_resize`。测试状态放在 Nvim 自有临时目录，退出时自动清理。

```bash
nvim --clean -l tests/reading/check.lua
# 独立边界测试，Snacks 不在默认位置时用 SNACKS_RTP 指向其安装目录
nvim --clean -l tests/reading/edge_cases.lua
# 需要支持 outgoingCalls 和 symbolInfo 的 clangd
nvim --clean -l tests/reading/clang_locations.lua
nvim --clean -l tests/reading/typescript_locations.lua
~/.virtualenvs/main/bin/python -I tests/reading/test_cpython.py
~/.virtualenvs/main/bin/python -I tests/reading/test_runtime.py
# 本机有上述 Primes 版本时可追加
nvim --clean -l tests/reading/primes.lua
for ext in py lua ts c; do
  nvim -n -i NONE --headless "tests/reading/flow.$ext" -c 'luafile tests/reading/integration.lua' -c 'cq!' || break
done
# 首次运行会按需下载对应的源码
for ext in lua c ts; do
  nvim -n -i NONE --headless "tests/reading/runtime/probe.$ext" -c 'luafile tests/reading/runtime.lua' -c 'cq!' || break
done
```
