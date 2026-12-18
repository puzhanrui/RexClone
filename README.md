# RexClone

按逆向还原的 Rex（影视聚合 iOS 应用）界面做的一套 **SwiftUI 复刻工程**，可由 XcodeGen 生成 `.xcodeproj` 并在 macOS 上打出无签名 IPA（通过 GitHub Actions）。

## 目录

```
RexClone/
├─ project.yml              # XcodeGen 工程描述（iOS 15+，SwiftUI，no signing）
├─ .github/workflows/
│   └─ build-ipa.yml        # macOS runner 生成工程 → xcodebuild archive → unsigned IPA 产物
├─ RexClone/
│   ├─ App/                 # @main 入口与根路由（RexRoute / RexRouter / RootView / RexNavHeader）
│   ├─ Models/              # MediaItem / LibraryModule / WatchItem / RexCatalog 本地数据
│   ├─ Theme/               # RexTheme 色板字体、RexComponents 通用控件、RexArt / RexDinoBadge
│   ├─ Views/               # 发现、我的、资源库、详情、搜索、设置及各子页、模块与日历等
│   ├─ Assets.xcassets/     # AppIcon（像素恐龙）、AccentColor
│   ├─ Info.plist
│   └─ Resources/           # 精简后随包资源（见下）
├─ Resources/               # 资源实际所在（由 project.yml 以资源阶段引用）
│   ├─ Media/               # 89 张海报 / 剧照（art-XX.jpg、poster-*.jpg）
│   ├─ IconsRaw/            # 44 张原始图标 PNG
│   └─ Localization/        # en.lproj / zh-Hans.lproj 各 39 个 .strings
└─ _ref_shots/              # 逆向获得的 8 张参考截图
```

> 注：仓库内实际资源位于顶层 `RexClone/Resources/{Media,IconsRaw,Localization}`，由 `project.yml` 直接以路径引用；语言目录已改为 `en.lproj` / `zh-Hans.lproj` 以符合 Xcode 资源复制规则。

## 页面覆盖

| 模块 | 文件 |
| --- | --- |
| 发现（Hero 轮播 / 继续观看 / 正在热映） | `Views/DiscoverView.swift` |
| 我的（周条 / 日程时间轴 / 历史与待看入口） | `Views/MeView.swift` |
| 资源库（模块网格 / 编辑态 / 数量徽标） | `Views/LibraryView.swift` |
| 详情（深色 hero / 评分 / 演员 / 信息卡） | `Views/DetailView.swift` |
| 搜索（历史 / 大家都在搜 / 结果 / 空态） | `Views/SearchView.swift` |
| 设置与子页（PRO / 播放 / 外观 / 数据 / 模块 / 提醒 / 代理 / 关于 / 反馈 / 礼物 / 统计） | `Views/SettingsView.swift`、`Views/SettingsPages.swift` |
| 模块详情、追剧日历、历史、待看 | `Views/ModuleAndPages.swift` |
| 底部浮动 Dock / 顶栏 / 海报卡 / 通用控件 | `Theme/RexComponents.swift` |

## 构建

### 本地（macOS + Xcode）

```bash
brew install xcodegen
xcodegen generate
open RexClone.xcodeproj   # 选 simulator 或真机运行
```

### GitHub Actions（无签名 IPA）

推送 `main` 或手动触发 `build-ipa` 工作流，产物在 Actions run 的 artifact `RexClone-unsigned-ipa`：

```bash
xcodebuild -project RexClone.xcodeproj -scheme RexClone -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO archive
# 打包 Payload/ 为 RexClone-unsigned.ipa，可用 AltStore / TrollStore / Sideloadly 自签安装
```

## 说明

- 全量影片/番剧数据为本地内置示例（`RexCatalog`），不发起真实网络请求；海报与图标取自逆向获得的资源文件。
- 不包含原应用的私有 API 调用、登录与付费逻辑；PRO 页仅展示 UI 与价格占位。
- 目标 iOS 15.0+，iPhone/iPad，`UIRequiresFullScreen=false`。
