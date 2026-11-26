"""Minimal minidump reader: exception address -> module+offset, and a raw stack scan for code addresses."""
import sys, struct
d = open(sys.argv[1], 'rb').read()
sig, ver, nstreams, rva = struct.unpack_from('<IIII', d, 0)
streams = {}
for i in range(nstreams):
    t, size, r = struct.unpack_from('<III', d, rva + 12 * i)
    streams[t] = (r, size)
def u16str(r):
    n = struct.unpack_from('<I', d, r)[0]; return d[r + 4:r + 4 + n].decode('utf-16le')
mods = []
r, _ = streams[4]
n = struct.unpack_from('<I', d, r)[0]
for i in range(n):
    m = r + 4 + i * 108
    base, size = struct.unpack_from('<QI', d, m)
    name_rva = struct.unpack_from('<I', d, m + 20)[0]
    mods.append((base, size, u16str(name_rva).split(chr(92))[-1]))
def where(a):
    for b, s, nme in mods:
        if b <= a < b + s: return f"{nme}+{a - b:#x}"
    return None
r, _ = streams[6]
tid = struct.unpack_from('<I', d, r)[0]
code, flags, rec, addr = struct.unpack_from('<IIQQ', d, r + 8)
print(f"thread {tid} code {code:#x} at {addr:#x} = {where(addr)}")
ctx_rva = struct.unpack_from('<I', d, r + 8 + 152 + 4)[0]
# CONTEXT (x64): Rsp at 0x98, Rip at 0xF8
rsp = struct.unpack_from('<Q', d, ctx_rva + 0x98)[0]
regs = ['Rax','Rcx','Rdx','Rbx','Rsp','Rbp','Rsi','Rdi','R8','R9','R10','R11','R12','R13','R14','R15']
print(' '.join(f"{n}={struct.unpack_from('<Q', d, ctx_rva + 0x78 + 8*i)[0]:#x}" for i, n in enumerate(regs)))
# memory list: find the stack memory of the thread
def read(addr, size):
    if 9 in streams:
        r, _ = streams[9]
        n, base_rva = struct.unpack_from('<QQ', d, r)
        off = base_rva
        for i in range(n):
            st, sz = struct.unpack_from('<QQ', d, r + 16 + 16 * i)
            if st <= addr < st + sz: return d[off + addr - st: off + addr - st + size]
            off += sz
    if 5 in streams:
        r, _ = streams[5]
        n = struct.unpack_from('<I', d, r)[0]
        for i in range(n):
            st, sz, mr = struct.unpack_from('<QII', d, r + 4 + 16 * i)
            if st <= addr < st + sz: return d[mr + addr - st: mr + addr - st + size]
    return b''
stk = read(rsp, 0x2000)
print("stack scan:")
cnt = 0
for i in range(0, len(stk) - 7, 8):
    v = struct.unpack_from('<Q', stk, i)[0]
    w = where(v)
    if w and not w.startswith(('ntdll', 'KERNELBASE')):
        print(f"  [rsp+{i:#x}] {w}"); cnt += 1
        if cnt > 40: break
