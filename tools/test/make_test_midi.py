"""Writes tools/test/data/test.mid: a small FL-style MIDI for the importer tests (Phase 3.7).

Track 1 "Tempo": 150 BPM, 4/4, then 160 BPM from bar 5.
Track 2 "Vocals": opponent melody high (C5-G5) in bars 1-2, player low (C3-G3) in bars 3-4
  (a chord, repeated notes = jack risk, a long note), then both again in bars 5-6; a pitch bend.
Track 3 "Drums" (channel 10): kicks, which the importer ignores by itself.
"""
import os, struct

def vlq(n):
    out = [n & 0x7F]
    n >>= 7
    while n:
        out.insert(0, (n & 0x7F) | 0x80)
        n >>= 7
    return bytes(out)

def track(events):
    # events: (tick, bytes) absolute
    events.sort(key=lambda e: e[0])
    data, last = b"", 0
    for t, b in events:
        data += vlq(t - last) + b
        last = t
    data += vlq(0) + b"\xFF\x2F\x00"
    return b"MTrk" + struct.pack(">I", len(data)) + data

D = 96
def name(n): return b"\xFF\x03" + bytes([len(n)]) + n.encode()
def note(ev, t, p, l, ch=0, v=100):
    ev.append((t, bytes([0x90 | ch, p, v])))
    ev.append((t + l, bytes([0x80 | ch, p, 0])))

t0 = [(0, name("Tempo")), (0, b"\xFF\x51\x03" + (400000).to_bytes(3, "big")), (0, b"\xFF\x58\x04\x04\x02\x18\x08"),
      (16 * D, b"\xFF\x51\x03" + (375000).to_bytes(3, "big"))]
v = [(0, name("Vocals"))]
mel = [72, 74, 76, 79, 77, 76, 74, 72]
for i, p in enumerate(mel):            # opponent, bars 1-2: eighth notes (some loud, some quiet)
    note(v, i * D, p, D // 2, v=120 if i % 4 == 0 else (30 if i % 4 == 3 else 100))
low = [48, 50, 52, 52, 52, 55, 53, 52]
for i, p in enumerate(low):            # player, bars 3-4 (repeated E3 = jacks)
    note(v, 8 * D + i * D, p, D // 2)
note(v, 8 * D, 43, D // 2)             # chord with the first player note
note(v, 16 * D - 2 * D, 48, 2 * D)     # long note (hold)
for i in range(8):                     # bars 5-6: both again, new tempo
    note(v, 16 * D + i * D, mel[i], D // 2)
    note(v, 16 * D + i * D + D // 2, low[i], D // 4)
v.append((4 * D, bytes([0xE0, 0x00, 0x50])))  # a pitch bend (ignored, reported)
dr = [(0, name("Drums"))]
for i in range(24):
    note(dr, i * D, 36, D // 4, ch=9)
hdr = b"MThd" + struct.pack(">IHHH", 6, 1, 3, D)
out = os.path.join(os.path.dirname(__file__), "data", "test.mid")
os.makedirs(os.path.dirname(out), exist_ok=True)
open(out, "wb").write(hdr + track(t0) + track(v) + track(dr))
print("wrote", out)
