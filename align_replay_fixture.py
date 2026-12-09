"""Change only legacy *quantized* expectations to the pre-existing Q16/float spec."""
import pathlib
import re
import sys

root = pathlib.Path(sys.argv[1]).resolve()
oracle_dir = root / 'evidence/sw3-nonuniform'
sys.path.insert(0, str(oracle_dir))
from fixed_point_reference import fit_fixed
from research.sw3_nonuniform_oracle import quantize_recording

p = root / 'sim/tb_original_replay.vhd'
s = p.read_text()
start = s.index('-- A/B/A: Lightly Row')
raw_end = s.index("rhythm_mode <= '0';", start)
raw = [tuple(map(int, x)) for x in re.findall(r'record_event\((\d+),\s*(\d+),\s*(\d+)\);', s[start:raw_end])]
assert len(raw) == 7
pitches, raw_h, raw_r = map(list, zip(*raw))
ref = quantize_recording(raw_h, raw_r)
h, rests = ref['hold_output'], ref['rest_output']
qrests = iter(fit_fixed([i for i in raw_r if i > 0])[1])
assert h == fit_fixed(raw_h)[1] and rests == [next(qrests) if i else 0 for i in raw_r]
assert ref['timing_changed'] and h == [167, 167, 380, 167, 167, 380, 167]
assert rests == [0, 34, 201, 34, 34, 201, 0]

def direc(a, b):
    return 'C_LONGER' if b > a else 'C_SHORTER' if b < a else 'C_EQUAL'

first = s.index('expect_rhythm_span(9, 190 * C_MS_CYCLES,', raw_end)
last = s.index('\n\t\texpect_end;', first)
assert s[first:last].count('expect_rhythm_span') == 12
lines = []
for i, (pitch, raw_hold, raw_rest, hold, rest) in enumerate(zip(pitches, raw_h, raw_r, h, rests)):
    hd = direc(raw_hold, hold)
    rd = direc(raw_rest, rest) if i != len(raw)-1 else 'C_NO_GAP'
    lines.append(f'expect_rhythm_span({pitch}, {hold} * C_MS_CYCLES, {hd}, {rd});')
    if rest:
        lines.append(f'expect_rhythm_span(0, {rest} * C_MS_CYCLES, {hd}, {rd});')
s = s[:first] + '\n\t\t'.join(lines) + s[last:]
s = s.replace('An exact take can select a valid grid without changing any timing.',
              'Too few positive samples must preserve exact original timing.')
s = s.replace('Lightly Row original -> 190 ms best grid -> original, both phrase pauses and legato preserved',
              'Lightly Row original -> Q16 independent Hold/Rest classes -> original, phrase pauses and legato preserved')
p.write_text(s)
print('Oracle expectations only:', list(zip(pitches, h, rests)))
