import struct,sys
d=open('/sys/kernel/btf/vmlinux','rb').read()
_,_,_,hl,to,tl,so,sl=struct.unpack_from('<HBBIIIII',d); S=d[hl+so:hl+so+sl]; p=hl+to; e=p+tl; T=[None]
P=lambda i:'void' if not i else (P(T[i][2])+'*' if T[i][0]==2 else T[i][1] or '?')
n=lambda o:S[o:S.index(b'\0',o)].decode()
while p<e:
    no,info,sz=struct.unpack_from('<III',d,p); p+=12; k=info>>24&31; v=info&0xffff; f=info>>31; m=None
    if k in(4,5): m=[struct.unpack_from('<III',d,p+12*i) for i in range(v)]; p+=12*v
    elif k==1: p+=4
    elif k==3: p+=12
    elif k==6: p+=8*v
    elif k==13: p+=8*v
    elif k==14: p+=4
    elif k==15: p+=12*v
    elif k==17: p+=4
    elif k==19: p+=12*v
    T.append((k,n(no),sz,f,m))
for w in sys.argv[1:]:
    for t in T[1:]:
        if t[0]==4 and t[1]==w:
            print(w,'size',t[2]); [print('  ',(o&0xffffff if t[3] else o)//8,n(a),P(ty)) for a,ty,o in t[4]]
