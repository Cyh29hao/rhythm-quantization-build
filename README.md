# Rhythm Quantization Build Runner

This private repository is the control plane for running Lattice Diamond 3.14 on the owner's Windows PC through a GitHub Actions self-hosted runner.

## Safety boundaries

- The runner is attached to this **private** repository, not the public research repository.
- Workflows run only on pushes to `main` or an explicit manual dispatch. There is no `pull_request` trigger.
- Do not grant write access to people who should not be able to execute code on the Windows host.
- The workflow never programs or erases the physical FPGA. It only runs software checks/builds and stores reports/JEDEC artifacts.
- Never commit Diamond license files, license keys, runner registration tokens, or local secrets.

## Bootstrap status

The first workflow is deliberately a **CLI smoke test**, not a project build. It checks that the Windows runner can locate and start Diamond's command-line Tcl shell (`pnmainc.exe`) and execute a small Tcl script.

The smoke test does not prove that a project can synthesize, fit, route, meet timing, or export a JEDEC. Those checks will be added only after the exact project snapshot and local Diamond installation are confirmed.

## Expected runner

- OS: Windows x64
- Default labels: `self-hosted`, `Windows`, `X64`
- Diamond: Lattice Diamond 3.14
- Optional environment variable: `DIAMOND_ROOT` (installation root; auto-discovery is attempted if unset)

## Planned build pipeline

1. Retrieve a pinned source snapshot from `Cyh29hao/rhythm-quantization-lab`.
2. Verify the source manifest and hashes.
3. Run the complete GHDL regression.
4. Invoke Diamond in batch mode through Tcl.
5. Parse mapping, place-and-route and timing reports against the project's explicit acceptance limits.
6. Export and hash the JEDEC only after all software/build gates pass.
7. Upload reports and JEDEC as workflow artifacts for review.

No candidate is board-approved merely because a workflow succeeds. Physical programming and listening remain a separate user-controlled acceptance step.
