#!/usr/bin/env python3
"""Run all six Lab 5 GHDL benches on an isolated copy with current SW3 expectations.

The original controller bench contains fixed-grid SW3 expected values. The
historical project regression recalculates only those assertions using the
committed floating-point oracle. This port preserves that adaptation and
invokes GHDL directly so it runs on the Ubuntu build worker.
"""
from __future__ import annotations

import argparse
import difflib
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

BENCH = Path("sim/tb_original_replay.vhd")
BENCHES = [
    "tb_lab5_basic",
    "tb_lab5_recording",
    "tb_lab5_response",
    "tb_take_memory",
    "tb_original_replay",
    "tb_rhythm_fit",
]
RTL_ORDER = [
    "key_debounce",
    "matrix_scan",
    "seg7_decode",
    "tone_square",
    "take_memory",
    "rhythm_fit",
    "piano_control",
    "lab5_top",
]


def direction(original: int, adjusted: int) -> str:
    if adjusted < original:
        return "C_SHORTER"
    if adjusted > original:
        return "C_LONGER"
    return "C_EQUAL"


def adapt_controller_bench(original: str, oracle) -> str:
    fixture_start = original.index("-- A/B/A: Lightly Row opening")
    fixture_end = original.index("cycle(record_command => '1');\n\t\tcycle(lift", fixture_start)
    events = [
        tuple(map(int, event))
        for event in re.findall(
            r"record_event\((\d+), (\d+), (\d+)\);",
            original[fixture_start:fixture_end],
        )
    ]
    pitches, holds, rests = map(list, zip(*events))
    if holds != oracle.C_PHRASE_HOLD or rests != oracle.C_PHRASE_REST:
        raise ValueError("Controller fixture no longer matches archived C_PHRASE oracle")

    fit = oracle.quantize_recording(holds, rests)
    if not fit["timing_changed"]:
        raise ValueError("Archived controller fixture no longer exercises SW3 timing changes")

    expectations = []
    for i, (pitch, hold, rest) in enumerate(
        zip(pitches, fit["hold_output"], fit["rest_output"])
    ):
        hold_led = direction(holds[i], hold)
        gap_led = direction(rests[i], rest) if i + 1 < len(events) else "C_NO_GAP"
        expectations.append(
            f"\t\texpect_rhythm_span({pitch}, {hold} * C_MS_CYCLES, {hold_led}, {gap_led});\n"
        )
        if rest:
            expectations.append(
                f"\t\texpect_rhythm_span(0, {rest} * C_MS_CYCLES, {hold_led}, {gap_led});\n"
            )

    conditioned_start = original.index("-- The current replay keeps its selected mode.", fixture_end)
    prelude = "\t\twait_for_rhythm;\n"
    start = original.index(prelude, conditioned_start) + len(prelude)
    end = original.index("\t\texpect_end;", start)
    previous = original[start:end]
    if len(previous.splitlines()) != len(expectations) or not all(
        line.lstrip().startswith("expect_rhythm_span(") for line in previous.splitlines()
    ):
        raise ValueError("Former grid expectations have changed shape")

    updated = original[:start] + "".join(expectations) + original[end:]
    updated = updated.replace("190 ms best grid", "independent Hold/Rest quantization", 1)
    updated = updated.replace("cannot estimate a grid", "has too few samples", 1)
    updated = updated.replace(
        "An exact take can select a valid grid without changing any timing.",
        "A two-note take passes through without changing any timing.",
        1,
    )
    return updated


def run(
    command: list[str],
    cwd: Path,
    log_path: Path,
    timeout: int,
    require_pass: bool = False,
) -> None:
    print("$ " + " ".join(command), flush=True)
    result = subprocess.run(
        command,
        cwd=cwd,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        timeout=timeout,
        check=False,
    )
    log_path.write_text(result.stdout, encoding="utf-8")
    print(result.stdout, end="" if result.stdout.endswith("\n") else "\n", flush=True)
    if result.returncode != 0:
        raise RuntimeError(f"Command failed ({result.returncode}); see {log_path}")
    if require_pass and "PASS:" not in result.stdout:
        raise RuntimeError(f"PASS marker missing; see {log_path}")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--project-root", required=True, type=Path)
    parser.add_argument("--log-dir", required=True, type=Path)
    parser.add_argument("--ghdl", default="ghdl")
    parser.add_argument("--timeout-seconds", type=int, default=480)
    parser.add_argument("--show-diff", action="store_true")
    args = parser.parse_args()

    project = args.project_root.resolve()
    log_dir = args.log_dir.resolve()
    log_dir.mkdir(parents=True, exist_ok=True)
    oracle_dir = project / "evidence" / "sw3-nonuniform" / "research"
    sys.path.insert(0, str(oracle_dir))
    import sw3_nonuniform_oracle as oracle  # type: ignore

    original = (project / BENCH).read_text(encoding="utf-8")
    adapted = adapt_controller_bench(original, oracle)
    if args.show_diff:
        print(
            "".join(
                difflib.unified_diff(
                    original.splitlines(keepends=True),
                    adapted.splitlines(keepends=True),
                    str(BENCH),
                    "temporary " + str(BENCH),
                )
            ),
            end="",
        )
        return

    print("GHDL six-bench regression: isolated source copy; tracked RTL/testbenches remain unchanged.")
    print("Only obsolete fixed-grid SW3 assertions in tb_original_replay are recalculated from the oracle.")
    with tempfile.TemporaryDirectory(prefix="lab5-sw3-sixbench-") as temporary:
        work = Path(temporary)
        for directory in ("rtl", "sim"):
            target = work / directory
            target.mkdir()
            for source in (project / directory).glob("*.vhd"):
                shutil.copyfile(source, target / source.name)
        (work / BENCH).write_text(adapted, encoding="utf-8")

        sources = [f"rtl/{name}.vhd" for name in RTL_ORDER]
        benches = [f"sim/{name}.vhd" for name in BENCHES]
        run(
            [args.ghdl, "-a", "--std=93", *sources, *benches],
            work,
            log_dir / "analyze.log",
            args.timeout_seconds,
        )
        for bench in BENCHES:
            run(
                [args.ghdl, "-r", "--std=93", bench, "--assert-level=error"],
                work,
                log_dir / f"{bench}.log",
                args.timeout_seconds,
                require_pass=True,
            )

    (log_dir / "SUMMARY.txt").write_text(
        "PASS: all six Lab 5 GHDL integration benches completed.\n"
        "The tracked tb_original_replay.vhd was not modified; an isolated copy "
        "used the archived oracle to refresh only obsolete fixed-grid SW3 expectations.\n",
        encoding="utf-8",
    )
    print("GHDL_SIX_BENCH_PASS", flush=True)


if __name__ == "__main__":
    main()
