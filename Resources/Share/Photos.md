# GymF1re 练后分享图素材

新版六款 3:4 练后分享卡（导出 `1440 × 1920` 高清 PNG）直接复用设计包中的原始图像与字体素材，随应用离线打包并在本地由原生 CoreGraphics + CoreText 动态合成。

| 样式 | 标识 | 原始底图素材 |
| --- | --- | --- |
| 液钛 | `titan` | `Art/titan.png` |
| 暗房 | `noir` | `Art/noir.png` |
| 火苗社 | `club` | `Art/club.png` |
| 远山 | `summit` | `Art/summit.png` |
| 肌理 | `atlas` | `Art/atlas.png` + `Art/plates.png`（按部位自动切换） |
| 晚风 | `dusk` | `Art/dusk.png` + `Art/lettering.png`（练肩日专属手写字） |

字体素材（`Fonts/*.woff`）随应用离线打包，运行时解码加载并由系统字体（PingFang SC / Songti SC）自动补充子集外汉字；字体许可详见 [FontLicenses.txt](FontLicenses.txt)。
