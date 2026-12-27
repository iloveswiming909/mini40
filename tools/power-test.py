#!/usr/bin/python3 -I
"""READ-ONLY. Compares battery drain at 60 Hz and 80 Hz. Run on battery, not charging. No sudo needed."""
import fcntl, os, statistics as st, struct, sys, time
B = '/sys/class/power_supply/battery/'; rd = lambda f: open(B + f).read().strip()
SEG, SKIP, ROUNDS = 40, 10, 3
def vb(fd):
    _, q, s, u = struct.unpack('=IIqq', fcntl.ioctl(fd, 0xC018643A, struct.pack('=IIQQ', 1, 1, 0, 0))); return q, s + u / 1e6
d = '/dev/dri/by-path/'; fd = os.open(d + next(p for p in os.listdir(d) if 'display' in p and p.endswith('card')), os.O_RDWR)
def hz():
    try:
        a = vb(fd)
        for _ in range(15): b = vb(fd)
        return (b[0] - a[0]) / (b[1] - a[1])
    except OSError: return 0
def bright(): return int(open('/sys/class/backlight/odin2miniled-backlight/brightness').read())
if rd('status') != 'Discharging': sys.exit('Unplug the charger first (status: %s).' % rd('status'))
name = sys.argv[1] if len(sys.argv) > 1 else 'test'; b0 = bright(); res = {60: [], 80: []}
print('Keep the brightness (%d) and the picture the same throughout.' % b0)
for r in range(ROUNDS):
    for want, lim in (60, 30), (80, 40):
        print('\a>>> Set the frame limit to %d' % lim, flush=True); t0 = time.monotonic()
        while abs(hz() - want) > 1:
            if time.monotonic() - t0 > 90: sys.exit('Screen did not reach %d Hz, stopping.' % want)
            time.sleep(1)
        print('    %d Hz reached, measuring %d s, please do not touch anything' % (want, SEG), flush=True); time.sleep(SKIP); w = []
        while len(w) < SEG - SKIP:
            w.append(abs(int(rd('current_now'))) * int(rd('voltage_now')) / 1e12); time.sleep(1)
        if abs(hz() - want) > 1 or bright() != b0 or rd('status') != 'Discharging': sys.exit('Something changed during the measurement, stopping.')
        res[want].append(st.mean(w)); print('    %.2f W' % res[want][-1], flush=True)
diff = [b - a for a, b in zip(res[60], res[80])]; m = st.mean(diff); sp = max(diff) - min(diff)
out = '%s %s: brightness %d, 60 Hz %s W, 80 Hz %s W, difference %+.2f W (rounds %s)' % (time.strftime('%F %T'), name, b0,
    ' '.join('%.2f' % x for x in res[60]), ' '.join('%.2f' % x for x in res[80]), m, ' '.join('%+.2f' % x for x in diff))
print(out); print('Rounds disagree by more than the difference itself, so treat this as "no clear change".' if sp > abs(m) else 'Rounds agree.')
open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'power-log.txt'), 'a').write(out + '\n')
