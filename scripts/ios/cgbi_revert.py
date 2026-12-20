#!/usr/bin/env python3
"""Converte um PNG "CgBI" (otimizado pelo Xcode, só o iOS abre) em PNG comum. Uso: cgbi_revert.py entrada.png saida.png"""
import struct, zlib, sys
def chunks(b):
    i=8
    while i<len(b):
        n=struct.unpack('>I',b[i:i+4])[0]; t=b[i+4:i+8]; d=b[i+8:i+8+n]; yield t,d; i+=12+n
b=open(sys.argv[1],'rb').read()
ihdr=None; idat=b''
for t,d in chunks(b):
    if t==b'IHDR': ihdr=d
    elif t==b'IDAT': idat+=d
w,h=struct.unpack('>II',ihdr[:8])
raw=zlib.decompress(idat,-15)
out=bytearray(); stride=w*4
for y in range(h):
    row=bytearray(raw[y*(stride+1):(y+1)*(stride+1)])
    out+=row  # keep filter bytes; need unfiltered to swap -> decode filters
# decode filters
def unfilter(raw):
    res=[];prev=bytearray(stride)
    for y in range(h):
        f=raw[y*(stride+1)]; line=bytearray(raw[y*(stride+1)+1:(y+1)*(stride+1)])
        for x in range(stride):
            a=line[x-4] if x>=4 else 0; c=prev[x-4] if x>=4 else 0; up=prev[x]
            if f==1: line[x]=(line[x]+a)&255
            elif f==2: line[x]=(line[x]+up)&255
            elif f==3: line[x]=(line[x]+((a+up)>>1))&255
            elif f==4:
                p=a+up-c; pa,pb,pc=abs(p-a),abs(p-up),abs(p-c)
                pr=a if pa<=pb and pa<=pc else (up if pb<=pc else c)
                line[x]=(line[x]+pr)&255
        res.append(line); prev=line
    return res
rows=unfilter(raw)
data=bytearray()
for line in rows:
    for x in range(0,stride,4):
        B,G,R,A=line[x:x+4]
        if A: R,G,B=[min(255,v*255//A) for v in (R,G,B)]
        line[x:x+4]=bytes((R,G,B,A))
    data+=b'\0'+line
def ch(t,d): return struct.pack('>I',len(d))+t+d+struct.pack('>I',zlib.crc32(t+d)&0xffffffff)
png=b'\x89PNG\r\n\x1a\n'+ch(b'IHDR',struct.pack('>IIBBBBB',w,h,8,6,0,0,0))+ch(b'IDAT',zlib.compress(bytes(data),9))+ch(b'IEND',b'')
open(sys.argv[2],'wb').write(png)
