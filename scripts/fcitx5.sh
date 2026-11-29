#!/usr/bin/env bash
# 只同步个人设置。徐码工作副本同时用作 Rime 的可写数据目录。
set -euo pipefail
umask 077
package=$(cd -- "$(dirname -- "$0")/../fcitx5" && pwd -P)
config_home=${XDG_CONFIG_HOME:-$HOME/.config}
data_home=${XDG_DATA_HOME:-$HOME/.local/share}
active=$data_home/fcitx5/rime
canonical=$config_home/rime
mode=${1:-install}
if (( $# == 1 )) && [[ $mode == --help || $mode == -h ]]; then
  echo '用法：./install.sh fcitx5 [install|apply|capture]'
  exit 0
fi
if (( $# > 1 )) || [[ $mode != install && $mode != apply && $mode != capture ]]; then
  echo '用法：./install.sh fcitx5 [install|apply|capture]' >&2
  exit 2
fi

die() { echo "$*" >&2; exit 1; }
has_scheme() { [[ -f "$1/xuma_L.schema.yaml" && -f "$1/xuma_L.dict.yaml" ]]; }
empty_dir() {
  [[ ! -L $1 && -d $1 && -r $1 && -x $1 ]] && [[ -z $(find "$1" -mindepth 1 -maxdepth 1 -printf x -quit) ]]
}

prepare_scheme() {
  local src= path
  if [[ -n ${RIME_SOURCE:-} ]]; then
    has_scheme "$RIME_SOURCE" || die "指定的徐码目录缺少方案或主词典：$RIME_SOURCE"
    src=$(realpath -- "$RIME_SOURCE")
  else
    for path in "$active" "$canonical" "$config_home/ibus/rime"; do
      if has_scheme "$path"; then src=$(realpath -- "$path"); break; fi
    done
  fi
  # 在创建或下载前识别两个入口的冲突。已有词库、断链和其他工作副本均保留。
  for path in "$active" "$canonical"; do
    if [[ -e $path || -L $path ]]; then
      if [[ -n $src && $path -ef $src ]] || empty_dir "$path"; then continue; fi
      die "保留已有 Rime 目录：$path。请先确认并整合其中的文件，再部署。"
    fi
  done
  if [[ -z $src ]]; then
    mkdir -p -- "$config_home"
    git clone -c core.hooksPath=tools/hooks -- https://github.com/codelllc09/rime-xuma-L.git "$canonical"
    src=$(realpath -- "$canonical")
    has_scheme "$src" || die "下载的工作副本缺少徐码方案或主词典：$src"
  fi
  for path in "$canonical" "$active"; do
    [[ $path -ef $src ]] && continue
    mkdir -p -- "${path%/*}"
    if empty_dir "$path"; then rmdir -- "$path"; fi
    ln -sT -- "$src" "$path"
  done
  printf '徐码目录：%s\n' "$src"
}

if [[ $mode == capture ]]; then
  has_scheme "$active" || die "当前 Fcitx5 数据目录缺少徐码方案：$active"
else
  prepare_scheme
fi

files=(
  .config/fcitx5/config .config/fcitx5/profile
  .config/fcitx5/conf/classicui.conf .config/fcitx5/conf/notifications.conf
  .local/share/fcitx5/rime/default.custom.yaml .local/share/fcitx5/rime/luna_pinyin.custom.yaml
)
theme=.local/share/fcitx5/themes/catppuccin-mocha-lavender
for asset in LICENSE theme.conf arrow.png radio.png; do files+=("$theme/$asset"); done

pending=
trap 'if [[ -n $pending ]]; then rm -f -- "$pending"; fi' EXIT
status=0
for rel in "${files[@]}"; do
  case "$rel" in
    .config/*) live=$config_home/${rel#.config/} ;;
    .local/share/*) live=$data_home/${rel#.local/share/} ;;
  esac
  src=$package/$rel; dst=$live
  if [[ $mode == capture ]]; then src=$live; dst=$package/$rel; fi
  [[ -f $src ]] || die "缺少源文件：$src"
  if [[ -f $dst ]] && cmp -s -- "$src" "$dst"; then continue; fi
  if [[ -L $dst || ( -e $dst && ( ! -f $dst || $mode == install ) ) ]]; then
    printf '保留现有目标：%s\n' "$dst" >&2
    status=1; continue
  fi
  mkdir -p -- "${dst%/*}"
  pending=$(mktemp -- "${dst%/*}/.fcitx5.XXXXXXXX")
  cat -- "$src" > "$pending"
  if [[ -f $dst ]]; then chmod --reference="$dst" -- "$pending"; fi
  if [[ $mode == install ]]; then
    ln -T -- "$pending" "$dst"
    rm -f -- "$pending"
  else
    mv -fT -- "$pending" "$dst"
  fi
  pending=
  printf '%s %s\n' "$mode" "$dst"
done
exit "$status"
