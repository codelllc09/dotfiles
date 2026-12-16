# Bash 的登录入口固定为 ~/.bash_profile；实际交互配置由 ~/.bashrc 加载。
if [ -r "$HOME/.bashrc" ]; then
  source "$HOME/.bashrc"
fi

# niri 下新版 Qt 优先用 Wayland，Qt 5 和 XWayland 用 Fcitx。
if [[ ${XDG_CURRENT_DESKTOP:-} == niri ]]; then
  export QT_IM_MODULE=fcitx
  export QT_IM_MODULES='wayland;fcitx;ibus'
fi
