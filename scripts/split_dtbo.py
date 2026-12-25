import struct,sys,os
src,out=sys.argv[1:3]
d=open(src,'rb').read()
magic,total,hs,es,n,eo,ps,ver=struct.unpack('>8I',d[:32])
assert magic==0xd7b7ab1e, hex(magic)
print('total',total,'entries',n,'page',ps,'ver',ver)
for i in range(n):
    sz,off,id_,rev,*c=struct.unpack('>8I',d[eo+i*es:eo+i*es+32])
    b=d[off:off+sz]
    print(i,'size',sz,'off',hex(off),'id',hex(id_),'rev',hex(rev),'custom',[hex(x) for x in c],'magic',b[:4].hex())
    open(os.path.join(out,f'dtbo{i}.dtbo'),'wb').write(b)
