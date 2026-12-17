# Neovim

Neovim 的编辑、Git 和文档预览都在 [init.lua](.config/nvim/init.lua) 设置。首次启动由内置 `vim.pack` 按[锁定文件](.config/nvim/nvim-pack-lock.json) 下载插件。

## 新机部署

任一桌面模式的 `./install.sh` 都会部署 Neovim。若使用默认 XDG 路径，也可从仓库根目录用 GNU Stow 单独部署，跳过包说明与测试文档：

```bash
stow --no-folding --ignore='^(README\.md|TODOLIST\.md|tests)$' -t "$HOME" nvim
```

## 代码阅读

运行 `nvim '+call cursor(23, 9)' ~/dotfiles/nvim/tests/reading/profile.py`。按 **空格 r** 看菜单，`o` 看调用树，`k` 查中文文档，`m` 添加书签。[试读指南](.config/nvim/reading.help.md) · [阅读进度](TODOLIST.md)

## 文档预览

Markdown 使用 render-markdown，Typst 使用 Markview。在 kitty 中，Snacks 可以在行内显示公式与 Mermaid 图。

| 内容 | 依赖 | 测试文档 |
|---|---|---|
| Typst 公式 | `typst`、ImageMagick、Ghostscript | [typst-hybrid.typ](tests/typst-hybrid.typ) |
| LaTeX 公式 | `pdflatex` 或 `tectonic`、`latex` Tree-sitter 解析器、ImageMagick、Ghostscript | [latex-hybrid.tex](tests/latex-hybrid.tex) |
| Mermaid 图 | `mmdc` | [mermaid-sizing.md](tests/mermaid-sizing.md) |

## 插件操作指南

| 要做什么 | 指南 |
|---|---|
| 找文件、搜索内容、编辑代码 | [Snacks](.config/nvim/snacks.nvim.help.md) · [mini.nvim](.config/nvim/mini.nvim.help.md) |
| 多光标批量编辑 | [vim-visual-multi](.config/nvim/vim-visual-multi.help.md) |
| 打开 Codex、Pi，传入文件或选区 | [Sidekick](.config/nvim/sidekick.nvim.help.md) |
| 查看改动、暂存和提交 | [Gitsigns](.config/nvim/gitsigns.nvim.help.md) · [Neogit](.config/nvim/neogit.help.md) |
| 阅读 Markdown、预览 Typst | [render-markdown](.config/nvim/render-markdown.nvim.help.md) · [Markview](.config/nvim/markview.nvim.help.md) |
| 查看快捷键、折叠代码、看状态栏 | [which-key](.config/nvim/which-key.nvim.help.md) · [Treesitter](.config/nvim/nvim-treesitter.help.md) · [lualine](.config/nvim/lualine.nvim.help.md) |
