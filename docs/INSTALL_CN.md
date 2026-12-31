# LCAnimeTheme 中文安装与使用教程

## 环境要求

- **LiveContainer 3.8.0 及以上**（向下兼容 3.6+ 具备 `LCUtils` 与 `LCLoadTweaksToSelf` 的版本；兼容 Live2 / Live3 与内置 SideStore 版本）
- **iOS 15.0 及以上**（`arm64` 真机；在 iOS 26 / iOS 27 自动启用原生 Liquid Glass `UIGlassEffect`）
- 已在 LiveContainer 中导入有效的签名证书（JIT-Less 证书），用于对 `.dylib` 重签

---

## 第一步：下载模块与默认主题包

前往本仓库的 **GitHub Releases** 页面下载：
1. `LCAnimeTheme.dylib`（核心美化模块）
2. `KanameRana_Default.lctheme`（可选，推荐下载：内含要乐奈竖屏/横屏拼接壁纸、Q 版透明看板娘与装饰小图标）

---

## 第二步：导入并重签 `LCAnimeTheme.dylib`

官方 LC 3.8.18 可将 `LCAnimeTheme.dylib` 导入 `Tweaks/UIAddOns` 并开启 Add-ons。也可放在 `Tweaks/global` 并开启「向 LC 注入模块」。旧版使用原全局目录。只保留一份，在文件所在目录重签，彻底退出并重开 LC。

## 第三步：检查加载方式

使用 UIAddOns 时只需打开 Add-ons。选择 global 时，在设置中连续点版本号 5 次，进入开发者设置开启「向 LC 注入模块」。新版本无需占位文件。

---

## 第四步：导入默认「要乐奈 · 抹茶野猫」主题包（推荐）

首次打开即可看到默认的液态玻璃主题与要乐奈水晶猫爪按钮。如需加载完整拼接壁纸与透明 Q 版要乐奈看板娘：
1. 点击主界面右上角带要乐奈猫爪图标的 **「主题美化」** 按钮。
2. 向下滚动到 **「主题包导入与导出 (.lctheme)」**。
3. 点击 **「从文件导入 .lctheme 主题包」**，选中 `KanameRana_Default.lctheme`。
4. 在弹出的安全校验预览窗中点击 **「安全导入并应用」**，立即可见完整竖屏/横屏拼接壁纸与看板娘。

---

## 日常操作小技巧

- **切回原版 LiveContainer 列表**：点击顶部玻璃栏左侧的 **「原版」** 按钮，即可使用原生界面进行 IPA 安装、证书管理或高级设置；右下角悬浮的 **「主题启动器」** 按钮可随时切回。
- **快速切换 6 种布局**：点击顶部 **「布局」** 按钮。
- **自定义单款游戏封面/图标/名称/主题色**：长按任意游戏图标或卡片（保持不动约 0.35 秒或短长按松手），选择 **「游戏专属封面 / 名称 / 主题色」**。
- **拖动排序**：长按应用后立即拖动即可调整顺序，松手自动持久化。
- **解锁隐藏应用**：连续点击底部「共 N 个应用」计数文字 3 次，通过面容 ID / 密码验证后显示隐藏应用（若需直接启动隐藏应用，请在 LiveContainer 设置中关闭「严格隐藏」）。
- **拖动调整看板娘位置**：在「主题美化 → 二次元角色看板娘系统」中打开 **「在主界面直接拖动调整看板娘位置」**，设置窗会自动收起为半屏，直接拖动角色到合适位置即可。

---

## 安全回退与彻底卸载

如因配置错误或版本变更需要恢复：
1. **恢复默认设置**：在「主题美化」最底部点击 **「恢复默认设置」**。
2. **临时回到原版**：点击顶部 **「原版」** 按钮。
3. **停止加载模块**：关闭 LiveContainer 的 `Load Tweaks to LiveContainer Itself`，或在 Tweaks 页将 `LCAnimeTheme.dylib` 重命名为 `LCAnimeTheme.dylib.disabled` / 直接删除。
4. **清理插件缓存（可选）**：删除 LiveContainer 沙盒内的 `Library/Application Support/LCAnimeTheme/` 与 `Library/Logs/LCAnimeTheme.log`。

全过程不会影响任何已安装游戏或游戏存档。
