# WezTerm 工作区

`WS 1/3: default` 表示当前在 3 个工作区中的第 1 个。`default` 排在最前，其余按名称排序。Linux 在右下角显示，Windows 在右上角显示，且仅有 `default` 时隐藏工作区信息。

普通模式下按 `Ctrl+Shift+O` 打开底部选择器。`*` 标记当前工作区。标签页或窗格多于一个时，`2t` 表示两个标签页，`3p` 表示三个窗格。

- 输入前缀过滤，区分大小写。[Linux 选择器](ws-picker.lua)用 LuaJIT，最多接收 32 个可打印 ASCII 字符。[Windows 选择器](ws-picker.ps1)用 PowerShell 7，支持中文。粘贴 `项目-ab` 时，Linux 留下 `-ab`，Windows 保留全名。
- `↑`／`↓` 或 `Ctrl+P`／`Ctrl+N` 选择，`Tab` 补全共同前缀，`Esc` 取消。
- `Enter` 优先切到完全同名的工作区，否则切到选中项。只有输入非空且无匹配时才新建并切换。
- 要移除工作区，切入后手动关闭其中所有标签页。

[状态栏与切换](workspace.lua)
