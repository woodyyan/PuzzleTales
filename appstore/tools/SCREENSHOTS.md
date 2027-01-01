# Puzzle Tales 1.5 App Store 真机界面截图自动化

使用 **当前 SwiftUI DEBUG 构建 + XCTest 实拍**。6 种 UI 语言 × 12 个场景 × 5 类显示屏，
全量共 360 张原始 PNG（每设备 72 张）。香港／台湾繁体中文共用同一套繁体界面截图；
不必为同一 UI 的地区变体重复截图。旧版 `generate_screenshots.py` 等营销渲染脚本和
`metadata/shot-list.json` 的旧文案不是 1.5 实拍流程，不要用它们代替本命令。

## 设备、语言

| 参数 | 设备建议 | 目标像素（默认方向；同档允许其他官方尺寸） |
|---|---|---|
| iphone | iPhone 18 Pro / 17 Pro / 16 Pro | 1206×2622 或 1179×2556，竖屏 |
| iphone-large | iPhone 18 Pro Max / 17 Pro Max / 16 Pro Max | 1320×2868 / 1290×2796 / 1260×2736，竖屏 |
| ipad | iPad Pro 13-inch (M5/M4) | 2752×2064 或 2732×2048，横屏 |
| duo-outer | iPhone Duo 外屏（合上） | 1398×2034，竖屏 |
| duo-inner | iPhone Duo 内屏（完全展开） | 2853×2007，横屏 |

语言参数：`en`、`zh-Hans`、`zh-Hant`、`ja`、`ko`、`de`；默认 all。
每个设备/语言最多上传 10 张，12 张是待筛选的真实素材池。其他旧设备档位可由
App Store Connect 自动缩放；见 [Apple 截屏规范](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/)。

## 运行（Mac，仓库根目录）

先在 Xcode 安装 iOS 26+ 模拟器运行时；Duo 需要 Xcode 27.1/iOS 27.1 或更新版本，
并确认模拟器列表含上述目标。不要在旧系统或真实玩家设备运行截图 fixture。

```sh
xcrun simctl list devices available
python3 appstore/tools/run-screenshots.py all --plan
# 全量：5 类显示屏 × 6 语言 × 12 场景
python3 appstore/tools/run-screenshots.py all
# 只跑常规 iPhone / 大屏 iPhone / iPad（无需折叠交互）
python3 appstore/tools/run-screenshots.py standard
# 单设备（该设备的全部 6 种语言）
python3 appstore/tools/run-screenshots.py iphone
python3 appstore/tools/run-screenshots.py iphone-large
python3 appstore/tools/run-screenshots.py ipad
# Duo 可分别跑，按提示在 Device Hub 设置正确姿态
python3 appstore/tools/run-screenshots.py duo-outer
python3 appstore/tools/run-screenshots.py duo-inner
# 只重拍德文 iPhone，或全设备的日语
python3 appstore/tools/run-screenshots.py iphone de
python3 appstore/tools/run-screenshots.py all ja
```

脚本先解析全部设备 UUID，再串行用 Debug 构建运行 ScreenshotTests，
自动统一状态栏（9:41、满电、满信号），保存各设备单独的 xcresult。
普通设备会自动设置方向。Duo 的折叠状态由 Xcode Device Hub 控制：
`duo-outer` 合上且竖屏，`duo-inner` 完全展开并处于横屏。
每组运行前按提示确认姿态，与 Apple 的[设备操作文档](https://developer.apple.com/documentation/xcode/interacting-with-your-app-in-device-hub)一致。
若已手工设置好单个 Duo 显示屏，可用例如
`python3 appstore/tools/run-screenshots.py duo-inner --duo-ready` 跳过确认。
不能把同一姿态的截图当作两个显示屏上传；XCTest 和提取脚本都会检查实际 PNG 像素。

若需指定模拟器，可使用精确名称或 UUID：

```sh
IPHONE_SIM="iPhone 16 Pro" python3 appstore/tools/run-screenshots.py iphone
IPAD_SIM="iPad Pro 13-inch (M4)" python3 appstore/tools/run-screenshots.py ipad
```

其余覆盖变量：`IPHONE_LARGE_SIM`、`DUO_OUTER_SIM`、`DUO_INNER_SIM`。
结果路径：`appstore/screenshots/raw/<device>/<language>/<scene>.png`；
测试记录：`build/screenshots/<timestamp>-<device>-<language>.xcresult`。
单语言重拍只替换该语言的原图，不会覆盖其他设备或语言。

## 真实截图场景（12）

| 顺序 | scene | 内容 |
|---|---|---|
| 1 | library | 改版首页：Hero 新故事、继续探索和书库 |
| 2 | hotspot-underglow-03 | 热点完成页：浮盘 + 引导胶囊 |
| 3 | puzzle-underglow-05 | 地下世界拼图中 |
| 4 | detail-underglow | 地下世界故事详情（5/12） |
| 5 | reader-whale | 收藏册：奶奶的海第 6 页 |
| 6 | detail-balloon | 热气球邮差详情（3/12） |
| 7 | puzzle-summertrain-01 | 晚霞列车拼图中 |
| 8 | reader-underglow | 收藏册：地下世界第 5 页 |
| 9 | detail-mill | 水车小屋详情（4/12） |
| 10 | puzzle-cat-01 | 阿橘拼图中 |
| 11 | bigpicture-overview-town | 大图总览：云端小镇 5/9、中心锁定 |
| 12 | bigpicture-gallery-seapost | 大图欣赏：海底邮局完整画面 |

## 防止漏图和错图

- Debug fixture 使用内存进度、隔离设置及内购权限，不改真实玩家进度。
- 首页以实际 Hero 卡片的 accessibility identifier 判断就绪，不再依赖空的导航栏标题。
- 所有场景须出现就绪元素才截图；错误的显示方向/分辨率会让测试失败。
- 提取会校验全部语言×场景组合、重复附件、PNG 分辨率；只有完整的设备/语言批次才复制。
- 拼图为真实随机洗牌棋盘，所以每次构图/计时可能略有不同。在上传前人工确认画面内容，
  每组从 12 张中选择最多 10 张；如需营销文案，基于 1.5 实拍重新排版。

已有 xcresult 可独立重新提取：
```sh
python3 appstore/tools/extract-screenshots.py build/screenshots/example.xcresult --device iphone
# 仅德语的 xcresult：
python3 appstore/tools/extract-screenshots.py build/screenshots/example-de.xcresult --device iphone --language de
```
