# 键盘统计

一款常驻菜单栏的 macOS App，统计你每天按了多少次键，并用键盘热力图展示哪些键用得最多。

![主窗口，图中为示例数据](docs/main-window.png)

## 功能

- **键盘热力图**：按得越多颜色越深，鼠标悬停可看次数。点一个键，可单独看它的趋势和相关组合键。
- **多种配列**：内置 23 种，包括 60%、65%、75%、87 键、Planck、Corne、Lily58、Glove80 等。能自动识别的键盘会直接切换，其余可在设置里手动选择。
- **时间范围**：按日、周、月或全部查看，并与上一段时间对比。
- **排行**：常用字母和常用组合键。
- **按 App 筛选**：单独看在某个 App 里的按键情况。
- **菜单栏计数**：随时看到今天的按键次数，也可以暂停统计。
- **外观**：三种热力图配色，深浅色跟随系统。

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

## 添加配列

每种配列是 `Resources/Layouts/` 里的一个 JSON 文件：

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
| `Resources/Layouts` | 键盘配列 |
| `design` | 界面设计稿 |

## 配列数据来源

- 60%、65%、75%、直列、分体和 Reviung 系列转换自 [ZMK](https://github.com/zmkfirmware/zmk)，使用 MIT 协议，版权说明见 [Resources/Licenses/ZMK.txt](Resources/Licenses/ZMK.txt)。
- OwLab Spring 的坐标整理自 [VIA](https://github.com/the-via/keyboards) 的键盘定义，该仓库使用 GPL-3.0 协议。
- 标准 87 键按通用尺寸编写。
