# LiquidGlassMerge

液态玻璃合并：电池胶囊液态玻璃（QPBatteryGlass）+ 电源弹窗液态玻璃（VitreuxPopupGlass）合并为一个插件，thin arm64e / RootHide。

- 源码：`QPBatteryGlass.m`（锁屏电池胶囊）+ `VitreuxPopupGlass.m`（电源主弹窗/确认框 + 动作行按钮胶囊），同一 dylib 两个 constructor。
- 安装本包会自动卸载旧的两个包（Conflicts/Replaces）。
- CI：macos-15-intel 免 brew，codesign 代 ldid，scripts/pack-deb.sh 打包。
