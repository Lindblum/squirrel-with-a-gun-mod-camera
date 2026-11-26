"""Coarse disparity between the halves of an SBS screenshot: python disparity.py shot.png"""
import sys, numpy as np
from PIL import Image
im = np.asarray(Image.open(sys.argv[1]).convert('L'), dtype=np.float32)
H, W = im.shape; hw = W // 2
L, R = im[:, :hw], im[:, hw:hw * 2]
def disp(y, x, b=24, r=40):
    p = L[y:y+b, x:x+b]
    if p.std() < 6: return None
    best = None
    for d in range(-r, r + 1):
        if x + d < 0 or x + d + b > hw: continue
        q = R[y:y+b, x+d:x+d+b]
        e = np.mean((p - q) ** 2)
        if best is None or e < best[0]: best = (e, d)
    return best[1] if best and best[0] < 400 else None
for y in range(40, H - 40, 90):
    row = []
    for x in range(40, hw - 64, 70):
        d = disp(y, x); row.append('  .' if d is None else f'{d:3d}')
    print(f'y{y:4d} ' + ' '.join(row))
