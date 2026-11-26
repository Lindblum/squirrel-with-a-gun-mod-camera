"""Static-analysis helpers for SquirrelGun-Win64-Shipping.exe (no symbols, no RTTI).

    python swre.py consts            find code referencing the fake-stereo float constants
    python swre.py xref <rva>        find RIP-relative references to an RVA
    python swre.py ptr <rva>         find 8-byte pointers to an RVA (vtables)
    python swre.py dis <rva> [n]     disassemble n instructions at an RVA
    python swre.py func <rva>        find the start of the function containing an RVA (via .pdata)
    python swre.py str <text>        find a UTF-16 string and its references
"""
import sys, struct, bisect, os
import numpy as np, pefile, capstone

EXE = os.environ.get("SWAG_EXE", r"C:\Program Files (x86)\Steam\steamapps\common\SquirrelWithAGun\SquirrelGun\Binaries\Win64\SquirrelGun-Win64-Shipping.exe")
pe = pefile.PE(EXE, fast_load=True)
pe.parse_data_directories(directories=[pefile.DIRECTORY_ENTRY['IMAGE_DIRECTORY_ENTRY_EXCEPTION']])
BASE = pe.OPTIONAL_HEADER.ImageBase
img = pe.get_memory_mapped_image()
arr = np.frombuffer(img, dtype=np.uint8)
secs = {s.Name.rstrip(b'\0').decode(): (s.VirtualAddress, s.Misc_VirtualSize) for s in pe.sections}
TEXT = secs['.text']
md = capstone.Cs(capstone.CS_ARCH_X86, capstone.CS_MODE_64)

_funcs = None
def funcs():
    global _funcs
    if _funcs is None:
        es = [(e.struct.BeginAddress, e.struct.EndAddress) for e in pe.DIRECTORY_ENTRY_EXCEPTION]
        es.sort(); _funcs = es
    return _funcs

def func_of(rva):
    fs = funcs(); i = bisect.bisect_right(fs, (rva, 1 << 40)) - 1
    while i >= 0:
        b, e = fs[i]
        if b <= rva < e: return b, e
        if e < rva - 0x10000: break
        i -= 1
    return None

def find_bytes(pat, start=0, end=None):
    end = len(img) if end is None else end
    out, i = [], start
    while True:
        i = img.find(pat, i, end)
        if i < 0: return out
        out.append(i); i += 1

_T0 = None
def _t0():
    global _T0
    if _T0 is None:
        s, n = TEXT
        d = arr[s:s + n + 8]
        disp = (d[:-3].astype(np.uint32) | (d[1:-2].astype(np.uint32) << 8) | (d[2:-1].astype(np.uint32) << 16) | (d[3:].astype(np.uint32) << 24)).view(np.int32)
        _T0 = (np.arange(len(disp), dtype=np.int64) + s + 4 + disp).astype(np.int64)
    return _T0

def xrefs_multi(targets):
    """{target: [(insn_rva, text)]} for RIP-relative references from .text."""
    t0 = _t0(); s = TEXT[0]
    tg = np.array(sorted(set(targets)), dtype=np.int64)
    out = {t: [] for t in targets}
    for k in range(5):
        m = np.nonzero(np.isin(t0 + k, tg))[0]
        for i in m:
            p = int(i) + s; target = int(t0[i]) + k
            for back in range(1, 12):
                st = p - back
                ins = next(md.disasm(img[st:st + 16], BASE + st), None)
                if ins and ins.address + ins.size == BASE + p + 4 + k and 'rip' in ins.op_str:
                    out[target].append((st, f"{ins.mnemonic} {ins.op_str}")); break
    return {t: sorted(set(v)) for t, v in out.items()}

def xrefs(target):
    return xrefs_multi([target])[target]

def ptrs(target):
    q = struct.pack('<Q', BASE + target)
    return [i for i in find_bytes(q) if i % 8 == 0]

def dis(rva, n=40):
    for ins in md.disasm(img[rva:rva + n * 15], BASE + rva):
        print(f"  {ins.address - BASE:#010x}: {ins.bytes.hex():<24} {ins.mnemonic} {ins.op_str}")
        n -= 1
        if n <= 0: break

if __name__ == '__main__':
    cmd = sys.argv[1]
    if cmd == 'consts':
        for v in (0.151976421, 3.20000005):
            pat = struct.pack('<f', v)
            locs = [i for i in find_bytes(pat) if not (TEXT[0] <= i < TEXT[0] + TEXT[1])]
            print(f"{v}: {len(locs)} data copies")
            for l in locs[:20]:
                for p, ins in xrefs(l):
                    f = func_of(p)
                    print(f"   const@{l:#x} ref {p:#x} in func {f[0]:#x}-{f[1]:#x}  {ins}" if f else f"   ref {p:#x} {ins}")
            # immediates
            for i in find_bytes(pat, TEXT[0], TEXT[0] + TEXT[1]):
                f = func_of(i); print(f"   imm in text {i:#x} func {f and hex(f[0])}")
    elif cmd == 'xref':
        t = int(sys.argv[2], 16)
        for p, ins in xrefs(t):
            f = func_of(p); print(f"{p:#x} func {f and hex(f[0])}  {ins}")
    elif cmd == 'ptr':
        for p in ptrs(int(sys.argv[2], 16)): print(hex(p))
    elif cmd == 'dis':
        dis(int(sys.argv[2], 16), int(sys.argv[3]) if len(sys.argv) > 3 else 40)
    elif cmd == 'func':
        f = func_of(int(sys.argv[2], 16)); print(f and (hex(f[0]), hex(f[1])))
    elif cmd == 'str':
        s = sys.argv[2]
        for enc in ('utf-16le', 'ascii'):
            for l in find_bytes(s.encode(enc) + (b'\0\0' if enc != 'ascii' else b'\0')):
                print(f"{enc} {l:#x}")
                for p, ins in xrefs(l):
                    f = func_of(p); print(f"   ref {p:#x} func {f and hex(f[0])}  {ins}")
