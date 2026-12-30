# QuickPowerButton(roothide)

电源弹窗液态玻璃：QuickPowerButton + 电池胶囊液态玻璃 + 电源弹窗液态玻璃合并版，thin arm64e

## 基本信息

- 包名：`com.sini.quickpowerbutton`
- 当前版本：`0.0.1-40`
- 架构：`iphoneos-arm64e`
- 依赖：`mobilesubstrate (>= 0.9.5000), firmware (>= 15.0)`
- 构建：GitHub Actions，Intel 免 brew（macos-15-intel）

## 功能

- 主插件为 QuickPowerButton 0.0.1-40。
- 合并电池胶囊液态玻璃与电源弹窗液态玻璃（主弹窗/确认框玻璃 + 动作行按钮胶囊）。
- 1~10 个按钮均显示玻璃。
- 与旧电池胶囊、电源弹窗玻璃、sini921 版及液态玻璃合并包冲突，安装时自动卸载旧包。

## 详细说明

电源弹窗液态玻璃：电源主弹窗/确认框液态玻璃 + 动作行按钮胶囊，thin arm64e

- QuickPowerButton 0.0.1-40（无源码，prebuilt/ 二进制原样打包）+ 电池胶囊液态玻璃（QPBatteryGlass）+ 电源弹窗液态玻璃（VitreuxPopupGlass）合并为一个插件，thin arm64e / RootHide。
- 源码：`QPBatteryGlass.m`（锁屏电池胶囊）+ `VitreuxPopupGlass.m`（电源主弹窗/确认框 + 动作行按钮胶囊），同一 dylib 两个 constructor。
- 插件名字、标识、版本号维持 QuickPowerButton 原版（QuickPowerButton(roothide) / com.sini.quickpowerbutton / 0.0.1-40），描述为电源弹窗液态玻璃；安装本包会自动卸载旧的电池胶囊、电源弹窗玻璃与液态玻璃合并包（Conflicts/Replaces）。
- CI：macos-15-intel 免 brew，codesign 代 ldid，scripts/pack-deb.sh 打包。
