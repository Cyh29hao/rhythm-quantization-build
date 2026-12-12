# FPGA 电子琴：在线演示与算法论文

- [项目封面](https://cyh29hao.github.io/rhythm-quantization-build/)
- [01 电子琴试玩](https://cyh29hao.github.io/rhythm-quantization-build/#play)
- [02 节奏量化算法论文](https://cyh29hao.github.io/rhythm-quantization-build/#analysis)

## 从哪里开始

**01 试玩。** 先选曲谱，按 KEY2 开始录音，弹完再按一次。小星星、小蜜蜂和 Jingle Bells 的开头如果被识别，且节奏数据足够，会给录到的片段评分。可以单独听原样与量化回放，也可以在映射图中逐音核对。评分只存在于网页；量化程序不使用曲谱识别结果。

**02 论文。** 文章从相邻起音间隔出发，在对数域用动态规划求给定档数的最低拟合误差，再根据分界可靠性与误差收益决定采用几档。最后按原音序写回按住时长与空档。桌面左文右图，窄屏按节先读正文、再读对应图。音高和音序不变。

## 如何核对结果

| 证据 | 能说明什么 |
| --- | --- |
| 默认《小星星》模拟样例 | 42 个音、41 个起音间隔；采用 299 ms 与 594 ms 两个代表时长。可用同一段数据核对提取、拟合、选档和写回。 |
| 试玩时录下的演奏 | 02 会带入当前录音供查看；个别录音不能代表真实演奏的普遍分类准确率。 |
| [M5 实板验收归档](../deliverables/SW3-M5-board-accepted.zip) | 提供已验收的固件、构建与回归证据。重建、恢复或烧录请先读 [M5 中文维护手册](SW3_M5_BASELINE.md)。 |

02 中的浮点拟合图用于解释数学过程，实板判定使用定点运算。浏览器以合成音色试听，音色不能当作板载蜂鸣器的测量结果。部署测试覆盖桌面 1366 px 以及 320／390 px 的 Chromium 触屏模拟，不代替实体手机或 FPGA 的验收。

## 固定源码

- 网页源码：[单文件 HTML，固定版本](https://github.com/Cyh29hao/rhythm-quantization-build/blob/770a825061152be69ec6ba2a290c4d297a17987f/index.html)
- 网页 HTML SHA-256：`48df0cb9a6c616ca0f9da4f7391b37be29553ae42be5a31b6c9a7f0376fdee96`
- GitHub Pages 发布源：`gh-pages/index.html`。在线地址随站点更新，复现这一版请使用上面的固定提交。
- 实验演进与候选算法另见[研究仓库](https://github.com/Cyh29hao/rhythm-quantization-lab)。网页更新不改变验收固件，也不将研究候选并入实板基线。
