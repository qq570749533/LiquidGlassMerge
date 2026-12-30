# QuickPowerButton(roothide)

电源弹窗液态玻璃：电源主弹窗/确认框液态玻璃 + 动作行按钮胶囊，thin arm64e

- QuickPowerButton 0.0.1-40（无源码，prebuilt/ 二进制原样打包）+ 电池胶囊液态玻璃（QPBatteryGlass）+ 电源弹窗液态玻璃（VitreuxPopupGlass）合并为一个插件，thin arm64e / RootHide。
- 源码：`QPBatteryGlass.m`（锁屏电池胶囊）+ `VitreuxPopupGlass.m`（电源主弹窗/确认框 + 动作行按钮胶囊），同一 dylib 两个 constructor。
- 插件名字、标识、版本号维持 QuickPowerButton 原版（QuickPowerButton(roothide) / com.sini.quickpowerbutton / 0.0.1-40），描述为电源弹窗液态玻璃；安装本包会自动卸载旧的电池胶囊、电源弹窗玻璃与液态玻璃合并包（Conflicts/Replaces）。
- CI：macos-15-intel 免 brew，codesign 代 ldid，scripts/pack-deb.sh 打包。
