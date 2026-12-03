#!/usr/bin/env python3
"""Drive the GUI through the QEMU monitor.
usage: guitest.py out.png step...   steps: click:X,Y  dbl:X,Y  key:name  type:text  wait:S  drag:X0,Y0,X1,Y1
The first step list item 'gui' types GUI at the BASIC prompt."""
import subprocess, sys, time
out = sys.argv[1]
steps = sys.argv[2:]
p = subprocess.Popen(['qemu-system-x86_64', '-drive', 'file=build/pcv.img,format=raw', '-display', 'none',
                      '-serial', 'null', '-monitor', 'stdio', '-m', '128'],
                     stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, text=True)
def send(c):
    p.stdin.write(c + '\n'); p.stdin.flush()
pos = [0, 0]
def move_to(x, y):
    send('mouse_move -2000 -2000'); time.sleep(0.15)
    # relative moves in chunks (PS/2 packets carry limited deltas)
    cx, cy = 0, 0
    while cx != x or cy != y:
        dx = max(-100, min(100, x - cx)); dy = max(-100, min(100, y - cy))
        send('mouse_move %d %d' % (dx, dy)); cx += dx; cy += dy; time.sleep(0.05)
    pos[0], pos[1] = x, y
def click(x, y):
    move_to(x, y); time.sleep(0.1)
    send('mouse_button 1'); time.sleep(0.1); send('mouse_button 0'); time.sleep(0.25)
KEYS = {' ': 'spc', '.': 'dot', '-': 'minus', '/': 'slash', '=': 'equal', '+': 'shift-equal', '*': 'shift-8'}
def typ(s):
    for c in s:
        if c.isalpha(): k = ('shift-' + c.lower()) if c.isupper() else c
        elif c.isdigit(): k = c
        else: k = KEYS.get(c, c)
        send('sendkey ' + k); time.sleep(0.06)
time.sleep(4)
for s in steps:
    cmd, _, arg = s.partition(':')
    if cmd == 'gui':
        typ('GUI'); send('sendkey ret'); time.sleep(2)
    elif cmd == 'click':
        x, y = map(int, arg.split(',')); click(x, y)
    elif cmd == 'dbl':
        x, y = map(int, arg.split(',')); move_to(x, y)
        for _ in range(2):
            send('mouse_button 1'); time.sleep(0.08); send('mouse_button 0'); time.sleep(0.12)
        time.sleep(0.3)
    elif cmd == 'drag':
        x0, y0, x1, y1 = map(int, arg.split(','))
        move_to(x0, y0); send('mouse_button 1'); time.sleep(0.1)
        n = 12
        for i in range(1, n + 1):
            send('mouse_move %d %d' % ((x1 - x0) // n, (y1 - y0) // n)); time.sleep(0.05)
        send('mouse_button 0'); time.sleep(0.3)
    elif cmd == 'key':
        send('sendkey ' + arg); time.sleep(0.2)
    elif cmd == 'type':
        typ(arg); time.sleep(0.3)
    elif cmd == 'wait':
        time.sleep(float(arg))
send('screendump /tmp/_gui.ppm'); time.sleep(1)
send('quit'); p.wait(timeout=10)
from PIL import Image
Image.open('/tmp/_gui.ppm').save(out)
