# 木历

木历是一个 SwiftUI 月历，包含 iPhone、iPad 和 Mac App，以及各平台的大号月历小组件。最低系统为 iOS / iPadOS 17 和 macOS 14。

## 本地运行

1. 使用完整的 Xcode 16 或更新版本打开 `Muli.xcodeproj`，选择 `Muli` scheme。
2. 选择 iPhone 模拟器或 My Mac，运行 App。真机和需要共享容器的测试请给 `Muli` 与 `MuliWidget` 两个目标选择同一个 Apple 开发团队。
3. 两个目标需要有同一个 App Group。工程默认使用 `group.com.muli.calendar`。如果该标识不可用，在 Project 的 Build Settings 修改 `MULI_APP_GROUP`，在两个目标的 Signing & Capabilities 确认对应 App Group，并按团队要求修改 App 与扩展的 Bundle ID。扩展的 Bundle ID 必须以 App 的 Bundle ID 加一个点开头。
4. 运行一次 App 后，在桌面小组件库添加「木历月历」。进入 App 点「连接系统日历」授权，再在设置中勾选工作日历。iPhone 和 iPad 通过日历右上角「木历」打开设置，Mac 通过菜单栏右键打开设置。

## Mac 菜单栏

Mac 版常驻菜单栏，左键弹出日历，右键可打开完整日历、设置或退出。窗口采用系统浅色或深色磨砂材质。设置支持开机启动、自定义日期格式和实时预览。默认格式为 `MM月DD日 ddd`。可使用 `YYYY`（公历年）、`YY`、`MM`/`M`、`DD`/`D`、`ddd`（周几）、`dddd`（星期几）、`HH`/`H`、`mm`/`m`、`ss`/`s`，在字段间插入自定义分隔符。反斜杠可转义单个格式字符。

使用项目根目录的 `./build.sh` 构建并签名 macOS Release，输出 `dist/Muli.app` 和 `dist/Muli-<版本>-<架构>.dmg`。默认复用钥匙串中的 `OwnClip Local Code Signing` 固定证书，先签名内嵌小组件再签名主应用。可通过 `MULI_SIGN_IDENTITY` 指定其他已有签名身份、通过 `MULI_ARCH=arm64` 或 `MULI_ARCH=x86_64` 指定架构。仅生成 App 时使用 `./build.sh --app-only`。如已配置 Developer ID Application 证书与公证钥匙串配置，指定 `MULI_SIGN_IDENTITY` 和 `MULI_NOTARY_PROFILE` 可生成经过 Apple 公证的 DMG。默认本地自签名包未经 Apple 公证。

## 交互与数据

- App 内点击年月跳转日期，左右滑动或点箭头切月，iPhone 和 iPad 长按年月回到今天，Mac 点击「今」回到今天。选中其他日期时，右上角「今」回到当天。在 iPhone 和 iPad 选中今天时，右上角「木历」打开设置。Mac 版通过右键菜单打开设置。
- 小组件内点箭头切月，点某日打开对应日期。点年月打开 App 的日期选择器，选择「今天」可让小组件一起回到当天。
- 系统日历和提醒事项只在设备上读取。两项授权相互独立，设置中可连接计划的提醒事项、按日历筛选事件。macOS 15 / iOS 18 及以上可展开重复提醒事项的计划日期，较早版本显示提醒事项实际到期日期。小组件共享的数据只有日期和颜色，App 内显示时间和标题。
- 小组件使用系统安排的刷新时机。圆点缓存覆盖当前月前后三个月，以及 App 正在查看的额外月份。浏览较远的月份时，在 App 打开该月即可生成对应圆点。
- 公历、农历和节气可离线浏览 1901–2100 年。节气使用 UTC+8，日程和「今天」按设备时区显示。
- 内置中国节日及纪念日、西方及国际节日，可离线查看。设置中的两个节日显示开关默认开启，适用于主日历和小组件。同一天的多个节日可在日期详情中查看。
- 中国大陆调休内置 2026、2027 年官方安排。木历打开时通过 [holiday-cn](https://github.com/NateScarlet/holiday-cn) 检查当年和下一年。成功获取的调休表保存到 App Group，供 App 和小组件离线使用。该数据源整理国务院办公厅公告，未公布的年份仅显示节日、节气和农历。

数据来源为[香港天文台公历与农历日期对照表](https://www.hko.gov.hk/tc/gts/time/conversion1_text.htm)、[2026 年放假调休通知](https://www.beijing.gov.cn/zhengce/zhengcefagui/202511/t20251104_4258873.html)和[2027 年放假调休通知](https://www.forestry.gov.cn/lyj/1/szxx/20261105/695102.html)。
