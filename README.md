# 节奏量化 FPGA｜构建与归档

## 在线试玩与算法论文

- [在线试玩电子琴（01）](https://cyh29hao.github.io/rhythm-quantization-build/#play)：键盘或触屏演奏，录音、评分和原样／量化回放。
- [阅读图解算法论文（02）](https://cyh29hao.github.io/rhythm-quantization-build/#analysis)：从起音间隔、动态规划和选档判据，读到时序重构及 FPGA 验证。
- [网页版本与复现说明](docs/SW3_WEB_EXHIBIT.md)：记录示例、网页源码和实板证据的对应关系。

## 已经实板验收的 SW3-M5

[**下载 M5 完整工程 ZIP**](deliverables/SW3-M5-board-accepted.zip) · 原验收交付包，含 VHDL、GHDL 测试与证据、唯一 JEDEC。

ZIP SHA-256：`8bc78102a922a30848d423642dc3f4a4e3f99e6b5b7995a3044d57116a172345`。

[**M5 中文维护手册**](docs/SW3_M5_BASELINE.md)是恢复、重建和继续开发的入口。它记录了验收通过的源码和 JEDEC 校验值，以及仿真、构建、上板三类证据。只想恢复 M5，直接用手册锁定的原 JEDEC，不必重跑综合；要修改源码，按手册在独立目录重建。

**这里的旧 QR50 工作流不生成 M5。** 算法从哪里来、相同拍子怎样对齐，见[公开研究仓库中文首页](https://github.com/Cyh29hao/rhythm-quantization-lab/blob/main/README.md)。

## 历史版本：QR50

- 已核验的[源码快照](https://github.com/Cyh29hao/rhythm-quantization-build/commit/657ea702fd2454c8cbd1029e9715b63e4724eea4)位于 `qr50-board-v2-20261210`；对应[成功的 Diamond 构建 48365112547](https://github.com/Cyh29hao/rhythm-quantization-build/actions/runs/48365112547)和[归档产物 16313448676](https://github.com/Cyh29hao/rhythm-quantization-build/actions/runs/48365112547/artifacts/16313448676)。
- [核心与参考模型回归](https://github.com/Cyh29hao/rhythm-quantization-lab/actions/runs/48355934805)通过。[系统回归](https://github.com/Cyh29hao/rhythm-quantization-build/actions/runs/48364236871)中，加入显示端口适配的五项测试通过；该次运行也包含未适配输入，不能只看整体失败状态。
- 器件占用：3736/4320 LUT4、10/10 EBR；12 MHz 无建立或保持时间违规。这个 QR50 映像没有实板验收记录；后来验收通过的是 M5。
- QR50 的 JEDEC SHA-256：`09b9f2761130ceb3d1041f0ca744c6a21b3df7c2742afbb5b19f69990151e7e8`
- QR50 的归档 ZIP SHA-256：`a241eca4e56564631f2ce9541a69cfa07c903324909c37dc7a12d9f0fa4095b2`

另一次 [48366381720](https://github.com/Cyh29hao/rhythm-quantization-build/actions/runs/48366381720)完成了仿真和 Diamond 构建，但上传因产物名出错，不是上述归档来源。保留实验分支供追溯，不整组并入主线。

## 旧构建流程与运行机

旧工作流先锁定公开仓库提交、还原项目并校验哈希，再生成规定的 QR50 RTL，在 Ubuntu 运行参考模型及 GHDL 测试。随后交给 Windows 自托管运行机，用 Diamond 依次跑综合、转换、映射、布局布线、时序分析和 JEDEC 导出，读取 MRP/TWR 报告检查资源与时序。它只构建，不擦写或烧录板子。

- 原运行机：`DESKTOP-BSM6IMQ`，已记录的 Diamond 命令行入口为 `C:\lscc\diamond\3.14\bin\nt64\pnmainc.exe`，Tcl 冒烟测试见 [48354711549](https://github.com/Cyh29hao/rhythm-quantization-build/actions/runs/48354711549)。
- 要跑旧流程，先确认运行机的 `.\run.cmd` 正在运行，再按现有工作流触发。**要重建 M5，不走这个入口。**
- 源码、仿真、时序、编程验证、实板听感分开记录。后续候选优先回退到已验收的 M5；八灯共同网格是更早的恢复选项。不要提交许可证、注册令牌和本机密钥。
