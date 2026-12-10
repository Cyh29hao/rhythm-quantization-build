#!/usr/bin/env bash
# Keep all existing tests, but isolate the core cases so a single host timeout
# cannot hide which portion of the regression reached the assertions.
set -euo pipefail
grep -q '^python tier/make_core_bench.py stage/candidate/sim/tb_rhythm_fit.vhd$' tier/simulate.sh
sed -n '1,/^mkdir -p simulation$/p' tier/simulate.sh > /tmp/qr50-tier-prepare.sh
mkdir -p simulation
bash /tmp/qr50-tier-prepare.sh | tee simulation/preparation.log
python - <<'PY'
from pathlib import Path
p=Path('stage/candidate/sim/tb_rhythm_fit.vhd')
s=p.read_text()
a=s.index('\t\tcheck_take(C_PHRASE,')
b=s.index('\t\tcheck_take((',a)
rows=[]
cursor=b
for line in s[b:].splitlines(keepends=True):
    if not line.lstrip().startswith('check_take('): break
    rows.append(line.rstrip('\n'))
    cursor+=len(line)
e=cursor
assert len(rows)==104 and all('check_take' in x for x in rows)
# Original bench setup, its original assertions, plus the ten new directed cases.
chunks=[s[:b]+'\n'.join(rows[:10])+'\n'+s[e:]]
# Independently reset the fitter for each extra seed group; keep the assertions
# for each input and the exact same expected values, with diagnostic milestones.
for i in range(10,104,24):
    seq=[]
    for index,line in enumerate(rows[i:i+24],i+1):
        seq.append(line)
        if (index-i)%6 == 0:
            seq.append(f'\t\treport "Verified generated case {index}" severity note;')
    chunks.append(s[:a]+'\n'.join(seq)+'\n'+s[e:])
for i,t in enumerate(chunks):
    n=f'tb_rhythm_fit_{i}'
    assert 'entity tb_rhythm_fit is' in t and 'architecture test of tb_rhythm_fit is' in t
    p.with_name(n+'.vhd').write_text(t.replace('tb_rhythm_fit',n))
print(f'Split {len(rows)} generated core cases into {len(chunks)} executable benches.')
PY
(
  cd stage/candidate
  sources=(key_debounce matrix_scan seg7_decode tone_square take_memory rhythm_fit piano_control lab5_top)
  benches=(tb_lab5_basic tb_lab5_recording tb_lab5_response tb_take_memory tb_original_replay tb_rhythm_fit_0 tb_rhythm_fit_1 tb_rhythm_fit_2 tb_rhythm_fit_3 tb_rhythm_fit_4)
  args=()
  for f in "${sources[@]}"; do args+=("rtl/$f.vhd"); done
  for f in "${benches[@]}"; do args+=("sim/$f.vhd"); done
  ghdl-llvm -a --std=93 "${args[@]}"
  for f in "${benches[@]}"; do
    echo "Running $f"
    ghdl-llvm -e --std=93 "$f"
    timeout 420s ghdl-llvm -r --std=93 "$f" --assert-level=error | tee "../../simulation/$f.log"
    grep -q 'PASS:' "../../simulation/$f.log"
  done
) 2>&1 | tee simulation/all.log
cat simulation/tb_rhythm_fit_{0,1,2,3,4}.log > simulation/tb_rhythm_fit.log
sha256sum stage/candidate/rtl/rhythm_fit.vhd > simulation/tested-rtl.sha256
