# App 审核信息（App Review Information）

> 不向顾客展示。备注上限 4000 bytes，可用任意语言；建议用英文版（Apple 审核团队）＋中文版备用。

## 表单字段
| 字段 | 值 |
| --- | --- |
| 联系人姓名 | 需填写（建议与开发者账号主体一致） |
| 联系电话 | 需填写，国际格式 `+86 1xxxxxxxxxx` |
| 联系电子邮件 | 需填写，审核期间有人查收 |
| 需要登录 (Sign-in required) | **否** — App 无账号体系、无登录、无第三方单点登录 |
| 演示账户用户名/密码 | 留空 |
| 备注 (Notes) | 见下 |
| 审核附件 | 可选：1 页 PDF 说明插画与故事文案为原创/自有授权素材 |

## 备注 — 英文版（推荐）
---
Thank you for reviewing Puzzle Tales (1.0).

CONCEPT & AUDIENCE
Puzzle Tales is a single-player, cozy jigsaw storybook for general/family audiences (age rating 4+). It contains 32 illustrated stories and 378 puzzle levels. Each level is one 800x1200 illustration cut into a grid (7x7 up to 9x12); players drag to swap pieces, and a one-sentence story caption is shown for each page. There is no account, no social feature, no user-generated content, no advertising, no analytics, no in-app purchase, no subscription and no network request of any kind. All stories, artwork, music and progress are bundled inside the app and stored locally with UserDefaults.

HOW TO REACH THE CORE FEATURES
1. Launch the app -> the Story Library (home) lists all 32 stories with progress.
2. Tap any story (we suggest the first one, "The Moon Post Office and the Lost Dreams") to open the Story Path with 12 chapter thumbnails.
3. Tap the first unlocked page to start a puzzle. Drag one piece onto another to swap them; correctly adjacent pieces merge into a movable block.
4. Use "Preview" to see the original artwork, "Hint" and "Shuffle" for assistance.
5. Complete the puzzle to see the finished illustration, stars, moves, time and best combo. Tap "Save to Photos" to export the completed artwork.
6. Progress, settings (background music, sound effects, haptics, reduce motion, language) are under the Settings button on the home screen.

PERMISSIONS
The app declares only NSPhotoLibraryAddUsageDescription (add-only photo library access). It is requested solely when the user taps "Save to Photos" on a completed puzzle, and writes a PNG of the finished artwork. The app never reads, enumerates or accesses existing photos.

TEST ENVIRONMENT
Built with Xcode 27.2 / iOS 27 SDK; minimum deployment target iOS 26.0. Tested on iOS 26.0 and 27.x simulators (iPhone 18 Pro, iPad Pro 13-inch, iPhone Duo) and on device. Supported on iPhone, iPad and iPhone Duo, portrait and landscape.

REGIONAL DIFFERENCES
None. All features and content are identical in every territory. UI and story text are localized into English, Simplified Chinese and Traditional Chinese following the device language.

CONTENT RIGHTS
All illustrations are original AI-generated assets created for this project, and all story text is original. The app contains no third-party IP, no licensed music (background music and sound effects are synthesized at runtime by AVAudioEngine), and no external services.

EXPORT COMPLIANCE
Info.plist contains ITSAppUsesNonExemptEncryption = NO; no non-exempt encryption is used.
---

## 备注 — 中文备用版
---
《拼图故事》1.0 为单机离线拼图绘本，面向全年龄（4+），含 32 个插画故事、378 关。无账号、无登录、无社交、无 UGC、无广告、无第三方 SDK / 分析 / 网络请求、无内购与订阅；故事、插画、音乐与进度均随 App 打包并仅存本机。

核心流程：首页「故事书库」→ 点任一故事（建议第一个《月亮邮局与遗落的梦》）→ 故事路径 12 个章节 → 点第一关进入拼图 → 拖动碎片交换、相邻正确碎片自动合并 → 用「预览 / 提示 / 重排」辅助 → 完成后展示完整插画、星级、步数、用时与最佳连击 → 点「保存到相册」导出。首页「设置」可切换背景音乐、音效、触感、减少动效与语言。

权限：仅 NSPhotoLibraryAddUsageDescription（仅写入相册），且只在用户点击「保存到相册」时申请并写入 PNG，从不读取相册内容。

测试环境：Xcode 27.2 / iOS 27 SDK，最低部署目标 iOS 26.0；iOS 26.0 与 27.x 模拟器（iPhone 18 Pro、iPad Pro 13 英寸、iPhone Duo）及真机。支持 iPhone / iPad / iPhone Duo，横竖屏。地区差异：无，各国家/地区功能与内容一致。

内容权利：插画均为本项目自有 AI 生成素材，故事文案原创；背景音乐与音效由 AVAudioEngine 运行时合成，不含第三方授权音乐与 IP。出口合规：Info.plist 已设 ITSAppUsesNonExemptEncryption = NO。
---
