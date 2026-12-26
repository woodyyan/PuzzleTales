# App Store 截图自动化

5 种语言 × 12 个场景，一条命令全自动。原理：DEBUG 启动参数
`--screenshot-scene <name>`（PuzzleTalesApp.swift，正式包零影响）把 App
直接开到预设场景并种子内存进度；ScreenshotTests 逐语言逐场景启动、等界面
稳定、截图存为附件；提取脚本把附件整理成 `<lang>/<scene>.png`。

## 场景清单（12）

| 顺序 | scene | 内容 |
|---|---|---|
| 1 | library | 首页（进行中故事 + Explore 标签） |
| 2 | hotspot-underglow-03 | 热点完成页：水晶森林浮盘 + 引导胶囊 |
| 3 | puzzle-underglow-05 | 地下海拼图中 |
| 4 | detail-underglow | 地下世界故事详情（5/12） |
| 5 | reader-whale | 收藏册：奶奶的海第 6 页 |
| 6 | detail-balloon | 热气球邮差详情（3/12） |
| 7 | puzzle-summertrain-01 | 晚霞列车拼图中 |
| 8 | reader-underglow | 收藏册：地下海页 |
| 9 | detail-mill | 水车小屋详情（4/12） |
| 10 | puzzle-cat-01 | 阿橘拼图中 |
| 11 | bigpicture-overview-town | 大图总览：云端小镇 5/9（中心锁定、白云遮罩） |
| 12 | bigpicture-gallery-seapost | 大图欣赏：海底邮局 9/9 集齐整图 |

App Store 每语言最多上传 10 张，12 张为素材池，上架时选 10。

## 运行（Mac 上，在仓库根目录）

先确认模拟器存在（6.9 英寸，截图 1320×2868，符合 App Store 要求）：

```sh
xcrun simctl list devices available | grep "iPhone 16 Pro Max"
```

统一状态栏（时间 9:41、满电满信号），再跑测试：

```sh
# 1. 启动模拟器并统一状态栏（只需做一次，重启模拟器后失效）
xcrun simctl boot "iPhone 16 Pro Max" 2>/dev/null; open -a Simulator
xcrun simctl status_bar "iPhone 16 Pro Max" override \
  --time "9:41" --batteryState charged --batteryLevel 100 \
  --cellularMode active --cellularBars 4 --wifiBars 3

# 2. 跑截图测试（只跑 ScreenshotTests，不跑其他 UI 测试）
rm -rf build/Screenshots.xcresult
xcodebuild test \
  -project PuzzleTales.xcodeproj \
  -scheme PuzzleTales \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro Max' \
  -only-testing:PuzzleTalesUITests/ScreenshotTests \
  -resultBundlePath build/Screenshots.xcresult

# 3. 提取成 appstore/screenshots/raw/<lang>/<scene>.png
python3 appstore/tools/extract-screenshots.py build/Screenshots.xcresult
```

只重拍一种语言：把 `-only-testing` 换成单个方法，如
`-only-testing:PuzzleTalesUITests/ScreenshotTests/testScreenshotsJapanese`。

## 注意

- 首次运行前确认 ScreenshotTests.swift 已加入 PuzzleTalesUITests target
  （Xcode 里拖入或检查 target membership）；若项目用文件夹同步
  （file system synchronized group）则自动包含。
- scheme 名如不是 PuzzleTales，用 `xcodebuild -list` 查。
- 拼图场景每次都是新洗牌的棋盘（步数 0、计时 0:00），布局随机但
  都是真实界面；如需「拼了一半」的棋盘，后续可种子 ActivePuzzle。
- 提取脚本兼容 Xcode 16+ 的 `xcresulttool export attachments`，
  旧版自动回退 legacy 导出。
- 提取出的 raw 图再交给 compose 脚本加框/加文案，顺序即上表顺序。
