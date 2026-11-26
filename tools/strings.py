"""Print ASCII and UTF-16LE strings in a binary matching a regex: strings.py FILE REGEX [minlen]"""
import re, sys, mmap
path, pat = sys.argv[1], re.compile(sys.argv[2].encode() if False else sys.argv[2])
minlen = int(sys.argv[3]) if len(sys.argv) > 3 else 4
seen = set()
with open(path, 'rb') as f:
    m = mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ)
    for rx, enc in ((rb'[\x20-\x7e]{%d,}' % minlen, 'ascii'), (rb'(?:[\x20-\x7e]\x00){%d,}' % minlen, 'utf-16le')):
        for mt in re.finditer(rx, m):
            s = mt.group().decode(enc)
            if pat.search(s) and (s, enc) not in seen:
                seen.add((s, enc)); print(f'{mt.start():#x} {enc[:5]} {s[:300]}')
