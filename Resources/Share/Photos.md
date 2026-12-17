# GymF1re 练后分享图素材

新版六款 3:4 练后分享卡（导出 `1440 × 1920` 高清 PNG）直接复用设计包中的原始图像与字体素材，随应用离线打包并在本地由原生 CoreGraphics + CoreText 动态合成。

| 样式 | 标识 | 原始底图素材 |
| --- | --- | --- |
| 液钛 | `titan` | `Art/titan.png` |
| 暗房 | `noir` | `Art/noir.png` |
| 火苗社 | `club` | `Art/club.png` |
| 远山 | `summit` | `Art/summit.png` |
| 肌理 | `atlas` | `Art/atlas.png` + `Art/plates.png`（按部位自动切换） |
| 晚风 | `dusk` | `Art/dusk.png` + `Art/lettering.png`（练肩日）/ `Art/lettering-chest.png`（练胸日）/ `Art/lettering-back.png`（练背日） |

字体素材（`Fonts/*.woff`，含 13 份原始设计包字体与 4 份 `HanExt`/`HanBExt`/`SongExt`/`SongBExt` Noto CJK 扩展子集，完整覆盖 101 个动作库汉字与界面文案）随应用离线打包，运行时按「原设计包子集 → 同字体扩展子集 → 系统字体（PingFang SC / Songti SC）」顺序解析字形；字体许可详见 [FontLicenses.txt](FontLicenses.txt)。
