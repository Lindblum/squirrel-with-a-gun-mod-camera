"""Check the DLL's byte patterns against the exe: each must match once and resolve as expected."""
import re as rx
exec(open('swre.py').read().split("if __name__")[0])
def pat2re(p):
    return rx.compile(b''.join(b'.' if t.startswith('?') else rx.escape(bytes([int(t,16)])) for t in p.split()), rx.S)
T0, T1 = TEXT[0], TEXT[0]+TEXT[1]
def find(p, lo=T0, hi=T1):
    return [m.start() for m in pat2re(p).finditer(img, lo, hi)]
rel = lambda a, off, ln: a + ln + struct.unpack_from('<i', img, a + off)[0]
for s in pe.sections: print(s.Name.rstrip(b'\0'), hex(s.VirtualAddress), hex(s.Misc_VirtualSize))
d = find("C7 43 0C 80 02 00 00 C7 43 10 E0 01 00 00 C7 43 14 02 00 00 00"); print('defaults', [hex(x) for x in d])
c = None
for a in find("B9 18 00 00 00 E8 ?? ?? ?? ?? 48 85 C0 74 ?? 48 8B C8 E8"):
    if rel(a+18,1,5) == 0x48937d0: c = a
print('create', hex(c), 'alloc', hex(rel(c+5,1,5)))
q = find("48 8D 0D ?? ?? ?? ?? C7 40 08 01 00 00 00 48 89 08", c, c+0x80); print('ctrl', [hex(rel(x,3,7)) for x in q])
e = find("49 8D 8E ?? ?? 00 00 48 8D 45", c, c+0x100); print('engine off', [hex(struct.unpack_from('<i',img,x+3)[0]) for x in e])
g = find("4C 8B 74 24 70 48 8B F2 48 8B E9 B2 01 49 8B CE 49 8B D9 49 8B F8 E8 ?? ?? ?? ?? 0F B6 84 24 88 00 00 00"); print('gamelayer', [hex(x) for x in g])
for name, fn, pat in [('adjust',0x48992e0,"41 D1 2A 8B 41 14"),('proj',0x48ad2c0,"F3 0F 10 41 08"),('offset',0x489acc0,"0F 28 F3 8B FA")]:
    print(name, [hex(x) for x in find(pat, fn, fn+0x30)])
print('gl slot', [hex(x) for x in ptrs(0x4809e40)])
