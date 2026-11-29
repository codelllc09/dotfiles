# Fcitx 5 與 Rime（徐碼·L）

徐碼方案、主詞典、擴充拼音詞典與 Lua 腳本來自 [codelllc09/rime-xuma-L](https://github.com/codelllc09/rime-xuma-L)。dotfiles 補上 Fcitx 5 的快捷鍵、輸入法順序、Catppuccin Mocha Lavender 主題，以及兩份 Rime 個人設定。[`default.custom.yaml`](.local/share/fcitx5/rime/default.custom.yaml) 選用徐碼與朙月拼音，設定切換鍵和每頁七個候選字。[`luna_pinyin.custom.yaml`](.local/share/fcitx5/rime/luna_pinyin.custom.yaml) 啟用擴充詞典。

## 新機部署

1. 安裝 Git、Fcitx 5、fcitx5-rime、librime-lua，以及 Rime 的朙月拼音（`luna_pinyin`）與五筆畫（`stroke`）方案。
2. 在 dotfiles 倉庫根目錄執行 `./install.sh fcitx5`。首次部署會從上述 GitHub 倉庫下載徐碼到 `~/.config/rime`，並將 Fcitx 5 的資料目錄 `~/.local/share/fcitx5/rime` 連到同一處。已有徐碼時會沿用原目錄，只補齊缺檔。遇到同名異版會列出路徑。自訂 XDG 路徑時，這兩處分別隨 `XDG_CONFIG_HOME` 和 `XDG_DATA_HOME` 調整。
3. 啟動 Fcitx 5，從「中州韻」選單重新部署。切換到徐碼·L，在編輯器輸入 `/menu`，出現徐碼設定選單即可確認方案與 Lua 已載入。

## 連同舊機詞庫遷移

舊機若有未提交的主詞典修改或學習詞頻，請在新機首次部署前還原。先退出舊機的 Fcitx 5，用下列命令找出要備份的實際目錄：

```bash
realpath -- "${XDG_DATA_HOME:-$HOME/.local/share}/fcitx5/rime"
```

將該目錄的內容還原到新機的 `~/.config/rime/`，包含隱藏的 `.git/`、本機詞典、`*.userdb/` 和 `sync/`。`build/` 會在重新部署時重建。接著照上面的步驟部署。若還原到其他位置，請放在長期保留的可寫目錄，並在 dotfiles 倉庫根目錄執行：

```bash
RIME_SOURCE="$HOME/Work/rime-xuma-L" ./install.sh fcitx5
```

將範例路徑換成實際目錄。Fcitx 5 日後會直接在該處讀寫詞庫。

## 日後更新

在介面調整設定後，用 `./install.sh fcitx5 capture` 將上述 Fcitx 5 設定、主題和兩份 Rime 補丁存回 dotfiles。用 `./install.sh fcitx5 apply` 將 dotfiles 版本套用到本機。徐碼方案與主詞典在獨立倉庫更新，更新方案或補丁後再從 Fcitx 5 選單重新部署。
