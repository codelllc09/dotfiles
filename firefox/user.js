// 从本机 Firefox 161.0 的默认 Profile 整理。

// 隐私、数据收集和网络

// 关闭向 Mozilla 发送技术与交互数据。
user_pref("datareporting.healthreport.uploadEnabled", false);

// 关闭向 Mozilla 发送每日使用情况信号。
user_pref("datareporting.usage.uploadEnabled", false);

// 向网站发送「请勿出售或共享我的数据」信号（GPC）。
user_pref("privacy.globalprivacycontrol.enabled", true);

// 关闭 Firefox 自带密码管理器的保存登录信息提示。
user_pref("signon.rememberSignons", false);

// 在历史记录设置中使用自定义模式。
user_pref("privacy.history.custom", true);

// DNS over HTTPS 使用「默认」模式，由 Firefox 按地区和网络条件决定。
user_pref("network.trr.mode", 0);

// 搜索和语言

// 关闭由默认搜索引擎提供的实时搜索建议。
user_pref("browser.search.suggest.enabled", false);

// 关闭地址栏中的搜索引擎联想结果。
user_pref("browser.urlbar.suggest.searches", false);

// 关闭热门搜索建议。
user_pref("browser.urlbar.suggest.trending", false);

// 网页语言按简体中文、美国英语、英语的顺序请求。
user_pref("intl.accept_languages", "zh-cn,en-us,en");

// 关闭输入时的拼写检查。
user_pref("layout.spellcheckDefault", 0);

// AI 功能

// 将 Firefox 的 AI 增强功能全局设为「已屏蔽」。
user_pref("browser.ai.control.default", "blocked");

// 屏蔽链接预览中的 AI 要点。
user_pref("browser.ai.control.linkPreviewKeyPoints", "blocked");

// 屏蔽 PDF 查看器的 AI 图片替代文本功能。
user_pref("browser.ai.control.pdfjsAltText", "blocked");

// 屏蔽侧栏 AI 聊天机器人。
user_pref("browser.ai.control.sidebarChatbot", "blocked");

// 屏蔽 AI 标签分组建议。
user_pref("browser.ai.control.smartTabGroups", "blocked");

// 屏蔽 AI 智能窗口。
user_pref("browser.ai.control.smartWindow", "blocked");

// 屏蔽本地语音识别。
user_pref("browser.ai.control.speechRecognition", "blocked");

// 屏蔽本地网页翻译。
user_pref("browser.ai.control.translations", "blocked");

// 关闭扩展可调用的 Firefox 机器学习功能。
user_pref("extensions.ml.enabled", false);

// 关闭 Firefox 内置的聊天机器人集成。
user_pref("browser.ml.chat.enabled", false);

// 关闭聊天机器人对当前网页提供的操作。
user_pref("browser.ml.chat.page", false);

// 关闭整个链接预览功能，包括普通预览。
user_pref("browser.ml.linkPreview.enabled", false);

// 关闭智能标签分组功能开关。
user_pref("browser.tabs.groups.smart.enabled", false);

// 将智能标签分组的用户选项设为关闭。
user_pref("browser.tabs.groups.smart.userEnabled", false);

// 关闭 Firefox 网页翻译功能。
user_pref("browser.translations.enable", false);

// 关闭自动弹出的网页翻译提示。
user_pref("browser.translations.automaticallyPopup", false);

// 关闭 PDF 编辑器里的图片替代文本功能开关。
user_pref("pdfjs.enableAltText", false);

// 关闭智能窗口从对话生成记忆。
user_pref("browser.smartwindow.memories.generateFromConversation", false);

// 关闭智能窗口从浏览历史生成记忆。
user_pref("browser.smartwindow.memories.generateFromHistory", false);

// 标签页、外观和网页操作

// 使用垂直标签页。
user_pref("sidebar.verticalTabs", true);

// 关闭多个标签页前询问。
user_pref("browser.tabs.warnOnClose", true);

// 使用紧凑的浏览器界面密度。
user_pref("browser.uidensity", 1);

// 保存当前工具栏的按钮位置和顺序，包括固定在工具栏上的扩展。
user_pref("browser.uiCustomization.state", "{\"placements\":{\"widget-overflow-fixed-list\":[],\"unified-extensions-area\":[\"_3c078156-979c-498b-8990-85f7987dd929_-browser-action\",\"vimium-c_gdh1995_cn-browser-action\",\"side-view_mozilla_org-browser-action\"],\"nav-bar\":[\"sidebar-button\",\"back-button\",\"forward-button\",\"stop-reload-button\",\"customizableui-special-spring1\",\"vertical-spacer\",\"urlbar-container\",\"customizableui-special-spring2\",\"downloads-button\",\"unified-extensions-button\",\"reset-pbm-toolbar-button\",\"alltabs-button\",\"smartwindow-group-tabs-button\",\"ai-window-toggle\",\"uboliteredux_raymondhill_net-browser-action\",\"_fb25c100-22ce-4d5a-be7e-75f3d6f0fc13_-browser-action\",\"_446900e4-71c2-419f-a6a7-df9c091e268b_-browser-action\"],\"toolbar-menubar\":[\"menubar-items\"],\"TabsToolbar\":[],\"vertical-tabs\":[\"tabbrowser-tabs\"],\"PersonalToolbar\":[\"personal-bookmarks\"]},\"seen\":[\"developer-button\",\"screenshot-button\",\"reset-pbm-toolbar-button\",\"smartwindow-group-tabs-button\",\"ai-window-toggle\",\"ipprotection-button\",\"uboliteredux_raymondhill_net-browser-action\",\"_fb25c100-22ce-4d5a-be7e-75f3d6f0fc13_-browser-action\",\"vimium-c_gdh1995_cn-browser-action\",\"side-view_mozilla_org-browser-action\",\"_3c078156-979c-498b-8990-85f7987dd929_-browser-action\",\"_446900e4-71c2-419f-a6a7-df9c091e268b_-browser-action\"],\"dirtyAreaCache\":[\"nav-bar\",\"vertical-tabs\",\"toolbar-menubar\",\"TabsToolbar\",\"PersonalToolbar\",\"unified-extensions-area\"],\"currentVersion\":28,\"newElementCount\":3}");

// 始终隐藏书签工具栏。
user_pref("browser.toolbars.bookmarks.visibility", "never");

// 隐藏书签工具栏上的「其他书签」文件夹入口。
user_pref("browser.toolbars.bookmarks.showOtherBookmarks", false);

// 关闭用键盘移动网页文本光标的「光标浏览」模式。
user_pref("accessibility.browsewithcaret", false);

// 强制启用无障碍服务。
user_pref("accessibility.force_disabled", -1);

// 用鼠标中键启用自动滚动。
user_pref("general.autoScroll", true);

// 在 GTK 上使用常驻滚动条。
user_pref("widget.gtk.overlay-scrollbars.enabled", false);

// 主页和新标签页

// 将主页设为 Firefox 主页。
user_pref("browser.startup.homepage", "about:home");

// 隐藏 Firefox 主页和新标签页上的 Firefox 标志。
user_pref("browser.newtabpage.activity-stream.hideLogo", true);

// 隐藏 Firefox 主页和新标签页上的网站快捷方式。
user_pref("browser.newtabpage.activity-stream.feeds.topsites", false);

// 关闭主页设置里的「支持 Firefox」总开关，隐藏赞助内容。
user_pref("browser.newtabpage.activity-stream.showSponsoredCheckboxes", false);

// 关闭新标签页推荐中的赞助文章。
user_pref("browser.newtabpage.activity-stream.showSponsored", false);

// 关闭新标签页快捷方式中的赞助网站。
user_pref("browser.newtabpage.activity-stream.showSponsoredTopSites", false);

// 启用新标签页壁纸。
user_pref("browser.newtabpage.activity-stream.newtabWallpapers.user.enabled", true);

// 使用当前选中的深色熊猫壁纸。
user_pref("browser.newtabpage.activity-stream.newtabWallpapers.wallpaper", "dark-panda");

// 显示时钟小组件。
user_pref("browser.newtabpage.activity-stream.widgets.clocks.enabled", true);

// 时钟依次显示上海、柏林和纽约时间。
user_pref("browser.newtabpage.activity-stream.widgets.clocks.zones", "[{\"timeZone\":\"Asia/Shanghai\",\"label\":null,\"labelColor\":null},{\"timeZone\":\"Europe/Berlin\",\"label\":null,\"labelColor\":null},{\"timeZone\":\"America/New_York\",\"label\":null,\"labelColor\":null}]");

// 显示专注计时器小组件。
user_pref("browser.newtabpage.activity-stream.widgets.focusTimer.enabled", true);

// 显示清单小组件。
user_pref("browser.newtabpage.activity-stream.widgets.lists.enabled", true);

// 隐藏天气小组件。
user_pref("browser.newtabpage.activity-stream.widgets.weather.enabled", false);
