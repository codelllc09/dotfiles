#!/usr/bin/env bash
# 按 package.toml 安装插件，保留 office.yazi 41ebef8 在 Yazi 26.9.1 上的兼容改动。
set -euo pipefail

config=${YAZI_CONFIG_HOME:-${XDG_CONFIG_HOME:-$HOME/.config}/yazi}
office=$config/plugins/office.yazi/main.lua
upstream=901b94e8ba8508fa233b85df01a9762c73d9a65a48833129caf03faf347e75af
patched=263a82f20f070c2a6075b062e6111765ad44cd59ce1d37c7de944f5f773c80da

matches_office() {
  [[ -f $office && ! -L $office && $(sha256sum < "$office") == "$1 "* ]]
}

patch_office() {
  if matches_office "$upstream"; then
    sed -i 's/ya\.preview_widgets(job, {})/ya.preview_widget(job, {})/' "$office"
  fi
}

if [[ ! -f $config/package.toml ]]; then
  echo "未找到 $config/package.toml，请先部署 Yazi 配置。" >&2
  exit 1
fi

# ya 会拒绝覆盖已修改的插件。仅临时撤回已知改动，安装失败时也恢复。
trap patch_office EXIT
if matches_office "$patched"; then
  sed -i 's/ya\.preview_widget(job, {})/ya.preview_widgets(job, {})/' "$office"
elif [[ -e $office || -L $office ]] && ! matches_office "$upstream"; then
  echo "已保留 $office，请检查版本或本地改动。" >&2
  exit 1
fi

ya pkg install
patch_office
trap - EXIT
if ! matches_office "$patched"; then
  echo "office.yazi 与预期版本不符，请检查兼容补丁。" >&2
  exit 1
fi
