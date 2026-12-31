# LCAnimeTheme — LiveContainer 二次元液态玻璃美化模块

官方 LC 3.8.18 可将 `LCAnimeTheme.dylib` 导入 `Tweaks/UIAddOns` 并开启 Add-ons。也可放在 `Tweaks/global` 并开启「向 LC 注入模块」。旧版使用原全局目录。只保留一份，在文件所在目录重签，彻底退出并重开 LC。


![LCAnimeTheme Kaname Rāna Edition Preview](assets/KanameRana_Default/preview.png)

**LCAnimeTheme** 是一个专为 **LiveContainer** 打造的独立 `.dylib` 二次元全局美化启动器模块（不修改原版 IPA，不替换核心签名/JIT/容器逻辑）。融合现代日系二次元手游 UI 层次美学与 **iOS Liquid Glass（液态玻璃）**，默认内置 **要乐奈（Kaname Rāna）· 抹茶野猫** 限定主题与装饰小图标，并随附完整可导入的 `KanameRana_Default.lctheme` 主题包。

> **诚实声明（验证边界）**：本项目通过 GitHub Actions `macos-15` + Xcode iPhoneOS SDK 实际编译生成真机 `arm64` `.dylib`，并通过 `codesign`、Mach-O 依赖校验与宿主侧安全单元测试。**凡未经真机实测的功能均在 [docs/PERFORMANCE_AND_TESTING_CN.md](docs/PERFORMANCE_AND_TESTING_CN.md) 中明确标注，绝不将编译通过等同于真机运行验证。**

---

## 核心特性

### 1. 美术风格与 iOS 液态玻璃
- 现代日系二次元手游 UI 层次（精细描边、柔和发光、清晰文字对比度、无廉价彩虹渐变堆叠）。
- **iOS 26 / iOS 27 原生 Liquid Glass**：运行时通过动态反射检测 `UIGlassEffect`，原生启用系统液态玻璃；在 iOS 15–18 自动平滑回退至多层高光折光毛玻璃材质。
- **要乐奈（Kaname Rāna）限定元素**：内嵌水晶猫爪、异色瞳（琥珀金 × 宝石蓝）吉他拨片、抹茶芭菲与角色头像小图标，并随附拼接参考立绘与官方表情的竖屏/横屏壁纸与透明 PNG 看板娘主题包。

### 2. 九种可自由切换的应用展示布局
1. **原版列表模式**：一键切回未修改的原生 LiveContainer 列表（右下角悬浮胶囊按钮随时返回主题启动器）。
2. **iOS 桌面网格模式**：自定义 2–6 列、图标大小、间距、圆角、边框与柔和发光、长按拖动排序。
3. **二次元游戏卡片模式**：液态玻璃卡片 + 独立游戏封面横幅 + 简介 + JIT/共享状态徽标。
4. **横向游戏封面模式（支持独立设置横屏策略）**：横向宽幅封面画廊 + 底部液态玻璃主机操作栏 + 切换游戏自动交叉淡入淡出背景与主题色。
5. **大型海报展示模式**：2:3 竖版大海报卡片 + 底部液态玻璃信息铭牌。
6. **极简图标模式**：无文字极简高通透图标阵列。
7. **横幅磁贴模式**：宽幅图标与摘要信息卡布局。
8. **聚合文件夹模式**：按置顶、自定义分类、JIT 状态自动分组，点击展开悬浮文件夹面板。
9. **精选混合桌面模式**：精选横幅与标准网格组合排列。

### 3. 每款游戏独立外观（零修改原 IPA / 存档）
长按任意应用即可打开「游戏专属外观」：
- 自定义显示名称、应用图标、竖版封面、横版封面、详情背景、专属主题色、游戏简介。
- 支持选中游戏时自动切换主界面背景与主题色。
- 所有配置均独立保存在 `Library/Application Support/LCAnimeTheme/Games/`，**绝不触碰原 IPA、Bundle ID 或游戏数据容器**。

### 4. 九套内置二次元主题（一键切换）
| 主题 | 色系与视觉特征 | 默认粒子特效 |
| --- | --- | --- |
| **乐奈·抹茶（默认限定）** | 薄荷绿 `#45C476` + 异色瞳琥珀金/宝石蓝 | 抹茶星光与异色微光 |
| **樱梦** | 粉白色 + 浅色液态玻璃 | 樱花花瓣 |
| **星海** | 深蓝夜空 + 星芒描边 | 星海微光 |
| **月辉** | 银白淡紫 + 弯月装饰 | 月辉流萤 |
| **冰璃** | 冰晶澄蓝 + 清透玻璃 | 冰璃雪花 |
| **绯夜** | 曜黑猩红 + 暗黑二次元 | 绯夜彼岸花瓣 |
| **翡翠** | 青翠林海 + 荧光质感 | 翡翠萤火 |
| **晨曦** | 金白暖阳 + 柔和治愈光晕 | 晨曦光尘 |
| **幻蝶** | 紫蓝霓光 + 灵蝶意象 | 幻蝶翩跹 |

### 5. 高度自定义、看板娘、背景音乐与 `.lctheme` 主题包
- **自定义背景**：相册 / 文件导入 PNG、JPEG、HEIC、GIF、MP4；内置交互式图片裁剪界面（`LCATImageCropViewController`），支持横竖屏独立壁纸、模糊、亮度、透明度、缩放、偏移与陀螺仪/滚动视差。
- **二次元看板娘系统**：透明 PNG 导入、位置/缩放/透明度/层级自定义、主界面拖动定位、**非立绘区严格点击穿透不遮挡应用图标**、点击播放语音与自定义对话、分时段问候语、呼吸动画、实验性本地 Live2D HTML 扩展入口。
- **背景音乐系统 (BGM)**：导入 MP3/AAC/WAV/M4A、单曲循环/随机播放、音量调节、淡入淡出，**启动游戏前或退入后台立即停止并释放音频会话**。
- **安全 `.lctheme` 主题包**：零外部依赖纯 `libz` ZIP 打包/解包，强制校验 ZIP 结构、CRC32、防路径穿越、文件扩展名白名单与防 ZIP 炸弹体积上限，杜绝任意代码执行。

### 6. 面向大型移植游戏的性能保护与零 Hook 兼容
- **严格宿主门禁**：进入任何 Guest 游戏进程或 LiveProcess 时在构造函数首行立即退出（零定时器、零内存分配、零 Hook）。
- **游戏启动前全资源释放**：启动前自动停止粒子、停止动态壁纸与视频解码、停止 BGM 并反激活 `AVAudioSession`、释放图标与壁纸纹理缓存；多任务窗口打开游戏时同样自动休眠。
- **零 Method Swizzling**：不替换关键方法、不劫持 `keyWindow` 或全局手势，最大化兼容原版 LiveContainer、Live2/Live3、SideStore、LocalDevVPN、`LCFloatingMenu`（微珠）与 `LCQuickLaunch`。

---

## 文档导航

- [中文安装、签名与排错教程](docs/INSTALL_CN.md)
- [`.lctheme` 主题包制作规范与教程](docs/THEME_PACK_GUIDE_CN.md)
- [性能优化、编译验证结果、待测清单与已知问题](docs/PERFORMANCE_AND_TESTING_CN.md)

## 从源码构建（macOS + Xcode）

```bash
bash scripts/build.sh
```

输出产物：`dist/LCAnimeTheme.dylib`、`dist/KanameRana_Default.lctheme` 与 `dist/SHA256SUMS.txt`。

## 许可证

[MIT License](LICENSE)
