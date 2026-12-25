import bpy, numpy as np, math, os, hashlib, time
import openvdb
from concurrent.futures import ThreadPoolExecutor
HERE=os.path.dirname(os.path.abspath(__file__)).replace("\\","/")
f32=np.float32
Q=float(os.environ.get("Q","1"))   # voxel multiplier (2 = draft)
def V(*a): return np.array(a[0] if len(a)==1 else a,dtype=float)
def nrm(v): v=V(v); return v/max(np.linalg.norm(v),1e-9)
def rot(ax,deg):
    a=math.radians(deg); c,s=math.cos(a),math.sin(a)
    if ax=='x': return np.array([[1,0,0],[0,c,-s],[0,s,c]])
    if ax=='y': return np.array([[c,0,s],[0,1,0],[-s,0,c]])
    return np.array([[c,-s,0],[s,c,0],[0,0,1]])
def eul(x=0,y=0,z=0): return rot('z',z)@rot('x',x)@rot('y',y)
def frame_to(z,xhint=(1,0,0)):
    z=nrm(z); x=V(xhint)-z*np.dot(V(xhint),z)
    if np.linalg.norm(x)<1e-3: x=V(0,1,0)-z*z[1]
    x=nrm(x); y=np.cross(z,x); return np.stack([x,y,z],1)
class Fr:
    def __init__(s,o=(0,0,0),R=None,sc=1.): s.o=V(o); s.R=np.eye(3) if R is None else R; s.s=sc
    def __call__(s,*p): return s.o+s.R@(V(*p)*s.s)
    def pts(s,P): return [s(p) for p in P]
    def sub(s,o,R=None,sc=1.): return Fr(s(o),s.R@(np.eye(3) if R is None else R),s.s*sc)
# ---------- noise
def _h(ix,iy,iz,sd):
    n=(ix*374761393+iy*668265263+iz*1274126177+sd*974711)&0x7fffffff
    n=((n^(n>>13))*1274126177)&0x7fffffff
    n=((n^(n>>16))*668265263)&0x7fffffff
    return ((n^(n>>15))&0xffff).astype(f32)/65535.
def vn(P,sc=1.,sd=0):
    P=np.asarray(P,dtype=f32)*np.asarray(sc,dtype=f32); i=np.floor(P); f=P-i; i=i.astype(np.int64); f=f*f*f*(f*(f*6-15)+10)
    x,y,z=i[...,0],i[...,1],i[...,2]; fx,fy,fz=f[...,0],f[...,1],f[...,2]; r=0
    for a in (0,1):
        for b in (0,1):
            for c in (0,1):
                r=r+_h(x+a,y+b,z+c,sd)*(fx if a else 1-fx)*(fy if b else 1-fy)*(fz if c else 1-fz)
    return r*2-1
def fbm(P,sc=1.,oct=4,sd=0,g=.5):
    a=1.;r=0;t=0;sc=np.asarray(sc,dtype=float)
    for o in range(oct): r=r+a*vn(P,sc,sd+o*7);t+=a;a*=g;sc=sc*2.03
    return r/t
def ridge(P,sc=1.,oct=4,sd=0):
    a=1.;r=0;t=0;sc=np.asarray(sc,dtype=float)
    for o in range(oct): r=r+a*(1-2*np.abs(vn(P,sc,sd+o*7)));t+=a;a*=.5;sc=sc*2.07
    return r/t
# ---------- curves
def spl(pts,n=24):
    P=np.array(pts,dtype=float)
    if len(P)==2: t=np.linspace(0,1,n)[:,None]; return P[0]*(1-t)+P[1]*t
    P=np.vstack([2*P[0]-P[1],P,2*P[-1]-P[-2]]); out=[]; m=len(P)-3
    for t in np.linspace(0,m-1e-6,n):
        i=int(t);u=t-i;a,b,c,d=P[i:i+4]
        out.append(.5*((2*b)+(-a+c)*u+(2*a-5*b+4*c-d)*u*u+(-a+3*b-3*c+d)*u**3))
    return np.array(out)
def rs(r,n):
    r=np.atleast_1d(np.array(r,dtype=float)); return np.interp(np.linspace(0,1,n),np.linspace(0,1,len(r)),r) if len(r)>1 else np.full(n,r[0])
# ---------- SDF prims
def f_cone(a,b,ra,rb):
    a=V(a).astype(f32);b=V(b).astype(f32);ba=b-a;L=max(float(np.linalg.norm(ba)),1e-6);u=ba/L;ra=float(ra);rb=float(rb)
    s=np.clip((ra-rb)/L,-.98,.98);c=math.sqrt(1-s*s)
    def f(P):
        p=P-a; y=p@u; x=np.sqrt(np.maximum((p*p).sum(-1)-y*y,0))
        k=y*c-x*s if False else (y*c - x*s)   # param along slanted side
        d=x*c+y*s-ra
        lo=np.sqrt(x*x+y*y)-ra; hi=np.sqrt(x*x+(y-L)**2)-rb
        return np.where(k<0,lo,np.where(k>L*c,hi,d)).astype(f32)
    return f
def f_ell(c,r,R=None):
    c=V(c).astype(f32);r=np.maximum(V(r),1e-4).astype(f32);R=(np.eye(3) if R is None else R).astype(f32)
    def f(P):
        p=(P-c)@R; k0=np.sqrt(((p/r)**2).sum(-1)); k1=np.sqrt(((p/(r*r))**2).sum(-1))
        return np.where(k0<1e-4,-r.min(),k0*(k0-1)/np.maximum(k1,1e-6))
    return f
def f_box(c,h,R=None,rd=.01):
    c=V(c).astype(f32);h=(V(h)-rd).astype(f32);R=(np.eye(3) if R is None else R).astype(f32)
    def f(P):
        q=np.abs((P-c)@R)-h
        return np.sqrt((np.maximum(q,0)**2).sum(-1))+np.minimum(q.max(-1),0)-rd
    return f
def f_cyl(a,b,r,rd=.01,ri=0):
    a=V(a).astype(f32);ba=V(b)-a;L=np.linalg.norm(ba);u=(ba/L).astype(f32)
    def f(P):
        p=P-a;y=p@u;x=np.sqrt(np.maximum((p*p).sum(-1)-y*y,0))
        dx=np.abs(x-(r+ri)/2)-(r-ri)/2+rd if ri else x-r+rd
        dy=np.abs(y-L/2)-L/2+rd
        return np.sqrt(np.maximum(dx,0)**2+np.maximum(dy,0)**2)+np.minimum(np.maximum(dx,dy),0)-rd
    return f
def f_tube(pts,r):
    pts=np.array(pts,dtype=float); r=rs(r,len(pts)); L=[f_cone(pts[i],pts[i+1],r[i],r[i+1]) for i in range(len(pts)-1)]
    def f(P):
        d=L[0](P)
        for g in L[1:]: d=np.minimum(d,g(P))
        return d
    return f
def f_tor(c,ax,R,r,sq=1.):
    c=V(c).astype(f32);u=nrm(ax).astype(f32)
    def f(P):
        p=P-c;y=p@u;x=np.sqrt(np.maximum((p*p).sum(-1)-y*y,0)); return np.sqrt((x-R)**2+(y/sq)**2)-r
    return f
class S:
    def __init__(s,vox=.01): s.vox=vox; s.ops=[]; s.masks={}; s.lo=V(9e9,9e9,9e9); s.hi=-s.lo; s.sig=[]; s.disps=[]; s.tag=None; s.tags=[]; s.tbb={}
    def _bb(s,pts,r):
        pts=np.atleast_2d(np.array(pts,dtype=float)); r=np.max(r); s.lo=np.minimum(s.lo,pts.min(0)-r); s.hi=np.maximum(s.hi,pts.max(0)+r); l,h=s.tbb.get(s.tag,(V(9e9,9e9,9e9),V(-9e9,-9e9,-9e9))); s.tbb[s.tag]=(np.minimum(l,pts.min(0)-r),np.maximum(h,pts.max(0)+r))
    def op(s,m,fn,k=0.,a=0.,sig=None): s.ops.append((m,fn,float(k),float(a))); s.tags.append(s.tag); s.sig.append((m,round(float(k),5),round(float(a),5),sig))
    def _p(s,m,fn,k,bbp,r,sig):
        if m=='u': s._bb(bbp,r)
        s.op(m,fn,k,0,sig)
    def cone(s,a,b,ra,rb=None,k=.03,m='u'): rb=ra if rb is None else rb; s._p(m,f_cone(a,b,ra,rb),k,[a,b],max(ra,rb),('c',*np.r_[a,b,ra,rb].round(5)))
    def ell(s,c,r,R=None,k=.03,m='u'):
        r=(r,r,r) if np.isscalar(r) else r; s._p(m,f_ell(c,r,R),k,[c],max(r),('e',*np.r_[c,r,(np.eye(3) if R is None else R).ravel()].round(5)))
    def box(s,c,h,R=None,rd=.01,k=.0,m='u'): s._p(m,f_box(c,h,R,rd),k,[c],np.linalg.norm(h),('b',*np.r_[c,h,rd,(np.eye(3) if R is None else R).ravel()].round(5)))
    def cyl(s,a,b,r,rd=.01,ri=0,k=0.,m='u'): s._p(m,f_cyl(a,b,r,rd,ri),k,[a,b],r,('y',*np.r_[a,b,r,rd,ri].round(5)))
    def tube(s,pts,r,n=16,k=.02,m='u',raw=False):
        P=np.array(pts) if raw else spl(pts,n); s._p(m,f_tube(P,r),k,P,np.max(r),('t',*P.ravel().round(5),*np.atleast_1d(r).round(5)))
    def tor(s,c,ax,R,r,k=0.,m='u',sq=1.): s._p(m,f_tor(c,ax,R,r,sq),k,[c],R+r,('o',*np.r_[c,ax,R,r,sq].round(5)))
    def dent(s,pts,w,a,n=10):   # groove (a>0) or ridge (a<0) along a curve
        P=spl(pts,n) if len(pts)>1 else np.array([pts[0],V(pts[0])+1e-4]); s.op('d',f_tube(P,1e-4),w,a,('d',*P.ravel().round(5)))
    def disp(s,fn,sig): s.disps.append(fn); s.sig.append(('disp',sig))
    def mask(s,name,fn,w): s.masks.setdefault(name,[]).append((fn,w)); s.sig.append(('m',name,w))
    def mtube(s,name,pts,r,w=.01,n=16): P=spl(pts,n) if len(pts)>1 else np.array([pts[0],V(pts[0])+1e-4]); s.mask(name,f_tube(P,r),w); s.sig.append(tuple(P.ravel().round(4))+tuple(np.atleast_1d(r).round(4)))
    def ev(s,P,dsp=True):   # P (N,3)
        P=np.asarray(P,dtype=f32); return s._blk(P[:,None,:],None,dsp)[:,0]
    def _blk(s,B,R,dsp=True):
        n=len(B); d=np.full(B.shape[:2],1e3,f32)
        C=B.mean(1) if R else None
        for m,fn,k,a in s.ops:
            if R:
                dc=fn(C); lim=(3*k if m=='d' else k)+R*2.2
                if m in 'us' or m=='d': idx=np.nonzero(dc<lim)[0]
                else: idx=np.arange(n)
                if len(idx)==0: continue
                X=B[idx]; dd=d[idx]
            else: idx=slice(None); X=B; dd=d
            e=fn(X)
            if m=='u':
                r=np.minimum(dd,e)
                if k>0: h=np.maximum(k-np.abs(dd-e),0)/k; r=r-h*h*h*k/6
            elif m=='s':
                e=-e; r=np.maximum(dd,e)
                if k>0: h=np.maximum(k-np.abs(dd-e),0)/k; r=r+h*h*h*k/6
            elif m=='i':
                r=np.maximum(dd,e)
                if k>0: h=np.maximum(k-np.abs(dd-e),0)/k; r=r+h*h*h*k/6
            else: r=dd+a*np.exp(-(np.maximum(e,0)/k)**2)
            d[idx]=r
        if dsp:
            for fn in s.disps: d=d+fn(B).astype(f32)
        return d
    def mesh(s,name,mat=None,cavh=(.03,.12),flip=False):
        v=s.vox*Q; key=hashlib.md5(repr((v,s.sig,cavh)).encode()).hexdigest()[:16]; fnm=f"{HERE}/cache/{key}.npz"; t0=time.time()
        if os.path.exists(fnm): z=np.load(fnm); vs,qs,ts,at=z['v'],z['q'],z['t'],{k[2:]:z[k] for k in z.files if k.startswith('a_')}
        else:
            lo=s.lo-4*v; dim=np.ceil((s.hi+4*v-lo)/v/8).astype(int); ex=8*v; R=ex*.5*1.7321
            gi=np.stack(np.meshgrid(*[np.arange(x) for x in dim],indexing='ij'),-1).reshape(-1,3)
            cen=(lo+(gi+.5)*ex-.5*v).astype(f32)
            pool=ThreadPoolExecutor(20)
            ch=np.array_split(np.arange(len(cen)),max(1,len(cen)//20000))
            dc=np.concatenate(list(pool.map(lambda i:s._blk(cen[i][:,None,:],None)[:,0],ch)))
            G=np.repeat(np.repeat(np.repeat(np.where(dc.reshape(dim)<0,-9*v,9*v).astype(f32),8,0),8,1),8,2)
            act=np.nonzero(np.abs(dc)<R*2.2)[0]
            o=np.stack(np.meshgrid(*[np.arange(8)]*3,indexing='ij'),-1).reshape(-1,3)*v
            def do(i):
                B=(lo+gi[i][:,None,:]*ex+o[None]).astype(f32); d=np.clip(s._blk(B,R),-9*v,9*v)
                for j,q in enumerate(i): a,b,c=gi[q]*8; G[a:a+8,b:b+8,c:c+8]=d[j].reshape(8,8,8)
            list(pool.map(do,np.array_split(act,max(1,len(act)//200)))); pool.shutdown()
            g=openvdb.FloatGrid(9*v); g.copyFromArray(G); del G
            vs,qs=g.convertToQuads(isovalue=0.); ts=np.zeros((0,3),np.uint32); vs=(vs*v+lo).astype(f32)
            # normals
            a=vs[qs[:,2]]-vs[qs[:,0]]; b=vs[qs[:,3]]-vs[qs[:,1]]; fn_=np.cross(a,b); N=np.zeros_like(vs)
            for j in range(4):
                for c in range(3): N[:,c]+=np.bincount(qs[:,j],fn_[:,c],len(vs)).astype(f32)
            N/=np.maximum(np.linalg.norm(N,axis=1),1e-12)[:,None]
            # orientation
            smp=np.random.default_rng(0).integers(0,len(vs),200); 
            if (s.ev(vs[smp]+N[smp]*v*1.5)-s.ev(vs[smp]-N[smp]*v*1.5)).mean()<0: qs=qs[:,::-1]; N=-N
            at={}
            def pe(X):
                pool=ThreadPoolExecutor(20); r=np.concatenate(list(pool.map(lambda c:s.ev(c,False),np.array_split(X,max(1,len(X)//20000))))); pool.shutdown(); return r
            d0=pe(vs)
            for nme,h in zip(('cav','cav2'),cavh): at[nme]=np.clip((pe(vs+N*h)-d0)/h,0,1.2)
            for nme,L in s.masks.items():
                m=np.zeros(len(vs),f32)
                for fn,w in L: m=np.maximum(m,np.clip(.5-fn(vs)/(2*w),0,1))
                at[nme]=m
            np.savez(fnm,v=vs,q=qs.astype(np.int32),t=ts,**{'a_'+k:x.astype(f32) for k,x in at.items()})
        ob=mkmesh(name,vs,qs,mat,at); ob['n']=len(vs); print(f"[{name}] {len(vs)} v {time.time()-t0:.1f}s",flush=True); return ob
class PartS(S):
    """one body part cut from a whole sculpt: whole surface kept near this part's own shapes, closed with a rounded cap inside the neighbour"""
    def __init__(s,full,tag,own=False,gap=.045):
        S.__init__(s,full.vox); s.full=full; s.gap=gap; s.own=own; s.p=S(full.vox)
        for o,t in zip(full.ops,full.tags):
            if t==tag and (own or o[0]=='u'): s.p.ops.append(o)
        s.lo,s.hi=full.tbb[tag]; s.lo=s.lo-gap; s.hi=s.hi+gap; s.masks=full.masks; s.disps=full.disps if own else []
        s.sig=[('part',tag,own,gap,tuple(np.round(np.r_[s.lo,s.hi],4)))]+full.sig+[tuple(str(t) for t in full.tags)]
    def _blk(s,B,R,dsp=True):
        if s.own:
            d=s.p._blk(B,R,False)
            if dsp:
                for fn in s.disps: d=d+fn(B).astype(f32)
            return d
        d=s.full._blk(B,R,dsp); e=s.p._blk(B,R,False)-s.gap; h=np.maximum(.02-np.abs(d-e),0)/.02; return np.maximum(d,e)+h*h*h*.02/6
def parts(sc,name,mat,own=False,suffix='body',gap=.045):
    """mesh every tag of a sculpt as its own closed object, named <name>.<tag>.<suffix>"""
    return [PartS(sc,t,own,gap).mesh(f'{name}.{t}.{suffix}',mat) for t in dict.fromkeys(sc.tags) if t and t in sc.tbb]
def tagof(sc,P):
    """which part each point belongs to"""
    T=[t for t in dict.fromkeys(sc.tags) if t and t in sc.tbb]; D=[]
    for t in T:
        p=S(sc.vox); p.ops=[o for o,g in zip(sc.ops,sc.tags) if g==t and o[0]=='u']; D.append(p.ev(P))
    return np.array(T)[np.argmin(D,0)]
def mkmesh(name,vs,qs,mat=None,at={},smooth=True):
    me=bpy.data.meshes.new(name); vs=np.asarray(vs,dtype=f32); qs=np.asarray(qs,dtype=np.int32); k=qs.shape[1]
    me.vertices.add(len(vs)); me.vertices.foreach_set('co',vs.ravel()); me.loops.add(qs.size); me.loops.foreach_set('vertex_index',qs.ravel())
    me.polygons.add(len(qs)); me.polygons.foreach_set('loop_start',np.arange(0,qs.size,k,dtype=np.int32))
    for n,a in at.items():
        a=np.asarray(a,dtype=f32)
        if a.ndim==1: me.attributes.new(n,'FLOAT','POINT').data.foreach_set('value',a)
        else: me.attributes.new(n,'FLOAT_VECTOR','POINT').data.foreach_set('vector',a.ravel())
    me.update(calc_edges=True)
    if smooth: me.polygons.foreach_set('use_smooth',np.ones(len(qs),bool))
    ob=bpy.data.objects.new(name,me); bpy.context.scene.collection.objects.link(ob)
    if mat: me.materials.append(mat)
    return ob
def tubemesh(name,paths,rad,mat,seg=8,at=None):   # many swept tubes -> one mesh
    VS=[];QS=[];o=0;T=[]
    for P,r in zip(paths,rad):
        P=np.array(P);n=len(P);r=rs(r,n);t=np.gradient(P,axis=0);t/=np.maximum(np.linalg.norm(t,axis=1),1e-9)[:,None]
        u=np.cross(t[0],V(0,0,1) if abs(t[0][2])<.9 else V(1,0,0));u/=np.linalg.norm(u);a=np.arange(seg)/seg*2*np.pi
        for i in range(n):
            u=u-t[i]*np.dot(u,t[i]);u/=np.linalg.norm(u);w=np.cross(t[i],u)
            VS.append(P[i]+r[i]*(np.cos(a)[:,None]*u+np.sin(a)[:,None]*w)); T.append(np.full(seg,i/(n-1)))
        i,j=np.meshgrid(np.arange(n-1),np.arange(seg),indexing='ij');i=i.ravel();j=j.ravel();jj=(j+1)%seg
        QS.append(o+np.stack([i*seg+j,i*seg+jj,(i+1)*seg+jj,(i+1)*seg+j],1));o+=n*seg
    return mkmesh(name,np.vstack(VS),np.vstack(QS),mat,{'t':np.concatenate(T)})
def ropepaths(P,r,tw=9.,st=3):   # twisted rope strands around path
    P=np.array(P);L=np.r_[0,np.cumsum(np.linalg.norm(np.diff(P,axis=0),axis=1))];n=max(8,int(L[-1]/(r*.9)));t=np.linspace(0,L[-1],n)
    X=np.stack([np.interp(t,L,P[:,i]) for i in range(3)],1);T=np.gradient(X,axis=0);T/=np.linalg.norm(T,axis=1)[:,None]
    u=np.cross(T[0],V(.13,.2,1));u/=np.linalg.norm(u);out=[[] for _ in range(st)]
    for i in range(n):
        u=u-T[i]*np.dot(u,T[i]);u/=np.linalg.norm(u);w=np.cross(T[i],u);a=t[i]/r/tw*2*np.pi*1.4
        for s in range(st): b=a+s*2*np.pi/st; out[s].append(X[i]+r*.5*(math.cos(b)*u+math.sin(b)*w))
    return out,[r*.58]*st
def rope(name,plist,r,mat):
    PP=[];RR=[]
    for P in plist: a,b=ropepaths(P,r);PP+=a;RR+=b
    return tubemesh(name,PP,RR,mat,7)
def chain(name,plist,r,mat,seg=10):  # links along path
    PP=[]
    for P in plist:
        P=np.array(P);L=np.r_[0,np.cumsum(np.linalg.norm(np.diff(P,axis=0),axis=1))];st=r*5.2;n=max(2,int(L[-1]/st));t=(np.arange(n)+.5)/n*L[-1]
        X=np.stack([np.interp(t,L,P[:,i]) for i in range(3)],1);T=np.gradient(X,axis=0)
        for i in range(n):
            F=frame_to(T[i],(0.3,.2,1));u=F[:,0] if i%2 else F[:,1];z=F[:,2];a=np.linspace(0,2*np.pi,15)
            sx=2.1*r;sz=3.6*r;PP.append(X[i]+np.outer(np.sign(np.cos(a))*np.abs(np.cos(a))**.8*sx,u)+np.outer(np.sin(a)*sz,z))
    return tubemesh(name,PP,[r]*len(PP),mat,seg)
def proj(sd,P,off=0.,it=6):     # project points onto sculpt surface
    P=np.array(P,dtype=float);h=.004
    def g(P): return np.stack([sd.ev(P+e)-sd.ev(P-e) for e in np.eye(3)*h],1)/(2*h)
    for _ in range(it):
        n=g(P);n/=np.maximum(np.linalg.norm(n,axis=1),1e-6)[:,None];P=P-n*(sd.ev(P)[:,None]-off)*.9
    n=g(P);return P,n/np.maximum(np.linalg.norm(n,axis=1),1e-6)[:,None]
def strap(name,sd,P,w,th,mat,closed=True,smooth=4,off=.004,n=140):
    P=np.array(P,dtype=float)
    P=spl(np.vstack([P,P[:1]]) if closed else P,n); 
    if closed:P=P[:-1]
    X,N=proj(sd,P,off)
    def sm(A):
        for _ in range(smooth): 
            B=(np.roll(A,1,0)+A*2+np.roll(A,-1,0))/4
            if not closed:B[0]=A[0];B[-1]=A[-1]
            A=B
        return A
    X=sm(X);N=sm(N);N/=np.linalg.norm(N,axis=1)[:,None];T=np.roll(X,-1,0)-np.roll(X,1,0)
    if not closed:T[0]=X[1]-X[0];T[-1]=X[-1]-X[-2]
    T/=np.linalg.norm(T,axis=1)[:,None];B=np.cross(N,T);prof=[(-1,0),(-1,.7),(-.85,1),(-.4,1.12),(.4,1.12),(.85,1),(1,.7),(1,0)]
    m=len(prof);VS=np.stack([X+B*(a*w/2)+N*(b*th) for a,b in prof],1).reshape(-1,3);k=len(X);i,j=np.meshgrid(np.arange(k if closed else k-1),np.arange(m),indexing='ij');i=i.ravel();j=j.ravel();ii=(i+1)%k;jj=(j+1)%m
    ob=mkmesh(name,VS,np.stack([i*m+j,ii*m+j,ii*m+jj,i*m+jj],1),mat,{'t':np.repeat(np.linspace(0,1,k),m),'e':np.tile([1,1,.6,0,0,.6,1,1],k)}); return ob,X,N
def flap(name,top,down,L,mat,nu=50,nv=40,fold=.03,nf=5,rag=.12,th=.012,sd=0,out=(0,-1,0),taper=0.,curl=0.,avoid=None):
    rg=np.random.default_rng(sd);top=spl(top,nu);dn=nrm(down);ou=nrm(out);u=np.linspace(0,1,nu);v=np.linspace(0,1,nv);ph=rg.random()*6
    U,W=np.meshgrid(u,v,indexing='ij');pu=np.stack([u*7+sd*3,u*0,u*0],1);le=L*(1+rag*2*fbm(pu,1.3,3,sd))[:,None]
    f=fold*(np.sin(U*nf*6.28+ph+W*1.5*rg.normal())+.5*np.sin(U*nf*13.1+ph*2))*(.25+W);c=top.mean(0)
    P=top[:,None,:]+dn*(W*le)[...,None]+ou*(f+curl*W**2)[...,None]; P=P+(c-top)[:,None,:]*(taper*W)[...,None]
    P=P+ou*(fbm(np.stack([U*3,W*3,U*0+sd],-1),1.5,3,sd)*fold)[...,None]
    P=P.reshape(-1,3)
    if avoid is not None:
        d=avoid.ev(P);h=.01;g=np.stack([avoid.ev(P+e)-avoid.ev(P-e) for e in np.eye(3)*h],1);g/=np.maximum(np.linalg.norm(g,axis=1),1e-6)[:,None];P=P+g*np.maximum(.02+th-d,0)[:,None]
    i,j=np.meshgrid(np.arange(nu-1),np.arange(nv-1),indexing='ij');i=i.ravel();j=j.ravel()
    ob=mkmesh(name,P,np.stack([i*nv+j,(i+1)*nv+j,(i+1)*nv+j+1,i*nv+j+1],1),mat,{'t':W.ravel(),'u':U.ravel()})
    m=ob.modifiers.new('s','SOLIDIFY');m.thickness=th;m.offset=0;m=ob.modifiers.new('b','SUBSURF');m.levels=m.render_levels=1;return ob
def hair(name,roots,dirs,L,r,mat,seg=7,grav=(0,0,-.5),frizz=.02,clump=0,clr=.7,seed=0,nor=None,taper=True,curlamp=0.,curlf=4.):
    rg=np.random.default_rng(seed);n=len(roots);roots=np.asarray(roots,dtype=float);dirs=np.asarray(dirs,dtype=float);L=np.broadcast_to(np.asarray(L,dtype=float),(n,));t=np.linspace(0,1,seg)
    g=V(grav);P=np.zeros((n,seg,3));P[:,0]=roots;d=dirs/np.maximum(np.linalg.norm(dirs,axis=1),1e-9)[:,None]
    for i in range(1,seg):
        d=d+g/(seg-1)+rg.normal(size=(n,3))*frizz;d/=np.linalg.norm(d,axis=1)[:,None];P[:,i]=P[:,i-1]+d*(L/(seg-1))[:,None]
    if clump:
        nc=max(1,n//clump);ci=rg.choice(n,nc,replace=False);C=roots[ci];near=np.zeros(n,int)
        for a in np.array_split(np.arange(n),max(1,n//4000)): near[a]=((roots[a][:,None]-C[None])**2).sum(-1).argmin(1)
        w=(clr*t**.8)[None,:,None];tgt=P[ci][near]
        if curlamp: a=t*curlf*6.28+rg.random(nc)[:,None]*6.28;tgt=tgt+(curlamp*t[None,:,None])*np.stack([np.cos(a),np.sin(a),np.sin(a*.7)],-1)[near]
        P=P*(1-w)+tgt*w
        P[:,0]=roots
    return curves(name,P,r,mat,rg,taper)
def curves(name,P,r,mat,rg=None,taper=True):
    n,seg=P.shape[:2];cu=bpy.data.hair_curves.new(name);cu.add_curves([seg]*n);cu.position_data.foreach_set('vector',P.astype(f32).ravel())
    t=np.linspace(0,1,seg);rad=np.broadcast_to(np.asarray(r,dtype=float).reshape(-1,1) if not np.isscalar(r) else r,(n,seg))*((1-.75*t**2) if taper else 1)
    a=cu.attributes.get('radius') or cu.attributes.new('radius','FLOAT','POINT');a.data.foreach_set('value',rad.astype(f32).ravel())
    rg=rg or np.random.default_rng(1);cu.attributes.new('rnd','FLOAT','CURVE').data.foreach_set('value',rg.random(n).astype(f32));cu.attributes.new('ht','FLOAT','POINT').data.foreach_set('value',np.tile(t,n).astype(f32))
    ob=bpy.data.objects.new(name,cu);bpy.context.scene.collection.objects.link(ob);cu.materials.append(mat);return ob
def scatter(ob,n,seed=0,where=None):  # random surface points & normals of an object mesh
    me=ob.data;v=np.zeros(len(me.vertices)*3,f32);me.vertices.foreach_get('co',v);v=v.reshape(-1,3);k=len(me.loops)//len(me.polygons)
    q=np.zeros(len(me.loops),np.int32);me.loops.foreach_get('vertex_index',q);q=q.reshape(-1,k);a=v[q[:,2]]-v[q[:,0]];b=v[q[:,3 if k==4 else 1]]-v[q[:,1 if k==4 else 0]];N=np.cross(a,b)*(1 if k==4 else -1);A=np.linalg.norm(N,axis=1);C=v[q].mean(1)
    if where is not None:A=A*np.clip(where(C),0,1)
    rg=np.random.default_rng(seed);i=rg.choice(len(q),n,p=A/A.sum());w=rg.dirichlet([1]*k,n);return (v[q[i]]*w[...,None]).sum(1),N[i]/np.maximum(np.linalg.norm(N[i],axis=1),1e-12)[:,None]
def group(obs,loc=(0,0,0),R=None,sc=1.):
    from mathutils import Matrix
    M=np.eye(4);M[:3,:3]=(np.eye(3) if R is None else R)*sc;M[:3,3]=loc;M=Matrix(M.tolist())
    for o in obs:o.matrix_world=M@o.matrix_world
    return obs
# ---------- shader DSL
class NT:
    def __init__(s,name):
        s.m=bpy.data.materials.new(name);s.m.use_nodes=True;s.t=s.m.node_tree;s.n=s.t.nodes;s.n.clear();s.out=s.n.new('ShaderNodeOutputMaterial')
    def new(s,t,**k):
        n=s.n.new(t)
        for a,b in k.items():setattr(n,a,b)
        return n
    def put(s,sock,v):
        if hasattr(v,'is_output') or hasattr(v,'links'):s.t.links.new(v,sock)
        elif v is not None:
            if hasattr(sock.default_value,'__len__') and not np.isscalar(v):sock.default_value=tuple(v)+((1,) if len(v)==3 and len(sock.default_value)==4 else ())
            else:sock.default_value=v
    def obj(s):return s.new('ShaderNodeTexCoord').outputs['Object']
    def scl(s,v,sc):n=s.new('ShaderNodeVectorMath',operation='MULTIPLY');s.put(n.inputs[0],v);n.inputs[1].default_value=sc;return n.outputs[0]
    def noise(s,sc,det=4,ro=.55,vec=None,dist=0):
        n=s.new('ShaderNodeTexNoise');n.inputs['Scale'].default_value=sc;n.inputs['Detail'].default_value=det;n.inputs['Roughness'].default_value=ro;n.inputs['Distortion'].default_value=dist;s.put(n.inputs['Vector'],vec or s.obj());return n.outputs[0]
    def vor(s,sc,feat='F1',vec=None,rnd=1):
        n=s.new('ShaderNodeTexVoronoi',feature=feat);n.inputs['Scale'].default_value=sc;n.inputs['Randomness'].default_value=rnd;s.put(n.inputs['Vector'],vec or s.obj());return n
    def attr(s,nm):return s.new('ShaderNodeAttribute',attribute_name=nm).outputs['Fac']
    def info(s):return s.new('ShaderNodeObjectInfo').outputs['Random']
    def ma(s,op,a,b=None,c=None,cl=False):
        n=s.new('ShaderNodeMath',operation=op,use_clamp=cl);s.put(n.inputs[0],a);s.put(n.inputs[1],b)
        if c is not None:s.put(n.inputs[2],c)
        return n.outputs[0]
    def mr(s,v,a,b,c=0.,d=1.):
        n=s.new('ShaderNodeMapRange',interpolation_type='SMOOTHSTEP');s.put(n.inputs[0],v)
        for i,x in enumerate((a,b,c,d)):n.inputs[i+1].default_value=x
        return n.outputs[0]
    def mix(s,f,a,b,bl='MIX'):
        n=s.new('ShaderNodeMix',data_type='RGBA',blend_type=bl);s.put(n.inputs[0],f);s.put(n.inputs[6],a);s.put(n.inputs[7],b);return n.outputs[2]
    def ramp(s,f,st):
        n=s.new('ShaderNodeValToRGB');e=n.color_ramp.elements
        while len(e)<len(st):e.new(.5)
        for x,(p,c) in zip(e,st):x.position=p;x.color=(*c,1)
        s.put(n.inputs[0],f);return n.outputs[0]
    def bump(s,h,st=.5,d=.01,nor=None):
        n=s.new('ShaderNodeBump');n.inputs['Strength'].default_value=st;n.inputs['Distance'].default_value=d;s.put(n.inputs['Height'],h);s.put(n.inputs['Normal'],nor);return n.outputs[0]
    def bsdf(s,col,rough=.5,nor=None,metal=0,spec=.5,sss=0,sssr=(1,.3,.15),ssss=.05,em=None,ems=0,coat=0,coatr=.2,sheen=0,alpha=None,trans=0):
        n=s.new('ShaderNodeBsdfPrincipled');P=lambda k,v:s.put(n.inputs[k],v)
        P('Base Color',col);P('Roughness',rough);P('Metallic',metal);P('Specular IOR Level',spec);P('Normal',nor)
        if sss:P('Subsurface Weight',sss);P('Subsurface Radius',sssr);P('Subsurface Scale',ssss)
        if ems:P('Emission Color',em);P('Emission Strength',ems)
        if coat:P('Coat Weight',coat);P('Coat Roughness',coatr);P('Coat Normal',nor)
        if sheen:P('Sheen Weight',sheen)
        if trans:P('Transmission Weight',trans)
        if alpha is not None:P('Alpha',alpha)
        s.t.links.new(n.outputs[0],s.out.inputs[0]);return s.m
