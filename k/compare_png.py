"""Build PNGs from known samples, then compare every decoded byte with K."""
from base64 import b64encode
from struct import pack
import subprocess
import zlib


def chunk(name, data=b""):
    return pack(">I", len(data)) + name + data + pack(">I", zlib.crc32(name + data))


def header(w, h, bits, kind, adam):
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", pack(">IIBBBBB", w, h, bits, kind, 0, 0, adam))


def filtered(row, prev, step, mode):
    result = bytearray([mode])
    for i, value in enumerate(row):
        a = row[i-step] if i >= step else 0
        b = prev[i]
        c = prev[i-step] if i >= step else 0
        nearest = min((a,b,c), key=lambda x: abs(x-(a+b-c)))
        result.append((value - (0,a,b,(a+b)//2,nearest)[mode]) % 256)
    return result


end = chunk(b"IEND")
passes = [(0,0,8,8),(4,0,8,8),(0,4,4,8),(2,0,4,4),(0,2,2,4),(1,0,2,2),(0,1,1,2)]
cases = []
blocks = set()


def generate(bits, kind, adam, w=31, h=19):
    count = {0:1, 2:3, 3:1, 4:2, 6:4}[kind]
    limit = 1 << bits
    prefix = header(w,h,bits,kind,adam)
    if kind == 3:
        palette = [bytes([i,255-i,i//2]) for i in range(limit)]
        prefix += chunk(b"PLTE",b"".join(palette)) + chunk(b"tRNS",b"\x19")
    elif kind in (0,2):
        prefix += chunk(b"tRNS",bytes(count*2))
    samples = {}
    output = bytearray()
    for y in range(h):
        for x in range(w):
            values = [(x*241+y*709+j*x*37) % limit for j in range(count)]
            samples[x,y] = values
            scaled = [round(v*255/(limit-1)) for v in values]
            if kind == 3:
                output.extend(palette[values[0]])
                output.append(25 if values[0]==0 else 255)
            else:
                output.extend(scaled[:3] if kind in (2,6) else scaled[:1]*3)
                output.append(scaled[-1] if kind>=4 else 255 if any(values) else 0)
    raw = bytearray()
    for x0,y0,dx,dy in passes if adam else [(0,0,1,1)]:
        if x0>=w:
            continue
        for i,y in enumerate(range(y0,h,dy)):
            values = [v for x in range(x0,w,dx) for v in samples[x,y]]
            binary = "".join(format(v,f"0{bits}b") for v in values)
            binary += "0"*(-len(binary)%8)
            row = int(binary,2).to_bytes(len(binary)//8,"big")
            raw.extend(filtered(row,prev if i else bytes(len(row)),(count*bits+7)//8,i%5))
            prev = row
    fixed = zlib.compressobj(strategy=zlib.Z_FIXED)
    for data in (zlib.compress(raw,0), fixed.compress(raw)+fixed.flush(), zlib.compress(raw,9)):
        blocks.add((data[2]>>1)&3)
        png = prefix + chunk(b"IDAT",data[:3]) + chunk(b"IDAT",data[3:]) + end
        cases.append((png,f"{w} {h} "+b64encode(output).decode()))


for kind, depths in {0:[1,2,4,8,16],2:[8,16],3:[1,2,4,8],4:[8,16],6:[8,16]}.items():
    for bits in depths:
        for adam in (0,1):
            generate(bits,kind,adam)
generate(1,3,1,1,1)
assert blocks == {0,1,2}
valid = len(cases)
gray = header(1,1,8,0,0)
stream = zlib.compress(bytes(2))
tail = chunk(b"IDAT",stream) + end
invalid = [
    gray+tail[:-1], gray+tail+b"!", gray+tail[:-2]+bytes(2),
    header(4097,1,8,0,0)+tail, header(1,1,2,2,0)+tail,
    gray+chunk(b"tRNS",bytes([1,0]))+tail, gray+chunk(b"????")+tail, gray+chunk(b"IDAT")+chunk(b"tEXt",b"a\0b")+tail,
    header(1,1,8,3,0)+chunk(b"PLTE",bytes(3))+chunk(b"IDAT",zlib.compress(b"\0\1"))+end,
]
for bad in [stream[:-1]+b"!", stream[:-2], stream+stream, zlib.compress(b"\5\0"),
            zlib.compress(bytes(1)), zlib.compress(bytes(3))]:
    invalid.append(gray+chunk(b"IDAT",bad)+end)
cases.extend((png,"-") for png in invalid)
inputs = b"".join(b64encode(png)+b"\n" for png,_ in cases)
lines = subprocess.check_output(["k","--debug","png_test.k"],input=inputs).decode().splitlines()
assert len(lines)==len(cases), len(lines)
for i, ((_,expected),actual) in enumerate(zip(cases,lines)):
    assert expected == actual, (i, expected[:60],actual[:60])
print(f"PNG passed for {valid} images and {len(invalid)} invalid inputs")
