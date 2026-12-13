# VS Code

## CSV 原文阅读

在仓库根目录运行 `./install.sh vscode`。需要 `code`、`uv` 和本机 Python。离线安装，同版本跳过，保留较新版本。

支持 CSV、TSV、TAB，每页 500 条记录。沿用官方同步的 `"*.csv": "localCsv.source"` 关联，也可用“重新打开方式”选择“CSV 原文阅读”。

修改[源码](extensions/csv-source-reader/)后，递增 [package.json](extensions/csv-source-reader/package.json) 的 `version` 并重新安装。给 Yoga 打包用 `./install.sh vscode --package ~/Downloads/csv-source-reader.vsix`，目标文件须不存在。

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
