# VS Code

## 界面补丁

从 Yoga 迁移至 Fedora 的 VS Code 1.148.0。主界面优先用 Maple Mono NF CN，内置 Markdown 可视化编辑器跟随编辑器字体，显示源码行号并支持 `==高亮==`。

退出 VS Code，在仓库根目录应用后重新打开。

```bash
sudo /usr/bin/node vscode/style.mjs apply
```

- 只读检查用 `/usr/bin/node vscode/style.mjs check`。
- 退出后回滚用 `sudo /usr/bin/node vscode/style.mjs restore`。

应用会修改 `/usr/share/code` 下的三个文件，影响所有用户。原件在同目录保存为 `*.yoga-original`，回滚后删除。VS Code 可能提示安装损坏，补丁保留官方校验。

升级前先回滚。脚本按 SHA-256 匹配原件，版本不符时停止，需重新适配。
