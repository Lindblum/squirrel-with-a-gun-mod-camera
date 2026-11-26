"""Which stack arguments (entry-relative rsp offsets >= 0x28) a function reads in its first N instructions."""
import re as rx
def stack_args(md, img, BASE, r, n=80):
    depth = 0; frame = {}  # reg -> entry-relative rsp offset
    found = set()
    for ins in list(md.disasm(img[r:r+1200], BASE+r))[:n]:
        m, o = ins.mnemonic, ins.op_str
        if m == 'push': depth += 8; continue
        if m == 'sub' and o.startswith('rsp, '): depth += int(o.split(', ')[1], 0); continue
        if m == 'mov' and rx.fullmatch(r'(r\w+), rsp', o): frame[o.split(',')[0]] = depth; continue
        if m == 'lea' and rx.fullmatch(r'(r\w+), \[rsp ([+-]) (0x[0-9a-f]+)\]', o):
            g = rx.fullmatch(r'(r\w+), \[rsp ([+-]) (0x[0-9a-f]+)\]', o); frame[g.group(1)] = depth - int(g.group(3),0)*(1 if g.group(2)=='+' else -1); continue
        if m == 'ret': break
        for g in rx.finditer(r'\[(r\w+) \+ (0x[0-9a-f]+)\]', o):
            reg, off = g.group(1), int(g.group(2), 0)
            if not o.startswith('qword ptr [' ) and o.split(',')[0].strip().startswith(('qword ptr ['+reg, 'dword ptr ['+reg, 'byte ptr ['+reg)):
                continue  # a store, not a read
            if reg == 'rsp': e = off - depth
            elif reg in frame: e = off - frame[reg]
            else: continue
            if 0x28 <= e <= 0x60: found.add(e)
    return sorted(found)
