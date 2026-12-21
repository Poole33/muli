<div align="center">
  <img src="App/Assets.xcassets/AppIcon.appiconset/Mac-256.png" width="112" alt="木历应用图标" />
  <h1>木历 · Muli</h1>
  <p>一款适用于 iPhone、iPad 和 Mac 的原生月历。</p>
  <p>公历、农历、节气、调休、系统日程与桌面小组件</p>
  <p><strong>iOS / iPadOS 17+</strong> · <strong>macOS 14+</strong></p>
  <p>
    <a href="#功能">功能</a> ·
    <a href="#快速开始">快速开始</a> ·
    <a href="#使用指南">使用指南</a> ·
    <a href="#macos-构建与打包">构建与打包</a>
  </p>
</div>

## 界面预览

| Mac 菜单栏月历 | 大号月历小组件 |
| --- | --- |
| <img src="docs/previews/mac-calendar.png" width="300" alt="Mac 弹出月历与日期详情" /> | <img src="docs/previews/widget-calendar.png" width="300" alt="月历小组件与节日调休标记" /> |

预览由实际 SwiftUI 视图渲染，使用 2026 年春节日期及示例日程圆点。

## 功能

- **中式月历** — 离线浏览 1901–2100 年的公历、农历、二十四节气及传统节日。
- **节日与调休** — 内置中国节日及纪念日、西方及国际节日，显示中国大陆放假与补班安排，支持联网更新。
- **日程与提醒事项** — 接入系统日历及计划的提醒事项，支持按日历筛选、当天详情和月历彩色圆点。
- **大号月历小组件** — 直接翻月，点击日期打开 App，显示农历、节气及日程圆点。
- **Mac 菜单栏** — 常驻菜单栏，支持弹出月历、完整日历窗口、自定义日期格式、开机启动及系统浅色和深色外观。
- **个性化设置** — 自定义选中颜色、移动端月历底色，以及额外节日类别的显示。

## 快速开始

### 环境要求

- Xcode 26 或更新版本，含 macOS 26 SDK。
- 运行设备为 iOS / iPadOS 17 或 macOS 14 及以上。
- 真机运行和测试 App Group 共享数据时，需要可用的 Apple 开发团队及签名配置。

木历使用 SwiftUI、AppKit、WidgetKit 和 EventKit，无第三方 Swift 包依赖。

### 本地运行

```bash
git clone https://github.com/Poole33/muli.git
cd muli
open Muli.xcodeproj
```

1. 在 Xcode 中选择 `Muli` scheme，以及 iPhone / iPad 模拟器或 My Mac。
2. 真机运行或测试共享容器时，在 `Muli` 与 `MuliWidget` 两个 target 中配置相同的开发团队，然后点击 Run。
3. 运行一次 App 后，在系统小组件库添加「木历月历」。
4. 在 App 中选择「连接系统日历」或「连接系统提醒事项」，按需授权并选择要显示的日历。

### App Group 配置

默认 App Group 为 `group.com.muli.calendar`。如果该标识不可用，按以下步骤调整配置。

1. 在 Project 的 Build Settings 中修改 `MULI_APP_GROUP`，并在两个 target 的 Signing & Capabilities 中配置同一个 App Group。
2. 按开发团队的要求修改 App 和扩展的 Bundle ID。扩展的 ID 应以 App 的 Bundle ID 加一个点开头。

> [!IMPORTANT]
> App Group 不可用时，App 仍可浏览月历，但 App 与小组件之间的日期、外观和日程圆点可能无法同步。

## 使用指南

| 操作 | iPhone / iPad | Mac | 小组件 |
| --- | --- | --- | --- |
| 切换月份 | 滑动月历或点击箭头 | 横向滑动触控板或点击箭头 | 点击箭头 |
| 跳转日期 | 点击年月 | 点击年月 | 点击年月，打开 App 日期选择器 |
| 回到今天 | 长按年月或点击「今」 | 点击「今」 | 从日期选择器选择「今天」 |
| 查看某日 | 点击日期 | 点击日期 | 点击日期，打开 App |
| 打开设置 | 回到今天后点击右上角「木历」 | 右键菜单栏中的木历 | 在 App 中调整 |

在设置中可独立授权日历和提醒事项，并调整外观、日历筛选及节日显示。额外的中国节日及纪念日、西方及国际节日默认开启，传统节日与节气始终可见。

macOS 15 / iOS 18 及以上支持展开重复提醒事项的计划日期。较早系统显示提醒事项实际到期日期。

### Mac 菜单栏日期格式

左键点击菜单栏日期可弹出日历，右键可打开完整日历、设置或退出。设置中可以开启开机启动、修改日期格式并查看实时预览。

默认格式为 `MM月DD日 ddd`，例如 **12月21日 周一**。

| 字段 | 含义 |
| --- | --- |
| `YYYY` / `YY` | 四位年份 / 两位年份 |
| `MM` / `M` | 月份 |
| `DD` / `D` | 日期 |
| `ddd` / `dddd` | 周几 / 星期几 |
| `HH` / `H` | 小时 |
| `mm` / `m` | 分钟 |
| `ss` / `s` | 秒 |

单字母的数字字段省略前导零，字段之间可加入自定义文字或分隔符，使用反斜杠可转义单个格式字符。

## macOS 构建与打包

根目录的 `build.sh` 用于构建并签名 macOS Release。

```bash
./build.sh                         # 生成 App 与 DMG
./build.sh --app-only              # 仅生成 App
MULI_ARCH=arm64 ./build.sh          # 指定 Apple Silicon 架构
MULI_ARCH=x86_64 ./build.sh         # 指定 Intel 架构
```

产物为 `dist/Muli.app` 和 `dist/Muli-<版本>-<架构>.dmg`。

默认复用钥匙串中已有的 `OwnClip Local Code Signing` 签名证书，也可指定其他持久签名身份。

| 环境变量 | 用途 |
| --- | --- |
| `MULI_SIGN_IDENTITY` | 有效的签名证书名称或 SHA-1 指纹 |
| `MULI_ARCH` | `arm64` 或 `x86_64`，默认本机架构 |
| `MULI_NOTARY_PROFILE` | 已配置的 Apple 公证钥匙串配置名称 |

如已配置 Developer ID Application 证书及公证配置，可生成经过 Apple 公证的 DMG。

```bash
MULI_SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
MULI_NOTARY_PROFILE="your-notary-profile" ./build.sh
```

> [!NOTE]
> 默认的本地自签名包未经 Apple 公证。打包脚本会先签名内嵌小组件，再签名主应用并验证签名。

## 开发与验证

| 目录 | 用途 |
| --- | --- |
| [App/](App/) | 主界面、日历状态、系统日程、调休更新和 Mac 菜单栏 |
| [Shared/](Shared/) | App 与小组件共享的日期模型、农历、节气、布局及存储 |
| [Widget/](Widget/) | WidgetKit 月历小组件及交互 |
| [Configuration/](Configuration/) | Info.plist、权限、App Group 和隐私声明 |
| [Tests/](Tests/) | 日期、节气、调休、日期格式和小组件路由的回归测试 |

在 macOS 上使用 Xcode 工具链运行回归测试。

```bash
./Tests/run.sh
```

测试包含 1901–2100 年的全部 73,049 个日期及 2,400 个月历网格。以下命令可检查主 App 和小组件的跨平台编译，无需签名。

```bash
xcodebuild -project Muli.xcodeproj -scheme Muli \
  -configuration Debug -destination 'generic/platform=macOS' \
  CODE_SIGNING_ALLOWED=NO build

xcodebuild -project Muli.xcodeproj -scheme Muli \
  -configuration Debug -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build
```

## 数据来源与隐私

- 公历、农历和节气均支持离线浏览。农历使用系统日历，并依据香港天文台的对照表校正已知异常月份。节气采用内置 UTC+8 数据，日程和「今天」使用设备时区。
- 内置中国大陆 2026、2027 年官方放假调休安排。App 打开时通过 [holiday-cn](https://github.com/NateScarlet/holiday-cn) 检查当年及下一年。有内置安排的年份须覆盖全部内置记录，新年份须覆盖各节日核心日期，更新时还须覆盖已缓存的有效记录。如果更新失败，继续使用有效的缓存或内置数据。未公布的年份仍可查看农历、节气和节日。
- 系统日历和提醒事项均在设备本地读取。小组件仅共享日程日期和颜色，事件时间及标题在 App 内显示。假期更新请求不包含个人日程或提醒事项。
- 小组件由系统安排刷新，圆点缓存覆盖当前月前后三个月以及 App 正在浏览的额外月份。浏览较远的月份时，可通过 App 打开该月来生成对应圆点。

### 数据参考

- [香港天文台公历与农历日期对照表](https://www.hko.gov.hk/tc/gts/time/conversion1_text.htm)
- [2026 年放假调休通知](https://www.beijing.gov.cn/zhengce/zhengcefagui/202511/t20251104_4258873.html)
- [2027 年放假调休通知](https://www.forestry.gov.cn/lyj/1/szxx/20261105/695102.html)
