#!/usr/bin/env python3
"""Boot build/pcv.img in QEMU, type lines into it via the monitor, save a screenshot.
usage: typekeys.py out.png 'line1' 'line2' ...   (each line is followed by Enter)"""
import subprocess, sys, time
out = sys.argv[1]
lines = sys.argv[2:]
KEYS = {' ': 'spc', '"': 'shift-apostrophe', "'": 'apostrophe', '=': 'equal', '+': 'shift-equal',
        '-': 'minus', '*': 'shift-8', '/': 'slash', '(': 'shift-9', ')': 'shift-0', ',': 'comma',
        '.': 'dot', ';': 'semicolon', ':': 'shift-semicolon', '<': 'shift-comma', '>': 'shift-dot',
        '$': 'shift-4', '%': 'shift-5', '#': 'shift-3', '?': 'shift-slash', '\\': 'backslash',
        '_': 'shift-minus', '[': 'bracket_left', ']': 'bracket_right', '!': 'shift-1', '&': 'shift-7', '^': 'shift-6', '@': 'shift-2'}
def seq(s):
    for c in s:
        if c.isalpha():
            yield ('shift-' + c.lower()) if c.isupper() else c
        elif c.isdigit():
            yield c
        else:
            yield KEYS[c]
    yield 'ret'
p = subprocess.Popen(['qemu-system-x86_64', '-drive', 'file=build/pcv.img,format=raw', '-display', 'none',
                      '-serial', 'file:/tmp/_type_serial.txt', '-monitor', 'stdio', '-m', '128'],
                     stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, text=True)
def send(cmd):
    p.stdin.write(cmd + '\n'); p.stdin.flush()
time.sleep(4)
for l in lines:
    for k in seq(l):
        send('sendkey ' + k); time.sleep(0.06)
    time.sleep(1.2)
time.sleep(1)
send('screendump /tmp/_type.ppm'); time.sleep(1)
send('quit'); p.wait(timeout=10)
from PIL import Image
Image.open('/tmp/_type.ppm').save(out)
