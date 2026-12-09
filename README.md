# Rhythm Quantization Build Runner

Private control plane for building the public Cyh29hao/rhythm-quantization-lab project with Lattice Diamond 3.14 on the owner's Windows PC.

## Current machine connection

- Windows self-hosted runner is registered as DESKTOP-BSM6IMQ.
- Diamond 3.14 CLI was found at C:\lscc\diamond\3.14\bin\nt64\pnmainc.exe.
- The pnmainc.exe Tcl smoke test passed in Actions run 48354711549.
- The current interactive runner works while its PowerShell .\run.cmd window remains open. A Windows service is optional and can be configured after the first full project build.

## Full build workflow

The workflow SW3 QR50 full GHDL and Diamond build now:

1. Clones and pins the current public research repository commit.
2. Reconstructs the checked-in Lab 5 project archive and verifies its SHA-256.
3. Materializes the canonical NOBP source, regenerates the banked-EBR and exact QR50 candidate, and verifies the expected QR50 RTL SHA-256.
4. Runs the Q16 reference, 70 seeded RTL/oracle recordings, and all six project GHDL integration benches on Ubuntu.
5. Transfers that exact validated project to the Windows self-hosted runner.
6. Runs Diamond Synthesis, Translate, Map, PAR, PARTrace and JEDEC export through Tcl.
7. Parses the actual MRP/TWR reports. Acceptance requires LUT4 <= 4,320, EBR <= 10, zero setup/hold errors at 12 MHz, and a fresh JEDEC.
8. Uploads the reports and, only after all gates pass, publishes a private prerelease containing the JEDEC and full project ZIP.

The Diamond Tcl sequence follows the Lattice Diamond 3.14 User Guide's command-line project flow:
https://www.latticesemi.com/-/media/LatticeSemi/Documents/UserManuals/1D3/Diamond_3_14_User_Guide.ashx?document_id=54422

## Safety / acceptance boundaries

- This runner is attached only to this private repository. There is no pull_request trigger.
- The workflow never programs or erases the physical FPGA.
- A successful software/GHDL/Diamond build is not a physical-board pass. Programming, Verify, and listening remain the user's explicit hardware-acceptance step.
- The known-good eight-LED/common-grid image remains the rollback baseline.
- Do not commit Diamond license files, license keys, runner registration tokens, or local secrets.

## How to operate

For now, keep the PowerShell window running .\run.cmd open. A push to main or a manual workflow dispatch starts the pipeline. No additional local command is required for each build.

Once the first full build has completed successfully, the Windows runner can optionally be installed as a service so it starts automatically with Windows. This is not required for the current build.
