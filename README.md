# Rhythm Quantization Build Runner

Private control plane for building the public Cyh29hao/rhythm-quantization-lab project with Lattice Diamond 3.14 on the owner's Windows PC.

## Current board-accepted baseline: SW3-M5 (2026-12-10)

Use the [M5 maintenance record](docs/SW3_M5_BASELINE.md) for the accepted image, source archive, validation evidence, and rebuild procedure. The owner confirmed the result on the physical board after programming. The QR50 workflow below is historical; running it does **not** reproduce M5.

## Historical QR50 build baseline (2026-12-10)

Use the exact [verified build commit](https://github.com/Cyh29hao/rhythm-quantization-build/commit/657ea702fd2454c8cbd1029e9715b63e4724eea4) on `qr50-board-v2-20261210`, [successful Diamond run 48365112547](https://github.com/Cyh29hao/rhythm-quantization-build/actions/runs/48365112547), and [artifact 16313448676](https://github.com/Cyh29hao/rhythm-quantization-build/actions/runs/48365112547/artifacts/16313448676). The validated fitter and display adapter passed the [core/oracle run](https://github.com/Cyh29hao/rhythm-quantization-lab/actions/runs/48355934805) and [system test run](https://github.com/Cyh29hao/rhythm-quantization-build/actions/runs/48364236871), respectively. The latter job also ran the unadapted inputs, so its overall red status is not the result of the five adapter-equipped benches.

- Final device fit: 3736/4320 LUT4, 10/10 EBR; 12 MHz setup and hold errors: 0.
- JEDEC SHA-256: `09b9f2761130ceb3d1041f0ca744c6a21b3df7c2742afbb5b19f69990151e7e8`.
- Artifact ZIP SHA-256: `a241eca4e56564631f2ce9541a69cfa07c903324909c37dc7a12d9f0fa4095b2`.
- No physical acceptance is recorded for this specific QR50 image; the later M5 baseline is the one accepted on the board.

The separate main-pipeline [run 48366381720](https://github.com/Cyh29hao/rhythm-quantization-build/actions/runs/48366381720) completed simulation and Diamond but failed GitHub artifact upload due to an artifact-name error; its output is **not the accepted binary**. Do not substitute it for the pinned successful run or merge the experimental branches as a group. Preserve them as reproducibility records.

## Current machine connection

- Windows self-hosted runner is registered as DESKTOP-BSM6IMQ.
- Diamond 3.14 CLI was found at C:\lscc\diamond\3.14\bin\nt64\pnmainc.exe.
- The pnmainc.exe Tcl smoke test passed in Actions run 48354711549.
- The current interactive runner works while its PowerShell .\run.cmd window remains open. A Windows service is optional and can be configured after the first full project build.

## Legacy main-branch QR50 workflow (does not build M5)

The workflow SW3 QR50 full GHDL and Diamond build now:

1. Clones and pins the current public research repository commit.
2. Reconstructs the checked-in Lab 5 project archive and verifies its SHA-256.
3. Materializes the canonical NOBP source, regenerates the banked-EBR and exact QR50 candidate, and verifies the expected QR50 RTL SHA-256.
4. Runs the Q16 reference, 70 seeded RTL/oracle recordings, and all six project GHDL integration benches on Ubuntu.
5. Transfers that exact validated project to the Windows self-hosted runner.
6. Runs Diamond Synthesis, Translate, Map, PAR, PARTrace and JEDEC export through Tcl.
7. Parses the actual MRP/TWR reports. Acceptance requires LUT4 <= 4,320, EBR <= 10, zero setup/hold errors at 12 MHz, and a fresh JEDEC.
8. Attempts to upload reports and publish a private prerelease. The cited main run failed in the upload step; its Release step did not run.

The Diamond Tcl sequence follows the Lattice Diamond 3.14 User Guide's command-line project flow:
https://www.latticesemi.com/-/media/LatticeSemi/Documents/UserManuals/1D3/Diamond_3_14_User_Guide.ashx?document_id=54422

## Safety / acceptance boundaries

- This runner is attached only to this private repository. There is no pull_request trigger.
- The workflow never programs or erases the physical FPGA.
- A successful software/GHDL/Diamond build is not a physical-board pass. Programming, Verify, and listening remain the user's explicit hardware-acceptance step.
- For a later experiment, roll back first to the accepted M5 image. The eight-LED/common-grid image is an older recovery option.
- Do not commit Diamond license files, license keys, runner registration tokens, or local secrets.

## How to operate

For now, keep the PowerShell window running .\run.cmd open. A push to main or a manual workflow dispatch starts the pipeline. This starts the legacy QR50 build, not an M5 rebuild. For M5 use the isolated rebuild in the maintenance record.

Once the first full build has completed successfully, the Windows runner can optionally be installed as a service so it starts automatically with Windows. This is not required for the current build.
