# Fcitx 5 与 Rime（徐码·L）

徐码方案、主词典、扩展拼音词典与 Lua 脚本来自 [codelllc09/rime-xuma-L](https://github.com/codelllc09/rime-xuma-L)。dotfiles 补上 Fcitx 5 的快捷键、输入法顺序、Catppuccin Mocha Lavender 主题，以及两份 Rime 个人配置文件。[`default.custom.yaml`](.local/share/fcitx5/rime/default.custom.yaml) 启用徐码和朙月拼音，配置切换键，并将每页候选字数设为 7。[`luna_pinyin.custom.yaml`](.local/share/fcitx5/rime/luna_pinyin.custom.yaml) 启用扩展词典。

## 新机部署

1. 安装 Git、Fcitx 5、fcitx5-rime、librime-lua，以及 Rime 的朙月拼音（`luna_pinyin`）与五笔画（`stroke`）方案。
2. 在 dotfiles 仓库根目录运行 `./install.sh fcitx5`。首次部署会从上述 GitHub 仓库下载徐码到 `~/.config/rime`，并将 Fcitx 5 的数据目录 `~/.local/share/fcitx5/rime` 链接到同一目录。已有徐码时会沿用原目录，只补齐缺失的文件。如果同名文件的内容不同，脚本会列出路径。自定义 XDG 路径时，这两处分别随 `XDG_CONFIG_HOME` 和 `XDG_DATA_HOME` 调整。
3. 启动 Fcitx 5，从“中州韵”菜单重新部署。切换到“徐碼·L”，在编辑器中输入 `/menu`，出现徐码设置菜单即可确认方案与 Lua 已加载。

## 迁移旧机词库

旧机若有未提交的主词典修改或学习词频，请在新机首次部署前还原。先退出旧机的 Fcitx 5，用下列命令找出要备份的实际目录：

```bash
realpath -- "${XDG_DATA_HOME:-$HOME/.local/share}/fcitx5/rime"
```

将该目录的内容恢复到新机的 `~/.config/rime/`，包含隐藏的 `.git/`、本机词典、`*.userdb/` 和 `sync/`。`build/` 会在重新部署时重建。接着按上面的步骤部署。若还原到其他位置，请放在长期保留的可写目录，并在 dotfiles 仓库根目录运行：

```bash
RIME_SOURCE="$HOME/Work/rime-xuma-L" ./install.sh fcitx5
```

将示例路径换成实际目录。Fcitx 5 以后会直接在该处读写词库。

## 更新配置

在图形界面修改设置后，用 `./install.sh fcitx5 capture` 将 Fcitx 5 配置、主题和两份 Rime 补丁保存到 dotfiles。用 `./install.sh fcitx5 apply` 将仓库中的配置应用到本机。徐码方案与主词典在独立仓库更新，更新方案或补丁后再从 Fcitx 5 菜单重新部署。
