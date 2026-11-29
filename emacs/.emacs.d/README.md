# 原生 Emacs IDE 使用说明

此配置针对 Fedora 44 / Emacs 30.2，保留原生 Emacs 操作。
重新启动 Emacs 后生效。init.el 是入口；各项功能分别在 lisp/init-*.el 中实现。

## 配置结构

- `init.el`：软件包来源、可重建工具路径与模块加载顺序。
- `lisp/init-minibuffer.el`：Vertico、Orderless、Marginalia、Consult、Embark、Avy。
- `lisp/init-ime.el`：按命令前缀时，让 Fcitx 5 切回英文直输。
- `lisp/init-editing.el`：一般编辑、Corfu、Cape、snippet、多光标、Markdown、PDF。
- `lisp/init-ui.el`：Header Line、工作区 Tab Bar、字体、主题与图标。
- `lisp/init-project.el`：project.el、Dired、Magit、工作区保存与 IDE 侧边面板。
- `lisp/init-programming.el`：Tree-sitter、Eglot、Flymake、格式化、测试与调试。

每个软件包只有一个主要配置模块；跨模块合作通过 hook 或函数引用完成。

## 已配置的能力

- Vertico / Orderless / Marginalia：命令与文件候选、多关键词匹配、说明。
- Consult / ripgrep：项目搜索、当前文件搜索、buffer 切换与预览。
- Embark：对候选、文件、符号或网址直接运行合适操作。
- Avy：用少量按键跳到画面内任意文本位置。
- YASnippet：Python、C/C++、TypeScript/TSX、Lua、Elisp 代码片段。
- Cape：在 Eglot/语言模式补全之外提供文件名与 buffer 单词候选。
- multiple-cursors：依相同文本或所选行创建多个光标。
- Paredit：可手动启用的 Lisp 括号结构与 S-expression 编辑工具。
- tab-bar / desktop.el：内置工作区标签页，以及退出时保存、启动时恢复会话。
- so-long / VLF：自动降级超长行，并以 1 MB 分块读取大型文件。
- project.el / Dired / Magit：项目、文件管理、Git。
- Eglot / Corfu / Flymake：补全、跳转、引用、重命名、实时诊断。
- Python：Pyright、Ruff 格式化及检查、pytest、REPL、项目 .venv、Dape/debugpy。
- JS / TS / JSX / TSX：Tree-sitter、TypeScript 语言服务器、Prettier。
- JS / TS 调试：Dape + Microsoft js-debug，TS 运行器为 tsx。
- Lua：lua-mode + LuaLS，支持语言分析、补全、跳转与服务器格式化。
- TRAMP：SSH 及现有 Podman/Docker 容器内的文件与进程操作。
- Markdown：官方 markdown-mode 2.8，支持标准 Markdown、GFM、Wiki links、数学语法与 fenced code block 原生高亮。
- EditorConfig、括号配对、行号、快捷键提示、最近文件、位置记忆。

本机代码文件会自动连接已安装的语言服务器。
图形界面的 Eglot buffer 启用自动补全；其他 buffer 使用 TAB / C-M-i 手动补全。
Emacs 30 终端界面保留内置补全，没有 Corfu 浮动菜单。

## 操作速查

M-x = Alt+x；C-x = Ctrl+x。C-x p f 表示先按 Ctrl+x，再依次按 p、f。
C-g 取消当前操作；输入前缀后稍等，Which-key 会显示后续按键。
C-h t 打开内置教程；C-h k 查找按键；C-h f 查找函数。

| 按键 | 操作 |
|---|---|
| C-x C-f / C-x C-s | 打开文件 / 保存 |
| M-x | 运行命令 |
| C-x b | Consult 增强版 buffer 切换（替代同类原生命令） |
| C-x p p / C-x p f | 切换项目 / 项目查找文件 |
| C-c f / C-c s | 项目搜索 / 当前 buffer 搜索 |
| C-c r | 最近文件 |
| M-g i / M-g I | Consult 的当前 buffer / 所有 buffer 符号导航 |
| M-g o | 当前文档大纲 |
| C-. / C-; | 对当前候选选择操作 / 运行默认操作 |
| C-c j | 输入字符后跳到画面内标记的位置 |
| C-> / C-< | 加入下一个 / 上一个相同文本的光标 |
| C-c C-< | 标记全部相同文本 |
| C-S-c C-S-c | 在所选的每一行创建光标 |
| C-" / C-: | 多光标选取时跳过下一个 / 上一个匹配 |
| C-, | 复制当前行；有选区时复制选区 |
| M-x paredit-mode | 在当前 Lisp buffer 开关 Paredit 结构编辑 |
| C-x t 2 / C-x t 0 / C-x t o | 添加 / 关闭 / 切换工作区 tab |
| C-x t B / C-x t F | 在工作区布局历史中后退 / 前进 |
| TAB（输入 snippet key 后） | 展开代码片段 |
| TAB / C-M-i | 缩进后补全 / 直接补全 |
| M-. / M-, / M-? | 定义 / 返回 / 引用 |
| C-c l l | 手动启动 Eglot |
| C-c l r / C-c l a | 重命名 / 代码动作 |
| C-c l f | 格式化当前 buffer |
| C-c l c | Ruff 检查 Python 项目 |
| C-c ! l / C-c ! p | 文件 / 项目诊断 |
| C-c ! n / C-c ! b | 下一个 / 上一个诊断 |
| C-c g | Magit Git 操作 |
| C-c c | 编译、运行或测试命令 |
| C-c p t | pytest 测试当前 Python 文件 |
| C-u C-c p t | pytest 测试整个 Python 项目 |
| C-c t / C-c d | 项目 shell / 文件管理 |
| C-c v | 指定文件并以 VLF 分块打开 |
| F5 | 选择并启动调试配置 |
| F9 | 切换断点 |
| F10 / F11 / Shift+F11 | 单步跳过 / 进入 / 跳出（也可用 C-c D n/i/o） |
| C-c D c / C-c D q | 继续 / 结束调试 |
| C-x 2 / C-x 3 / C-x 1 | 上下分割 / 左右分割 / 保留当前窗口 |

先打开 Git 项目内的文件，再使用项目操作。
C-c p 与 C-x p 都是项目前缀。
JS/TS 项目可用 C-c c 运行 npm test、npm run build 等项目命令。
编译窗口可点击错误；C-x 加反引号键跳到下一个错误。

## Python 工作流

1. 打开 Git 项目内的 .py 文件，Eglot 自动启动。
2. 有项目根目录的 .venv/bin/python 时，Pyright、REPL、测试、调试目标会使用它。
3. 没有 .venv 时，本机使用 Emacs 专用 Python 工具环境。
4. 其他环境（例如 Conda）可用 M-x lcw-select-python 选取 Python 可执行文件，
   然后 M-x eglot-reconnect；选择目前限于该 buffer。
5. 在测试文件按 C-c p t，或加 C-u 运行整个项目；在项目环境安装 pytest 及项目依赖包。
6. M-x run-python 开 REPL；Python 模式的 C-c C-c 可发送整个 buffer。
7. F9 设断点，F5 选 debugpy 运行当前文件。传入参数可输入：
   debugpy :args ["--name" "value"]
8. 模块调试可选 debugpy-module :module "package.module"。
   pytest 调试可选 debugpy-module :module "pytest" :args ["-q" "tests/test_example.py"]。

创建新环境的例子（在你的项目目录运行）：

    python3 -m venv .venv
    .venv/bin/python -m pip install pytest

再根据项目的 pyproject.toml 或 requirements.txt 安装依赖包。
本机 debugpy 装在工具环境中，调试目标可使用未安装 debugpy 的 .venv。
格式化为手动触发，Ruff 读取项目设置；不会在保存时批量整理文件。

## JS / TS / Lua

JS 按 F5 选 js-debug-node；TS 选 js-debug-tsx。
浏览器程序有 js-debug-chrome 配置，需要本机 Chromium/Chrome 与实际开发服务器；
本次只验证 Node/TS 运行，尚未验证浏览器调试。React 项目仍需安装自己的依赖包。

语言服务器优先使用项目中兼容的 TypeScript，找不到时使用专用工具目录中的 TypeScript 6。
TypeScript 7 已改变工具布局，不能直接当作目前 tsserver 客户端的备用；
因此工具目录固定在兼容的 6.x，未修改任何项目的 TypeScript 版本。
项目使用 TS7 时，这个备用分析器不等同 TS7 编译器，需根据项目另行评估。

Lua 的语言服务已配置；Lua 运行器与断点调试尚未配置。
Lua 调试需根据实际运行环境选择，例如独立 Lua、LuaJIT、Neovim 或游戏引擎。

## SSH 与容器

C-x C-f 后输入下列示例路径，将主机、容器与路径换成实际值：

    /ssh:user@host:/home/user/project/
    /podman:container-name:/workspace/project/
    /docker:container-name:/workspace/project/

容器需已运行。本机已有 Podman；没有安装 Docker。
打开远程源文件后，用 C-c l l 启动该环境的语言服务器。
语言服务器、ruff/prettier、git、Python 与项目依赖必须安装在远程或容器内；
本机工具不会自动复制过去。搜索需要远程有 rg。

远程 Python 调试使用该环境的 Python，需在其中安装 debugpy。
目前 debugpy 通过标准输入输出连接，无需额外开放 TCP 端口。
JS 远程调试还需要远程 adapter 路径与项目配置，尚未按特定主机配置。
这是 TRAMP 工作流；VS Code 的 devcontainer.json、launch.json 不会自动导入。

尚未提供 SSH 目标，本机也没有运行中的 Podman 容器，因此这两部分尚未实际连接验证。

## 维护

- 软件包来源：GNU ELPA 与 NonGNU ELPA。平时启动不下载或更新软件包。
- 缺少软件包时：M-x lcw-install-ide-packages，然后重新启动。
- 软件包更新：M-x list-packages，自行选择更新。
- Node 工具版本记录：tools/node/package.json 与 package-lock.json。
- Python 工具版本记录：tools/python-requirements.txt。
- LuaLS：3.19.1；js-debug：1.117.0。下载时已校验官方 SHA-256。
- Tree-sitter 语法版本列在 lisp/init-programming.el。缺少语法时运行 M-x treesit-install-language-grammar。
- Node 优先使用本机 pi-node 维护的稳定入口 ~/.local/share/pi-node/current/bin；
  pi-node 更新版本时只需更新 current 符号链接，无需修改 init.el。若未安装
  pi-node，请确保图形界面启动的 Emacs 能从 PATH 找到 Node。语言工具存放在
  ~/.emacs.d/tools/。
- Customize 设置放在 custom.el；备份与自动保存位于 backups/、auto-saves/。
- 启动出错用 emacs --debug-init；emacs -Q 可跳过配置。移开 init.el 即可禁用配置。

参考文档：[Eglot](https://www.gnu.org/software/emacs/manual/html_node/eglot/)、
[Dape](https://github.com/svaante/dape)、
[TRAMP](https://www.gnu.org/software/tramp/)。


## 本次验证（2026-09-04）

已通过 Emacs 批处理模式验证：
- 配置加载、括号语法、Python/JS/TS/TSX Tree-sitter 模式。
- Python/TS/JS/Lua 的 Eglot 连接与文档符号。
- Python、TS 的故意类型错误能出现在 Flymake。
- Python Ruff、JS/TS Prettier 格式化。
- Dape 的 Python、JS、TS 启动并停在程序入口。
- Python 调试目标正确选用项目 .venv，adapter 使用独立工具环境。
- pytest 示例测试运行成功；Magit 加载成功。

已实测 Wayland 图形界面的 GitHub Dark、Maple Mono NF CN 与深色 GTK 菜单。
未实测真实项目依赖包、SSH/容器连接及浏览器调试。

## 本次验证（2026-09-05 主题与图标）

已通过 Emacs 批处理模式与 Wayland 图形 frame 实测：
- catppuccin、doom-one、doom-dracula、modus-vivendi(-tinted)、nord、
  gruvbox(-dark-hard)、solarized-dark、doom-tokyo-night、doom-nord、
  doom-gruvbox、doom-solarized-dark、github-dark 逐一加载，
  真实 frame 下 default face 的背景/前景色均与各主题官方色板一致。
- nerd-icons 系列：corfu-margin-formatters 含 nerd-icons-corfu-formatter、
  nerd-icons-completion-mode 启用、dired 图标 hook 挂载，
  nerd-icons 字族解析为 Maple Mono NF CN。
- 周边排查：图形界面中 char-displayable-p 带 frame 参数查找私有区码位会挂起，
  属 Emacs/GTK 层面 quirk，与本配置无关（配置未使用此调用）。

## 软件包选择原则

优先使用 Emacs 内置功能；外部软件包以广泛采用、持续维护、文档完整为准。
目前直接安装并使用的软件包为 Vertico、Orderless、Marginalia、Consult、
Embark、Embark Consult、Avy、Corfu、Cape、YASnippet、multiple-cursors、
Paredit、VLF、Magit、Dape、lua-mode、pdf-tools、autothemer。必要依赖由包管理器处理。
主题与图标（doom-themes、catppuccin-theme、nord-theme、gruvbox-theme、
solarized-theme、nerd-icons 系列）由 MELPA 安装；package-archives 已
加入 MELPA，但仍只在 M-x lcw-install-ide-packages 时显式刷新与下载。
先前试装但未使用的 reformatter 已移除。
C/C++ 使用 GNU/LLVM 工具链；Elisp 使用内置分析工具与 Paredit 结构编辑。

## C / C++（2026-09-04 补充）

已加入 c-ts-mode / c++-ts-mode、clangd 自动连接设置及 Dape/GDB 入口。
2026-09-05 已安装并验证 GCC/G++ 16.2.1、GDB 17.1、clangd/clang-format
22.1.8、CMake 4.3.0 和 Ninja 1.13.2。这些软件包均来自 Fedora 官方软件源。
clang-tools-extra 提供 clangd；C/C++ 格式化由 clangd 完成。
重新启动 Emacs，打开 .c / .cpp 文件，便会自动启动语言服务。
C-c l f 格式化，M-. 跳转定义，M-? 查引用，C-c l r 重命名。

CMake 项目建议生成编译数据库，让 clangd 取得正确的头文件路径、
宏与编译选项。在项目根目录运行：

    cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Debug -DCMAKE_EXPORT_COMPILE_COMMANDS=ON
    cmake --build build

若根目录没有 compile_commands.json，可链接到 build 里的版本：

    ln -s build/compile_commands.json compile_commands.json

C-c c 也能运行 cmake --build build，或 ctest --test-dir build --output-on-failure。
既有 Makefile / Meson 项目继续使用自身的构建方式，clangd 同样读取 compile_commands.json。
单个文件可用 gcc 或 g++，调试时加 -g3 -O0：

    gcc -g3 -O0 -Wall -Wextra main.c -o app
    g++ -std=c++20 -g3 -O0 -Wall -Wextra main.cpp -o app

F9 设断点，F5 输入 gdb :program "app"；CMake 项目把 app 改成真正的可执行文件，
例如 gdb :program "build/my-app"。C-c D n/i/o 单步操作，C-c D c 继续。
修改程序后先重新编译再调试。项目使用 C++23 或其他版本时，根据构建设置调整。

本次已验证 C/C++ Tree-sitter 模式；临时 CMake C++20 项目可由 Ninja/G++
编译并运行。clangd 能读取 compile_commands.json、列出文档符号、
格式化代码并把故意的 std::string → int 错误交给 Flymake。
Dape 经 GDB DAP 启动并停在 main.cpp 的 main 函数。
原配置备份位于 backups/before-c-cpp-*。

## Markdown 编辑

Emacs 使用官方 markdown-mode 2.8；所有 .md 和 .markdown 文件使用其 gfm-mode
扩展模式，并启用 fenced code block 原生语言高亮、Obsidian 式 [[Wiki Links]]、
`==文字高亮==` 与数学语法识别。`==...==` 是 Obsidian、Typora 等软件支持的
扩展语法，不属于 CommonMark 或 GFM。GFM pipe table 会在同一个编辑 buffer 中显示成 Unicode
框线表格；光标进入表格时自动还原 Markdown 原文，离开后立即重新渲染，显示
过程不会修改文件内容。C-c C-x t 可暂时开关表格预览。Wiki links 只做语法
显示，不递归扫描大型项目或接管 vault。C-c C-h 显示该模式完整键位。

此配置只负责 Markdown 编辑，不接管 Obsidian vault、反向链接、每日笔记、
Excalidraw、Canvas 或同步。没有安装 obsidian.el。HTML 预览与导出需要
Pandoc、cmark 等外部渲染器，本机目前未安装，因此没有配置完整 HTML 预览；
上述表格预览完全由 Emacs 显示层完成，不依赖外部程序。

该软件包来自官方仓库 https://github.com/jrblevin/markdown-mode 的
v2.8（commit f5d520b3ee7722dd2231ab586ba51d8eb166e49b），保存在
vendor/markdown-mode，不使用 MELPA 每日快照。

Emacs 自带 Org mode；以后在 Emacs 中创建笔记时优先从原生 Org 开始。
目前尚未设置 Org 笔记目录、capture template、Agenda 或 Org-roam，
避免在确认工作流前创建第二套数据结构。

## Emacs Lisp（Elisp）

Emacs 自带的是 Emacs Lisp，与 Common Lisp、Scheme 不同。
.el 文件会进入 emacs-lisp-mode；已有内置补全、文档、Flymake 和 Edebug。
Corfu 显示手动补全候选，不需要额外语言服务器。

| 操作 | 功能 |
|---|---|
| C-x C-e | 求值光标前的表达式 |
| C-M-x | 求值当前函数定义 |
| C-u C-M-x | 对当前函数加入 Edebug 调试信息 |
| M-x ielm | 打开 Elisp REPL |
| C-h f / C-h v | 查函数 / 变量文档 |
| M-. / M-, | 定义跳转 / 返回 |
| C-c l f | 缩进整个 buffer |
| M-x ert | 运行已定义的 ERT 测试 |

先用 C-u C-M-x 对函数加入 Edebug 调试信息，再调用该函数就会进入调试；
在 Edebug 中用 SPC 单步、b 设置断点、g 继续。
Elisp 使用这套内置调试流程，F5 的 Dape 入口用于外部程序。

本次已验证 Elisp 求值、缩进与 Edebug 调试信息创建。

## 字体、主题与 PDF

图形界面的 default 与 fixed-pitch 字体明确使用系统已安装的
Maple Mono NF CN，保留原有字号。重启 Emacs 生效。
终端版 emacs -nw 的字体由终端程序控制；中文也优先使用 Maple Mono NF CN；未涵盖字符由系统 fallback 显示。
可用 M-x describe-face RET default 查看文本字体，
或 M-x describe-char 查看光标所在字符实际使用的字体。
已启用 GitHub Dark（github-dark），重启 Emacs 生效；M-x customize-themes 可以预览已安装的主题。
挑选入口：https://emacsthemes.com/ 、https://github.com/doomemacs/themes 、
https://protesilaos.com/emacs/ef-themes-pictures 。

### 主题阵容（2026-09-05 更新）

已从 MELPA 安装五套热门暗色主题，加上内置 modus-vivendi 与原本的
github-dark，供并排试用：

| 主题 | 加载名 | 风格 | 默认背景 |
| --- | --- | --- | --- |
| Catppuccin（默认，mocha flavor） | catppuccin | 柔和粉彩 | #1e1e2e |
| Doom One / Dracula | doom-one / doom-dracula | 饱满现代，Doom 生态 | #282c34 / #282a36 |
| Modus Vivendi（Emacs 28+ 内置） | modus-vivendi | WCAG AAA 护眼 | #000000 |
| Nord | nord | 北欧冷色低对比 | #2E3440 |
| Gruvbox Dark | gruvbox（-dark-hard/-medium/-soft） | 复古暖色 | #282828 |
| Solarized Dark | solarized-dark | 老牌色彩科学 | #002b36 |
| GitHub Dark（原配置） | github-dark | 原本默认 | #0d1117 |

doom-themes 附带全部 100+ 变体（doom-tokyo-night、doom-nord、
doom-gruvbox、doom-solarized-dark 等一并可用）。catppuccin flavor 可改
latte / frappe / macchiato / mocha（lisp/init-ui.el 的 catppuccin-flavor）。
试用方式：C-c T（consult-theme）实时预览循环切换；M-x lcw-load-theme
直接加载；开机默认主题改 lisp/init-ui.el 的 lcw-default-theme 变量。

### 图标（2026-09-05 更新）

选用 nerd-icons 而非 all-the-icons：nerd-icons 直接读 Nerd Fonts v3 码位，
已安装的 Maple Mono NF CN 即可渲染，无需另装字体；all-the-icons 绑定
旧码位并自带字体下载，在 Nerd Fonts v3 下会错位，且维护已停滞。
已启用：nerd-icons-dired（Dired 文件图标）、nerd-icons-corfu（补全菜单
图标）、nerd-icons-completion（Marginalia 注解图标）。
M-x nerd-icons-test-icons 可预览全部字形。

已从 NonGNU ELPA 安装 pdf-tools 1.3.0（及必要依赖 tablist）。
2026-09-05 已用软件包自带的 autobuild 编译 epdfinfo，并明确跳过系统
软件包安装。Fedora 44 以 zlib-ng-compat-devel 提供 zlib 开发接口，
所以 rpm -q zlib-devel 显示未安装并不表示缺少功能。

PDF 打开时才加载，默认适合窗口宽度。本次以软件包内附的六页 PDF
验证后端检查、打开文件、页数、文本抽取和 640×828 PNG 页面渲染；
后端同时报告支持区分大小写搜索、文本批注与标记批注。
配置使用 pdf-loader-install 的 skip-dependencies 参数，Emacs 不会自行
调用系统包管理器。以后更新 pdf-tools 若移除 epdfinfo，首次打开
PDF 时同意重新构建即可。

PDF 常用操作：n / p 翻页，+ / - 缩放，C-s 搜索，
o 目录，M-g g 跳页，C-h m 查看完整操作。
PDF 原有的文本字体与版面不受 Emacs 等宽字体设置影响。

GitHub Dark 来源：https://github.com/ladroid/github-emacs-theme ，固定版本 80ee910537777781cc52511bd1a35c2413d3abd7。
主题原文件及授权保存在 themes/github-dark/；必要依赖 autothemer 与 dash 由 ELPA 管理。

外层 GTK 界面：只在 ~/.local/share/applications/emacs.desktop 覆盖一行：
Exec=/usr/bin/env GTK_THEME=Adwaita:dark /usr/bin/emacs %F
从桌面 Emacs 图标打开时，GTK 菜单及标题栏使用深色 Adwaita。
编辑区主题由 lisp/init-ui.el 的 lcw-default-theme 决定（目前 catppuccin）；GNOME 全局主题未修改。
终端若也要同样 GTK 配色，使用：
GTK_THEME=Adwaita:dark emacs
已在 Wayland 测试窗口截取并确认菜单、标题栏为深色。

已撤除先前的 ~/.local/bin/emacs 同名包装脚本：
它会干扰 Fedora Emacs 寻找原生编译文件。无效的 early-init GTK 设置
与多余的邮件快捷方式覆盖也已撤除，备份保存在 backups/simplify-gtk-*。
诊断用 GTK 截取模块只存在 /tmp，未加入任何日常启动配置。

## 快速操作与代码片段（2026-09-05）

- C-. 在当前文件、搜索结果或 minibuffer 候选上打开 Embark 操作菜单；
  例如复制、打开、重命名或删除，实际动作依候选类型显示。
- C-; 直接运行该候选的默认 Embark 操作；C-h B 查看可用绑定。
- C-c j 输入一段文本，画面上每个匹配位置会出现短标签；输入标签即跳转。
- 代码 buffer 已启用 YASnippet。输入下列 key 再按 TAB 展开：
  Python / C / C++ 的 main、TypeScript / Lua 的 fn、TSX 的 fc、
  Emacs Lisp 的 defun。
- M-x yas-new-snippet 创建个人片段；片段存放在 ~/.emacs.d/snippets/。
  没有安装第三方 snippet 大合集，以免带入大量用不到或过时的模板。

Embark、Avy、YASnippet 均来自 GNU ELPA；Embark Consult 也是 GNU ELPA，
只负责让 Embark 结果使用 Consult 预览。本次没有启用自动格式化，也没有添加保存时触发的操作。

## 工具链完成验证（2026-09-05）

验证使用 /tmp/lcw-emacs-cpp-check，没有修改任何用户项目。
测试涵盖 CMake 配置、Ninja 构建、G++ 运行、compile_commands.json、
c++-ts-mode、clangd 文档符号与格式化、Flymake 类型诊断，以及
Dape/GDB 停在 main。PDF 测试使用 pdf-tools 软件包自带的 test.pdf。
以上测试均成功；CMake 示例没有定义 CTest 测试用例，因此 ctest
正确报告 No tests were found，这不属于工具失败。

尚未具备具体目标的项目仍是 SSH 主机、运行中的容器、浏览器前端项目
和实际 Lua runtime；收到目标或项目后才能做端到端连接验证。

## 工作区、会话与备用补全（2026-09-05）

- Emacs 内置 tab-bar 已启用。每个 tab 保存自己的窗口布局，可把不同项目
  放在不同 tab；它们共享同一组 buffer。
- C-x t 2 新建、C-x t 0 关闭、C-x t o 切换；C-x t r 重命名。
  C-x t B / C-x t F 返回或前进该 tab 的窗口布局历史。
- 内置 desktop-save-mode 会在正常退出时把交互会话保存到
  ~/.emacs.d/state/desktop/session，下次启动先恢复五个 buffer，
  其余延迟恢复。不恢复旧 frame 几何尺寸。
- Cape 只作为备用 CAPF：语言服务器仍优先，没有合适语言候选时才提供
  文件名或其他 buffer 里出现过的单词。它不启动索引进程。
- multiple-cursors 使用上表快捷键。完成后按 RET 或 C-g 退出；
  多光标中要插入换行使用 C-j。它可能首次询问未知命令应只运行一次
  还是对所有光标运行，答案记在 state/multiple-cursors-lists.el。
- multiple-cursors 1.5.0 来自 NonGNU ELPA，约 2.5k stars。它在 Emacs 30
  编译时仍使用部分已弃用的 defadvice，会出现警告但本次功能测试通过；
  上游维护者说仍维护自身日用场景，但不再全面处理外部 issue。
- Cape 2.9 来自 GNU ELPA，由 Vertico/Consult 作者维护。


## Tsoding 配置中采用的编辑改进（2026-09-05）

- Paredit 26 来自 NonGNU ELPA。为保留原生 Lisp 键位，现在不再自动启用；
  需要时运行 M-x paredit-mode。启用后用 C-h m 查看完整按键，C-g 取消操作。
- Paredit 启用时，C-) 把右侧下一个 S-expression 收入当前列表（slurp），
  C-} 把最后一项移出列表（barf），M-( 包住下一个 expression，M-s 移除外层括号。
- multiple-cursors 增加 C-" 和 C-:，可跳过不想创建光标的匹配。
- C-, 使用 Emacs 30 内置 duplicate-dwim，依有无选区复制区域或当前行。
- 两个 Dired 窗口并排时，复制或改名默认以另一个 Dired 目录为目标；
  文件列表使用 -alh，兼顾 Fedora 与 TRAMP 远程主机的可移植性。
- compilation-mode 已加入 Emacs 内置 ANSI filter，编译器、测试与 npm
  脚本的终端色码会转成 Emacs 色彩。
- Paredit 26 在 Emacs 30 编译时会提示部分 API 已弃用，但安装与结构操作
  测试均成功。其他四项也已完成隔离功能测试。


## 大文件保护（2026-09-05）

此配置保留并明确设置 Emacs 的 10 MB 大文件阈值，并启用两层保护：

1. 内置 global-so-long-mode 检测极端长行。它适合 minified JS/JSON、
   生成文件和单行日志；触发后暂时使用 so-long-mode，禁用容易卡顿的
   major/minor mode 功能。C-c C-c 可尝试恢复原 major mode。
2. VLF 1.7.2 来自 GNU ELPA。超过 10 MB 时提示普通打开（o）、
   VLF 分块打开（v）或取消（a）；也可随时按 C-c v 选择文件。
   VLF 初始只加载 1 MB，C-c C-v n / p 切换下一块 / 上一块，
   C-c C-v s 搜索整个文件，C-c C-v o 创建 occur 索引。

普通代码仍使用 Tree-sitter、Eglot 和完整 IDE 功能。只有命中超长行，
或用户选择 VLF 时才降级。10 MB 以上若仍选 o，Emacs 会照常加载整个文件，
因此对大小未知的日志文件、JSON、CSV 或生成文件应优先选 v。

VLF 是长期使用的 GNU ELPA 软件包，但 1.7.2 在 Emacs 30 编译时仍会提示
部分 defadvice 旧 API；分块加载和大文件提示集成已在 Emacs 30.2 实测。
测试结果：含 20,015 个字符的单行 JSON 成功触发 so-long；5,460,000 bytes
测试文件只加载 1,000,000 bytes 的 VLF chunk。

## 侧栏面板与文件浏览

文件浏览走 Dirvish：C-x d 以全屏多面板（父目录、文件列表、实时预览）
打开当前目录，C-u C-x d 先提示目录；h/j/k/l 导航、. 切换隐藏文件、
TAB 展开子树、M-f/M-b 翻历史、? 打开功能面板。C-x C-f 保持 minibuffer
补全不变。左侧 Dired 面板与 dired-subtree 已于 2026-10 退役（代码以
注释保留）；需要树状侧栏时用 dirvish-side（C-x w f，自动跟随当前文件）。

| 按键 | 操作 |
|---|---|
| C-x d | 全屏 Dirvish（C-u 先提示目录） |
| C-x w f | 左侧 Dirvish 文件树（dirvish-side，自动跟随当前文件） |
| C-x w t | 单独显示／收起下方项目 Ghostel 终端 |
| C-x w a | 显示／收起当前选定的 agent |
| C-x w A | 从已安装的 Codex、Pi、Copilot CLI 中选择 agent |
| C-x w s | Emacs 原生命令：暂时隐藏／恢复全部侧窗 |
| C-x o | 在可见窗口之间循环 |

各项目有独立的 Ghostel buffer，切换或收起侧窗会保留进程。
首次安装软件包后可用 M-x ghostel-download-module 安装原生模块。

目前检测到 Codex 与 Pi；默认 agent 是 Codex。C-x w A 切换到 Pi 时，
Codex 进程会留在自己的隐藏 buffer，下次切回可继续原会话，反之亦然。
配置也识别官方 GitHub Copilot CLI 的 copilot 命令；安装完成后会自动
出现在菜单。这些终端 agent 与 Codex 桌面应用中的当前对话不是同一会话。
