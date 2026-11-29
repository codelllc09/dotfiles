# GNU Emacs

Emacs 30.2 使用内置 package.el 与 use-package。[init.el](.emacs.d/init.el) 定义软件包列表与加载顺序，每个软件包由一个模块管理。[编辑、工具链与快捷键手册](.emacs.d/README.md)

## 新机部署与检查

安装 Emacs，从仓库根目录运行任一桌面模式的 `./install.sh`。软件包下载、原生编译缓存、Tree-sitter grammar、工具虚拟环境与会话数据保存在本机的 `~/.emacs.d/`。

修改配置后，先检查入口能否加载，再在 Emacs 中运行 `M-x lcw-doctor` 检查软件包、外部工具与 Ghostel 原生模块。

```bash
emacs --batch -Q --load ~/.emacs.d/init.el --eval '(message "init.el loaded")'
```

## 配置文件

| 配置项 | 文件 |
|---|---|
| Minibuffer 补全与搜索、一般编辑、Markdown 与 PDF | [init-minibuffer.el](.emacs.d/lisp/init-minibuffer.el) · [init-editing.el](.emacs.d/lisp/init-editing.el) · [init-docs.el](.emacs.d/lisp/init-docs.el) |
| 主题与字体、项目与会话、启动画面 | [init-ui.el](.emacs.d/lisp/init-ui.el) · [init-project.el](.emacs.d/lisp/init-project.el) · [init-dashboard.el](.emacs.d/lisp/init-dashboard.el) |
| 项目终端、agent 面板、语言工具链 | [init-terminal.el](.emacs.d/lisp/init-terminal.el) · [init-agent.el](.emacs.d/lisp/init-agent.el) · [init-programming.el](.emacs.d/lisp/init-programming.el) |
| YASnippet 模板、Node 与 Python 工具版本 | [snippets/](.emacs.d/snippets/) · [tools/](.emacs.d/tools/) |
