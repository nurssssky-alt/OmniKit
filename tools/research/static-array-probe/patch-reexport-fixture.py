import struct
p='/tmp/omnikit-static-combined/libOmniKitStaticBridge.dylib';b=bytearray(open(p,'rb').read());n=struct.unpack_from('<I',b,16)[0];o=32
for _ in range(n):
 c,z=struct.unpack_from('<II',b,o)
 if c==0x80000033: base,length=struct.unpack_from('<II',b,o+8)
 o+=z
seen=set();found={}
def uleb(pos):
 v=0;shift=0
 while True:
  x=b[pos];pos+=1;v|=(x&127)<<shift
  if x<128:return v,pos
  shift+=7

def walk(rel,prefix):
 if rel in seen: raise Exception('cycle')
 seen.add(rel); pos=base+rel; size,pos=uleb(pos);end=pos+size
 if size:
  flags,k=uleb(pos)
  if flags&8:
   ordinal,k2=uleb(k)
   if prefix in (b'_$ss20__StaticArrayStorageCN',b'_$sSa10FoundationE19_bridgeToObjectiveCSo7NSArrayCyF'):
    assert ordinal==0 and k2==k+1
    b[k]=1 if prefix.startswith(b'_$ss20') else 2
    found[prefix]=b[k]
 pos=end;count=b[pos];pos+=1
 for _ in range(count):
  e=b.index(0,pos);edge=bytes(b[pos:e]);pos=e+1;child,pos=uleb(pos);walk(child,prefix+edge)
walk(0,b'')
assert len(found)==2,found
open(p,'wb').write(b)
