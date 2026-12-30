# LiquidGlassMerge

液态玻璃合并：QuickPowerButton 0.0.1-40（无源码，prebuilt/ 二进制原样打包）+ 电池胶囊液态玻璃（QPBatteryGlass）+ 电源弹窗液态玻璃（VitreuxPopupGlass）合并为一个插件，thin arm64e / RootHide。

- 源码：`QPBatteryGlass.m`（锁屏电池胶囊）+ `VitreuxPopupGlass.m`（电源主弹窗/确认框 + 动作行按钮胶囊），同一 dylib 两个 constructor。
- 安装本包会自动卸载旧的三个包（Conflicts/Replaces）。
- CI：macos-15-intel 免 brew，codesign 代 ldid，scripts/pack-deb.sh 打包。
