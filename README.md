# <img src="Resources/Icons/C-355.svg" alt="" width="56" align="center"> 键盘统计

一款常驻菜单栏的 macOS App，统计你每天按了多少次键，并用**和你手上那把键盘布局一致**的热力图，展示哪些键用得最多。

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/main-window-dark.png">
  <img src="docs/main-window.png" alt="键盘统计主窗口">
</picture>

按下一个键，它会亮起来，颜色、总数和常用字母的排名随之变化：

![边打字边变化的热力图和排行](docs/demo.gif)

> 本页截图均为示例数据。动图是按 App 界面制作的演示，一天的变化已加速。

## 键盘配列

很多键盘统计工具只画一种标准键盘。这里收录了约 3,000 把键盘、2,300 多种布局，倾斜、直列、左右分体都按键的位置和角度画出来。

| | |
|:---:|:---:|
| ![OwLab Spring](docs/layouts/owlab-spring.png)<br>OwLab Spring（Alice 类） | ![标准 87 键](docs/layouts/tkl-87.png)<br>标准 87 键 |
| ![75%](docs/layouts/75-ansi.png)<br>75% | ![60%](docs/layouts/60-ansi.png)<br>60% |
| ![Corne](docs/layouts/corne-6.png)<br>Corne | ![Planck](docs/layouts/planck.png)<br>Planck |
| ![Glove80](docs/layouts/glove80.png)<br>Glove80 | ![Kyria](docs/layouts/kyria.png)<br>Kyria |
| ![ProjectKB Alice](docs/layouts/projectkb-alice.png)<br>ProjectKB Alice | ![Keychron Q6](docs/layouts/keychron-q6.png)<br>Keychron Q6 |
| ![Redox](docs/layouts/redox.png)<br>Redox | ![Kinesis Advantage360](docs/layouts/advantage360.png)<br>Kinesis Advantage360 |

- **自动识别**：插上键盘就会切换到对应布局，拔掉后切回。目前能识别 2,300 多个键盘型号编号，认不出时显示标准 87 键。
- **手动选择**：在“设置 → 键盘配列”里按名称或厂商搜索，选择会记住。
- **换配列不影响数据**：统计按键码保存，换配列只改变显示方式。
- **不在图上的键也照样计数**：会列在键盘下方，例如用 Fn 组合打出的方向键。

<img src="docs/keyboard-picker.png" alt="搜索键盘配列" width="420">

几点说明：

- 键盘按出厂默认键位显示。如果你改过键，次数仍然准确，只是会显示在默认位置上。
- 布局由脚本批量转换，没有逐把核对，个别键盘可能有偏差。
- 有些不同型号的键盘共用同一个编号，布局又不一样，这时不会自动猜，需要手动选择。

## 功能

### 键盘热力图

- 按得越多颜色越深，颜色连续变化，不分档。
- 鼠标悬停可看某个键的次数；主窗口打开时，按下的键会亮一下。
- 点一个键，只看它：次数、随时间的变化，以及包含它的组合键。按 Esc 或点空白处返回。

### 时间与趋势

- 按日、周、月或全部查看，可以往前翻。
- 与上一段时间对比。今天还没过完时，只和昨天的同一时间比。
- 查看一天中哪些小时、一段时间里哪几天按键最多。

### 排行

- **常用字母**：用得最多的字母和次数。
- **全部按键**：按字母、数字和符号、空格和功能键分栏查看次数和占比，还能看到哪些键没用过。
- **常用组合键**：⌘C、⌘Tab、⇧1 等，常见的会注明用途，例如“复制”“切换 App”。

<img src="docs/all-keys.png" alt="全部按键的次数和占比" width="720">

### 按 App 查看

在右上角选一个 App，热力图、趋势和排行都只统计在这个 App 里的按键。

### 菜单栏

- 默认显示图标和今日次数，也可以只显示图标，点开菜单查看次数。
- 可以暂停和继续统计，暂停状态重启后仍会保留。
- 关闭主窗口后，Dock 图标随之隐藏，统计继续。

### 外观与设置

- 三种热力图配色：莓红、靛蓝、青绿。程序坞和 ⌘Tab 里的图标跟随配色，“应用程序”里固定为莓红。
- 深浅色跟随系统；系统开启“减弱动态效果”时不播放动画。
- 可设为开机启动。

## 隐私

键盘统计需要“输入监控”权限，才能在你使用其他 App 时计数。

- 只保存每小时、每个 App 里各个按键和组合键的**次数**。
- 不保存输入的内容、按键顺序或每次按键的时间。
- 不联网，数据只存在这台 Mac 上：
  `~/Library/Application Support/io.github.toenola.keyboard-statistics/stats.sqlite`
- 可以随时在设置里清空全部数据。

## 统计规则

- 长按一个键只算 1 次。
- ⌘、⌃、⌥ 加任意键算组合键。⇧ 加字母只是大写，不算；⇧ 加其他键（如 ⇧1、⇧Tab）算。
- 组合键里的每个键也会各自计数，例如按一次 ⌘C，⌘ 和 C 各加 1。
- 键盘上有两颗相同的键时（如左右空格），它们发出的信号一样，因此显示合计次数。
- Fn 和切换层的键通常不会传给 Mac，无法统计。
- 当前配列上没有的键照样计数，会列在键盘下方。

## 安装

安装包支持 Apple 芯片的 Mac，需要 macOS 14 或更高版本。Intel Mac 请[自己编译](#自己编译)，尚未经真机测试。

1. 从 [GitHub Releases](https://github.com/toenola/keyboard-statistics/releases) 下载并打开 DMG，把“键盘统计”拖进“应用程序”。
2. 首次打开如果被拦截，确认下载来源后，前往“系统设置 → 隐私与安全性”，点“仍要打开”。
3. 按提示开启“输入监控”，开始统计。

因为没有购买苹果开发者账号，App 未经苹果公证。不放心的话，可以先看源码，或按下面的步骤自己编译。

更新时退出旧版，用新版替换“应用程序”里的旧版，可能需要再放行一次。

## 自己编译

需要 macOS 14 或更高版本，以及 Swift 6.3（安装 Xcode 或 Command Line Tools 均可）。没有第三方依赖。

1. 打开“钥匙串访问”，在菜单中选择“证书助理 → 创建证书”。名称填 `Keyboard Statistics Local Signing`，身份类型选“自签名根证书”，证书类型选“代码签名”。用固定的证书签名，更新 App 后就不用重新授权。
2. 编译并打包：

   ```bash
   scripts/build-app.sh
   ```

3. 把 `build/键盘统计.app` 拖到“应用程序”，打开后按提示开启“输入监控”。

运行自动检查：

```bash
swift build
.build/debug/StatsCoreChecks
```

## 键盘数据

`Resources/keyboards.sqlite` 由脚本从 QMK 和 VIA 的键盘定义生成。更新时先下载这两个仓库，再运行：

```bash
python3 scripts/import-layouts.py <qmk_firmware 目录> <via keyboards 目录> Resources/keyboards.sqlite
```

只收录 26 个字母齐全的键盘，数字小键盘和宏键盘不收。

也可以手动添加配列。每种配列是 `Resources/Layouts/` 里的一个 JSON 文件：

```json
{
  "name": "我的键盘",
  "devices": ["1234:5678"],
  "keys": [
    {"code": 53, "x": 0, "y": 0, "w": 1, "r": 0}
  ]
}
```

- `devices`：键盘的“厂商编号:产品编号”，十六进制大写，用于自动识别；不需要时留空数组。
- `code`：macOS 键码。无法统计的键填 `63`。左右两侧都有的修饰键统一填左侧键码：⌘ `55`、⇧ `56`、⌥ `58`、⌃ `59`。
- `x`、`y`、`w`、`h`：位置和大小，以一颗普通键为 1；`h` 可省略，默认为 1。
- `r`：绕原点 (0, 0) 旋转的角度，顺时针为正。`x`、`y` 是旋转前的坐标。

## 目录

| 目录 | 内容 |
|---|---|
| `Sources/StatsCore` | 计数规则、存储、查询和配列读取 |
| `Sources/KeyboardStatistics` | 界面、按键监听和键盘识别 |
| `Sources/StatsCoreChecks` | 自动检查 |
| `Resources/Layouts` | 常用配列 |
| `Resources/keyboards.sqlite` | 从 QMK 和 VIA 转换的键盘数据 |
| `scripts` | 打包和键盘数据转换 |
| `design` | 界面设计稿 |

## 开源协议

本项目使用 [GPL-3.0](LICENSE) 协议。你可以使用、修改和再发布，再发布时需要以同样的协议公开源代码。

配列数据来源：

- 约 3,000 把键盘转换自 [QMK Firmware](https://github.com/qmk/qmk_firmware)（以 GPL-2.0-or-later 为主）和 [VIA](https://github.com/the-via/keyboards)（GPL-3.0），版本和修改说明见 [NOTICE.txt](Resources/Licenses/NOTICE.txt)。
- 60%、65%、75%、直列、分体和 Reviung 系列转换自 [ZMK](https://github.com/zmkfirmware/zmk)，使用 MIT 协议，版权说明见 [Resources/Licenses/ZMK.txt](Resources/Licenses/ZMK.txt)。
- 标准 87 键按通用尺寸编写。
