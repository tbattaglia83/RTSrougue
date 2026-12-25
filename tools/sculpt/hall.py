from hum import *
# ---------- instanced rounded blocks
def bricks(name,items,mat,rd=.03,rough=.012,grid=(-1,-.8,-.3,.3,.8,1),seed=0,sd=None):
    """items: (centre, half sizes, R). one mesh, attrs rnd (per block) and lp (local coordinate, long axis = z)"""
    g=np.array(grid,float);n=len(g);I=np.stack(np.meshgrid(*[np.arange(n)]*3,indexing='ij'),-1).reshape(-1,3);sf=((I==0)|(I==n-1)).any(1);mp=-np.ones(len(I),int);mp[sf]=np.arange(sf.sum());U=g[I[sf]];ix=lambda a,b,c:mp[(a*n+b)*n+c]
    q=[];i,j=np.meshgrid(np.arange(n-1),np.arange(n-1),indexing='ij');i=i.ravel();j=j.ravel();o=np.zeros_like(i)
    for ax in range(3):
        for e in (0,n-1):
            def id_(a,b): t=[None]*3;t[ax]=o+e;t[(ax+1)%3]=a;t[(ax+2)%3]=b;return ix(*t)
            f=np.stack([id_(i,j),id_(i+1,j),id_(i+1,j+1),id_(i,j+1)],1);q.append(f if e else f[:,::-1])
    q=np.concatenate(q);rg=np.random.default_rng(seed);N=len(items);C=np.array([V(a[0]) for a in items]);H=np.array([V(a[1]) for a in items]);RR=np.array([np.eye(3) if a[2] is None else a[2] for a in items])
    p=U[None]*H[:,None];r=np.minimum(rd,H.min(1)*.7)[:,None,None];c=np.clip(p,-(H[:,None]-r),H[:,None]-r);d=p-c;l=np.linalg.norm(d,axis=2,keepdims=True);p=c+r*d/np.maximum(l,1e-6)
    W=C[:,None]+np.einsum('nij,nkj->nki',RR,p);W=W.reshape(-1,3);off=np.repeat(np.arange(N)*7.31,len(U))
    if rough: W=W+np.stack([fbm(W+np.stack([off,off*.3,off*0],1),2.2/max(H.mean(),.05)*.35,2,k+seed) for k in range(3)],1)*rough*2
    la=H.argmax(1);lp=np.stack([np.take_along_axis(p,((la+k)%3)[:,None,None].repeat(len(U),1),2)[...,0] for k in (1,2,0)],-1)+np.arange(N)[:,None,None]*V(1.7,.9,2.3)
    return mkmesh(name,W,(q[None]+np.arange(N)[:,None,None]*len(U)).reshape(-1,4),mat,{'rnd':np.repeat(rg.random(N),len(U)),'lp':lp.reshape(-1,3)})
def ao(n,d=.2): a=n.new('ShaderNodeAmbientOcclusion',samples=4);a.inputs['Distance'].default_value=d;return n.mr(a.outputs['AO'],.25,.85,1,0)
def topmask(n,a=.4,b=.8): g=n.new('ShaderNodeNewGeometry');s=n.new('ShaderNodeSeparateXYZ');n.put(s.inputs[0],g.outputs['Normal']);return n.mr(s.outputs[2],a,b)
@memo
def blockm(a='#a9a59a',b='#6f7078',c='#b79b78',moss=.5):
    n=NT('block');r=n.attr('rnd');col=n.ramp(r,[(0,h(b)),(.35,h(a)),(.6,h('#8b8a88')),(.8,h(c)),(1,h('#97a0a8'))]);col=n.mix(n.mr(n.noise(5,7,.7),.35,.7,0,.6),col,h('#5a5752'));col=n.mix(n.mr(n.noise(1.2,5),.5,.7,0,.35),col,h('#c9b48c'));pt=n.new('ShaderNodeNewGeometry').outputs['Pointiness'];col=n.mix(n.mr(pt,.53,.62,0,.55),col,h('#ddd6c4'))
    col=n.mix(n.ma('MULTIPLY',ao(n,.12),.85),col,h('#211b18'));col=n.mix(n.ma('MULTIPLY',topmask(n),n.mr(n.noise(3,6,.7),.66-.25*moss,.74-.2*moss)),col,n.mix(n.noise(12,4),h('#4a6a20'),h('#7f9a38')))
    hh=n.ma('ADD',n.noise(9,8,.7),n.ma('MULTIPLY',n.noise(45,5,.7),.4));return n.bsdf(col,n.mr(n.noise(8,4),.3,.7,.6,.85),n.bump(hh,.7,.035),spec=.4)
@memo
def shinglem(a='#2f6fd6',b='#17439c'):
    n=NT('shingle');r=n.attr('rnd');col=n.ramp(r,[(0,h(b)),(.3,h('#2257b8')),(.6,h(a)),(.82,h('#4b86dc')),(.93,h('#2a4f8c')),(1,h('#5a7a9c'))]);lp=n.new('ShaderNodeAttribute',attribute_name='lp').outputs['Vector'];g=n.noise(3,5,.7,n.scl(lp,(14,14,2)))
    col=n.mix(n.mr(g,.45,.75,0,.5),col,h('#0e2458'));col=n.mix(n.mr(n.new('ShaderNodeNewGeometry').outputs['Pointiness'],.53,.6,0,.6),col,h('#9cc0ee'));col=n.mix(n.ma('MULTIPLY',ao(n,.1),.8),col,h('#070d22'));col=n.mix(n.mr(n.noise(1.6,7,.72),.6,.7,0,.55),col,h('#6a7f3a'))
    return n.bsdf(col,n.mr(g,.3,.7,.38,.65),n.bump(n.ma('ADD',g,n.ma('MULTIPLY',n.noise(25,5),.5)),.6,.02),spec=.5)
@memo
def beamm(a='#7a4a28',b='#3c2110'):
    n=NT('beam');lp=n.new('ShaderNodeAttribute',attribute_name='lp').outputs['Vector'];g=n.noise(2,6,.65,n.scl(lp,(9,9,.9)),.8);g2=n.noise(5,4,.7,n.scl(lp,(14,14,.8)));col=n.mix(n.mr(g,.36,.66),h(b),h(a));col=n.mix(n.mr(n.attr('rnd'),0,1,0,.35),col,h('#9a6a3c'));col=n.mix(n.mr(g2,.56,.7,0,.75),col,h('#1a0d06'))
    col=n.mix(n.mr(n.new('ShaderNodeNewGeometry').outputs['Pointiness'],.53,.61,0,.65),col,h('#c89a62'));col=n.mix(n.ma('MULTIPLY',ao(n,.1),.7),col,h('#120804'));return n.bsdf(col,n.mr(g,.3,.7,.5,.78),n.bump(n.ma('ADD',g,n.ma('MULTIPLY',g2,.7)),.7,.02),spec=.35)
@memo
def plaster():
    n=NT('plaster');col=n.mix(n.mr(n.noise(2.2,7,.68),.35,.68),h('#f0e2c0'),h('#cdb488'));col=n.mix(n.mr(n.noise(7,6,.7),.58,.75,0,.6),col,h('#a98a60'));v=n.vor(1.7,'DISTANCE_TO_EDGE');col=n.mix(n.ma('MULTIPLY',n.mr(v.outputs[0],.012,.0),n.mr(n.noise(1.5,3),.5,.6)),col,h('#5a4630'));col=n.mix(n.ma('MULTIPLY',ao(n,.3),.75),col,h('#5e4426'));return n.bsdf(col,.85,n.bump(n.noise(14,7,.65),.6,.03),spec=.2)
@memo
def pane(e=1.5):
    n=NT('pane');v=n.vor(7,'F1');c=n.mix(n.ma('MULTIPLY',v.outputs[0],1.1,cl=True),(1,.5,.1),(1,.24,.02));return n.bsdf((.2,.08,.02),.12,n.bump(v.outputs[0],.3,.02),em=c,ems=n.ma('MULTIPLY',n.mr(n.noise(1.6,3),.3,.7,.6,1.3),e),coat=.5)
@memo
def darkm(): n=NT('dark');return n.bsdf((.03,.022,.018),.9)
# ---------- pieces
def slope(P,L,w,tl,rg,shp=1.):
    """shingles on a surface P(u,s): u along eave, s eave->ridge"""
    it=[];ns=int(L/tl)+1
    for r in range(ns):
        s=(r+.25)/ns;a,b=P(0,s),P(1,s);ln=np.linalg.norm(b-a);n=max(1,int(round(ln/w)));e=.004
        for k in range(-(r%2),n):
            u0=(k+.5*(r%2))/n;u1=u0+1/n;u0=max(u0,0);u1=min(u1,1)
            if u1-u0<.25/n: continue
            u=(u0+u1)/2;c=P(u,s);x=nrm(P(min(u+e,1),s)-P(max(u-e,0),s));y=nrm(P(u,min(s+e,1))-P(u,max(s-e,0)));z=nrm(np.cross(x,y));y=np.cross(z,x);R=np.stack([x,y,z],1)@rot('x',-7+rg.normal()*2.)@rot('z',rg.normal()*2.2)
            it.append((c+z*(.035+.01*rg.random())-y*rg.random()*.04,V((u1-u0)*ln*.485,tl*.86,.024),R))
    return it
def under(name,P,nu=30,ns=24,th=.07):
    U,S_=np.meshgrid(np.linspace(0,1,nu),np.linspace(0,1,ns),indexing='ij');X=np.array([P(u,s) for u,s in zip(U.ravel(),S_.ravel())]);i,j=np.meshgrid(np.arange(nu-1),np.arange(ns-1),indexing='ij');i=i.ravel();j=j.ravel();o=mkmesh(name,X,np.stack([i*ns+j,(i+1)*ns+j,(i+1)*ns+j+1,i*ns+j+1],1),darkm());m=o.modifiers.new('s','SOLIDIFY');m.thickness=th;m.offset=-1;return o
def beam(a,b,w,d,out=(0,-1,0)):
    a=V(a);b=V(b);z=nrm(b-a);y=nrm(V(out)-z*np.dot(V(out),z));return ((a+b)/2,V(w/2,d/2,np.linalg.norm(b-a)/2),np.stack([np.cross(y,z),y,z],1))
class Build:
    def __init__(s,name,seed=0): s.n=name;s.sh=[];s.bm=[];s.st=[];s.o=[];s.rg=np.random.default_rng(seed);s.ir=S(.011);s.br=S(.0095);s.pn=[];s.bl=[];s.k=0
    def gable(s,F,hw,ln,rise,w=.27,tl=.21,sag=.1,board=.13,ends=(1,1)):
        z=lambda t:rise*(t-.13*math.sin(math.pi*t))
        def Pf(q): return (lambda u,t:F(q*hw*(1-t),(-ln+2*ln*u)*q,z(t)-sag*math.sin(math.pi*u)*t+.05*(1-t)**6))
        for q in (1,-1):
            P=Pf(q);L=math.hypot(hw,rise)*F.s;s.sh+=slope(P,L,w,tl,s.rg);s.o.append(under(s.n+'_u%d'%s.k,P));s.k+=1
            for e in (0,1):
                if not ends[e]: continue
                Q=[P((0 if (e==0)==(q>0) else 1),t)+F.R@V(0,(-1 if e==0 else 1)*.02,-.05) for t in np.linspace(-.02,1.0,7)]
                for i in range(6): s.bm.append(beam(Q[i],Q[i+1]+(Q[i+1]-Q[i])*.05,board,.07,F.R@V(0,-1,0)))
        for i in range(int(2*ln*F.s/.3)): u=(i+.5)/int(2*ln*F.s/.3);s.sh.append((F(0,-ln+2*ln*u,rise-sag*math.sin(math.pi*u)+.05),V(.12,.17,.05),F.R@rot('x',4+s.rg.normal()*3)))
    def window(s,F,w,h_,arch=False,shut=True):
        s.pn.append((F(0,.0,0),V(w/2,.02,h_/2),F.R));b=lambda a,c,ww=.09,d=.12:s.bm.append(beam(F(*a),F(*c),ww,d,F.R@V(0,-1,0)))
        b((-w/2-.03,-.04,-h_/2-.05),(-w/2-.03,-.04,h_/2+.05));b((w/2+.03,-.04,-h_/2-.05),(w/2+.03,-.04,h_/2+.05));b((-w/2-.1,-.05,h_/2+.05),(w/2+.1,-.05,h_/2+.05),.1,.14);b((-w/2-.12,-.08,-h_/2-.05),(w/2+.12,-.08,-h_/2-.05),.08,.22)
        s.ir.cone(F(0,-.03,-h_/2),F(0,-.03,h_/2),.017,k=0)
        for z in (-.17,.17): s.ir.cone(F(-w/2,-.03,z*h_/.5),F(w/2,-.03,z*h_/.5),.014,k=0)
        if shut:
            for q in (1,-1):
                R=F.R@rot('z',q*18)
                for i in range(3): s.bl.append((F(q*(w/2+.13+i*.105),-.08-.035*i,0),V(.05,.018,h_/2+.02),R))
                for z in (-.3,.3): s.bm.append((F(q*(w/2+.235),-.13,z*h_),V(.15,.014,.03),R))
    def banner(s,top,ex,L,seed,out=(0,-1,0),dev=True):
        ex=V(ex);W=np.linalg.norm(ex);o=flap(s.n+'_ban%d'%seed,[V(top)+ex*u for u in np.linspace(-.5,.5,6)],(0,0,-1),L,hcloth(dev='#f0b83c'),70,90,.035,2,.03,.014,seed,out,curl=.06);me=o.data;N=len(me.vertices);u=np.zeros(N,f32);v=u.copy();me.attributes['u'].data.foreach_get('value',u);me.attributes['t'].data.foreach_get('value',v);co=np.zeros(N*3,f32);me.vertices.foreach_get('co',co);co=co.reshape(-1,3)
        co[:,2]+=np.abs(u-.5)*2*(v**4)*L*.18*1.;me.vertices.foreach_set('co',co.ravel());x=(u-.5)*W;y=(.47-v)*L;d=beld(x,y,W*1.75);me.attributes.new('em','FLOAT','POINT').data.foreach_set('value',np.clip(.5-d/.015,0,1).astype(f32));e=np.minimum(.5*W-np.abs(x),9);me.attributes.new('em2','FLOAT','POINT').data.foreach_set('value',(((e>.035*W)&(e<.085*W))|((v>.04)&(v<.07))).astype(f32));s.o.append(o)
        n_=nrm(ex);s.br.ell(V(top)+n_*(W/2+.1),.055,k=0);s.br.ell(V(top)-n_*(W/2+.1),.055,k=0);s.bm.append(beam(V(top)-n_*(W/2+.09),V(top)+n_*(W/2+.09),.05,.05))
    def lantern(s,p):
        p=V(p);s.ir.tube([p+V(0,.25,.32),p+V(0,.1,.36),p+V(0,0,.28),p+V(0,0,.18)],.018,10,k=0);s.ir.cone(p+V(0,0,.12),p+V(0,0,.2),.1,.02,k=0);s.ir.cyl(p-V(0,0,.14),p-V(0,0,.11),.09,.01);[s.ir.cone(p+V(.07*math.cos(a),.07*math.sin(a),-.12),p+V(.07*math.cos(a),.07*math.sin(a),.13),.01,k=0) for a in (0.78,2.35,3.93,5.5)];s.pn.append((p,V(.05,.05,.1),None))
    def wall(s,F,x0,x1,z0,z1,ch=.27,wd=.5,th=.1,batter=0.,holes=()):
        """courses of blocks in the plane y=0 of frame F"""
        z=z0;r=0
        while z<z1-.05:
            c=min(ch*s.rg.uniform(.85,1.15),z1-z);c=z1-z if z1-z-c<.12 else c;x=x0-(r%2)*wd*.4
            while x<x1-.02:
                w=wd*s.rg.uniform(.65,1.3);a=max(x,x0);b=min(x+w,x1);b=x1 if x1-b<.14 else b;x=b
                if b-a<.05: continue
                m=((a+b)/2,z+c/2)
                if any(hh_(m[0],m[1]) for hh_ in holes): continue
                s.st.append((F(m[0],batter*(m[1]-z0)-s.rg.random()*.045,m[1]),V((b-a)/2-.012,th,c/2-.012),F.R@eul(s.rg.normal()*1.2,s.rg.normal()*1.2,s.rg.normal()*1.2)))
            z+=c;r+=1
    def done(s,glow=1.5):
        n=s.n
        if s.sh:s.o.append(bricks(n+'_sh',s.sh,shinglem(),.014,.006,(-1,-.75,0,.75,1)))
        if s.bm:s.o.append(bricks(n+'_bm',s.bm,beamm(),.02,.012,(-1,-.9,-.5,0,.5,.9,1),1))
        if s.st:s.o.append(bricks(n+'_st',s.st,blockm(),.045,.016,seed=2))
        if s.pn:s.o.append(bricks(n+'_pn',s.pn,pane(glow),.005,0,(-1,1)))
        if s.bl:s.o.append(bricks(n+'_bl',s.bl,shinglem('#3a76d8','#1c4aa4'),.01,.005,(-1,-.8,0,.8,1),3))
        if s.ir.ops:s.ir.disp(lambda p:fbm(p,12,3,3)*.006,'l');s.o.append(s.ir.mesh(n+'_ir',iron('#57504a',.35)))
        if s.br.ops:s.br.disp(lambda p:fbm(p,8,3,3)*.006,'hb');s.o.append(s.br.mesh(n+'_br',hbrass()))
        return s.o
def solid(name,items,mat): return bricks(name,items,mat,.02,0,(-1,-.5,0,.5,1))
def clod(name,rx=4.3,ry=3.9,dep=2.9,seed=3,path=None,runes=True,excl=None):
    o=[];b=S(.045);rg=np.random.default_rng(seed);b.ell((0,0,-.75),(rx,ry,.95),k=.3);b.ell((0,.1,-1.3),(rx*.75,ry*.75,1.),k=.6)
    for i in range(15): a=i*2.4;r=(i+.5)/15;x,y=rx*.72*math.sqrt(r)*math.cos(a),ry*.72*math.sqrt(r)*math.sin(a);L=dep*(1.05-.65*r)*rg.uniform(.75,1.1);b.cone((x,y,-1.1),(x*.7+.1,y*.7,-1.0-L),.75-.25*r,.06,k=.35)
    b.op('i',lambda P:P[...,2]+.02,.22,sig='top');b.disp(lambda p:np.clip(-p[...,2]*2.2,.04,1)*(ridge(p+fbm(p,.6,2,6)[...,None]*.5,(.7,.7,1.6),5,seed)*.3+np.abs(vn(p,(1.2,1.2,.6),8))*.25-.05)+fbm(p,1.1,4,3)*.05,('cl',seed))
    n=NT('clodm');t=topmask(n,.5,.8);g=n.noise(1.6,8,.68);col=n.mix(n.mr(g,.35,.68),h('#5c5048'),h('#a08f78'));z=n.new('ShaderNodeSeparateXYZ');n.put(z.inputs[0],n.obj());dz=n.mr(n.ma('ADD',z.outputs[2],n.ma('MULTIPLY',n.noise(3,5),.35)),-.35,-.0);col=n.mix(dz,col,h('#5a3c22'));grs=n.mix(n.noise(4,6,.7),h('#3f6a1a'),h('#86a83a'));col=n.mix(t,col,grs);col=n.mix(n.mr(n.attr('cav'),.35,.95,.85,0),col,h('#1c1512'))
    if path: 
        d=n.new('ShaderNodeVectorMath',operation='DISTANCE');n.put(d.inputs[0],n.scl(n.obj(),(1.,.45,0)));d.inputs[1].default_value=(path[0],path[1]*.45,0);col=n.mix(n.mr(n.ma('ADD',d.outputs[1],n.ma('MULTIPLY',n.noise(3,5),.8)),1.35,1.05),col,n.mix(g,h('#7a5a38'),h('#b8945f')))
    o.append(b.mesh(name+'_clod',n.bsdf(col,.85,n.bump(n.ma('ADD',n.noise(6,8,.7),n.ma('MULTIPLY',n.noise(35,5,.7),.4)),.7,.06),spec=.3),(.08,.3)))
    r,N=scatter(o[0],42000,5,lambda p:((p[:,2]>-1.)&~(excl(p) if excl else p[:,0]>99))*1.);k=N[:,2]>.55;r=r[k];rg=np.random.default_rng(4);D=np.c_[rg.normal(size=(len(r),2))*.45,np.ones(len(r))];o.append(hair(name+'_gr',r-V(0,0,.02),D,rg.uniform(.08,.24,len(r)),.0095,grass('#4f7a1e','#a8c048'),5,(.2,0,-.8),.06,12,.35,5))
    if runes:
        PS=[];zr=-1.25
        rr=lambda a,t:V((rx+.28+.5*t)*math.cos(a),(ry+.28+.5*t)*math.sin(a),zr-.34*t)
        for t in (0,1): PS+=[np.array([rr(a,t) for a in np.linspace(0,6.2832,160)])]
        an=np.linspace(0,6.2832,13);ci=lambda x,y,q,a0=0,a1=6.2832,n=13:[(x+q*math.cos(t),y+q*math.sin(t)) for t in np.linspace(a0,a1,n)];M=26
        G=[[ci(.5,.5,.4),ci(.5,.5,.12)],[ci(.5,.5,.4,.9,5.4),ci(.75,.5,.1)],[[(.5,.05),(.5,.95)],ci(.5,.95,.38,3.3,6.12)],[[(.08+.84*t,.5+.3*math.sin(t*12.56)) for t in np.linspace(0,1,17)],ci(.5,.9,.07),ci(.5,.1,.07)],[[(.5,.05),(.9,.5),(.5,.95),(.1,.5),(.5,.05)],ci(.5,.5,.1)],[[(.5+.045*t*math.cos(t),.5+.045*t*math.sin(t)) for t in np.linspace(0,9.4,24)]],[ci(.5,.3,.25),[(.5,.55),(.5,.95)],[(.2,.75),(.8,.75)]],[ci(.3,.5,.22),ci(.7,.5,.22)]]
        for i in range(M):
            for gl in G[(i*5+i//8)%8]: PS.append(np.array([rr(6.2832*(i+.12+.62*x)/M,.17+.66*y) for x,y in gl]))
        o.append(tubemesh(name+'_runes',PS,[.03,.03]+[.021]*(len(PS)-2),emit((.05,.33,1),1.7),6));o[-1].visible_shadow=False
    return o
def hall(pos=(0,0,0),rt=0.,sc=1.,on_clod=True,runes=True,glow=1.5):
    """main hall. z=0 is the top of its clod (= floor of the hall)"""
    B=Build('hall',4);o=B.o;I=np.eye(3);rg=B.rg;W,D=2.0,1.65;z1,z2=1.75,3.2
    fr=[Fr((0,-D,0)),Fr((W,0,0),rot('z',90)),Fr((0,D,0),rot('z',180)),Fr((-W,0,0),rot('z',-90))]
    o.append(solid('hall_core',[((0,0,z1/2),(W-.03,D-.03,z1/2),I)],darkm()));door=lambda x,z:(abs(x)<.72 and z<1.05) or (x*x+(z-1.0)**2<.62)
    for i,F in enumerate(fr): B.wall(F,-(W if i%2==0 else D)-.03,(W if i%2==0 else D)+.03,0,z1,.25,.46,.1,.03,(door,) if i==0 else ())
    # buttresses
    for x,y,a in ((-W,-D,0),(W,-D,0),(W,-.0,90),(W,D,90),(-W,D,180),(-.95,-D,0) ,(.95+.0,-D,0)):
        if abs(x)==.95: continue
        F=Fr((x,y,0),rot('z',a+(45 if abs(x)==W and abs(y)==D else 0)*(1 if (x>0)==(y<0) else -1)));z=0
        for k in range(6): d=.62-.085*k;c=.27;B.st.append((F(0,-d*.5,z+c/2),V(.27-.012*k,d*.62,c/2-.01),F.R@eul(rg.normal()*1.5,0,rg.normal()*3)));z+=c
        B.st.append((F(0,-.08,z+.06),V(.24,.2,.07),F.R@rot('x',25)))
    # door
    dr=[]
    for i in range(6): x=-.55+i*.22;hgt=1.0+math.sqrt(max(0,.68**2-x*x));dr.append(((x,-D-.02,hgt/2),(.105,.05,hgt/2),rot('z',rg.normal()*1)))
    B.bm+=dr
    for z in (.4,1.05): 
        for q in (1,-1): B.ir.tube([(q*.66,-D-.09,z),(q*.35,-D-.095,z),(q*.1,-D-.09,z+.02)],[.045,.035,.03],8,k=0);B.ir.cone((q*.2,-D-.09,z),(q*.12,-D-.09,z+.12),.02,k=.01);[B.ir.ell((q*x,-D-.13,z),.025,k=0) for x in (.6,.4,.25)]
    for q in (1,-1): B.br.tor((q*.1,-D-.12,.78),(0,1,.2),.075,.02)
    for i in range(9): a=math.pi*(i+.5)/9;B.st.append(((.83*math.cos(a),-D-.12,1.0+.83*math.sin(a)),(.16,.17,.145),rot('y',-math.degrees(a))))
    for q in (1,-1):
        for k in range(4): B.st.append(((q*.83,-D-.12,.125+k*.25),(.15+.03*(k%2),.17,.12),rot('z',rg.normal()*2)))
        B.lantern((q*1.28,-D-.38,1.2))
    for i in range(3): B.st+=[((x,-D-.35-.26*i,.27-.13*i-.06),(.43,.3,.085),rot('z',rg.normal()*1.5)) for x in ((-.95-.1*i),(-.0),(.95+.1*i))] if 0 else [((x*(.4+.02*i),-D-.3-.27*i,.25-.1*i-.06),(.42,.26,.08),rot('z',rg.normal()*1.5)) for x in (-2,0,2)]
    # upper storey (jettied): plaster + frame
    W2,D2=W+.22,D+.22;o.append(solid('hall_pl',[((0,0,(z1+z2)/2+.1),(W2-.04,D2-.04,(z2-z1)/2),I)],plaster()))
    for i in range(9): x=-W+.1+i*(2*W-.2)/8;B.bm+= [((x,q*(D+.12),z1-.02),(.075,.26,.08),None) for q in (1,-1)]
    for i in range(7): y=-D+.15+i*(2*D-.3)/6;B.bm+=[((q*(W+.12),y,z1-.02),(.26,.075,.08),None) for q in (1,-1)]
    fr2=[(Fr((0,-D2,0)),W2),(Fr((W2,0,0),rot('z',90)),D2),(Fr((0,D2,0),rot('z',180)),W2),(Fr((-W2,0,0),rot('z',-90)),D2)]
    for i,(F,w) in enumerate(fr2):
        out=F.R@V(0,-1,0);bb=lambda a,c,ww=.15,d=.13:B.bm.append(beam(F(a[0],-.02,a[1]),F(c[0],-.02,c[1]),ww*rg.uniform(.9,1.12),d,out))
        bb((-w-.08,z1+.12),(w+.08,z1+.12),.17,.17);bb((-w-.08,z2),(w+.08,z2),.17,.17)
        X=[-w+.03,-w*.42,w*.42,w-.03]
        for x in X: bb((x,z1+.15),(x+rg.normal()*.02,z2-.05),.17)
        bb((X[0]+.1,z1+.2),(X[1]-.1,z2-.1),.12);bb((X[3]-.1,z1+.2),(X[2]+.1,z2-.1),.12)
        if i==0: bb((X[0]+.1,z2-.1),(X[1]-.1,z1+.2),.11);bb((X[3]-.1,z2-.1),(X[2]+.1,z1+.2),.11)
        B.window(Fr(F(0,-.05,(z1+z2)/2+.08),F.R),.8 if i==0 else .6,.78)
        for x in X[1:3]: B.br.ell(F(x,-.12,z1+.13),.05,k=0)
    # main roof, gable walls
    rise=2.75;rf=Fr((0,0,z2-.12));hw=W2+.42;B.gable(rf,hw,D2+.32,rise,.29,.215,.14,.17)
    for q,F in ((1,Fr((0,-D2+.04,z2))),(-1,Fr((0,D2-.04,z2),rot('z',180)))):
        P=[V(-W2+.0,0,0),V(W2-.0,0,0),V(0,0,rise-.35)];o.append(mkmesh('hall_g%d'%q,[F(*p) for p in P]+[F(p[0],.3,p[2]) for p in P],[(0,1,2)],plaster(),smooth=False));out=F.R@V(0,-1,0);bb=lambda a,c,ww=.14:B.bm.append(beam(F(a[0],-.05,a[1]),F(c[0],-.05,c[1]),ww,.12,out))
        bb((-W2+.1,.1),(W2-.1,.1),.18);bb((-1.35,.8),(1.35,.8),.15);bb((-.62,1.6),(.62,1.6),.13);bb((0,1.6),(0,2.4),.13);bb((-1.05,.1),(-1.05,.85));bb((1.05,.1),(1.05,.85));bb((-1.05,.8),(-.5,1.6),.12);bb((1.05,.8),(.5,1.6),.12);bb((-1.1,.12),(-1.75,.6),.11);bb((1.1,.12),(1.75,.6),.11)
        B.window(Fr(F(0,-.05,1.2),F.R),.46,.6,shut=False)
        if q==1: B.banner(F(0,-.42,.76),(.8,0,0),1.12,1)
    fx=V(0,-D2-.3,z2-.12+rise);B.br.cone(fx+V(0,0,.0),fx+V(0,0,.55),.05,.03);B.br.ell(fx+V(0,0,.6),.11);B.br.cone(fx+V(0,0,.68),fx+V(0,0,1.),.05,.008)
    # dormer on the right slope, hood over the door
    G=Fr((1.35,.15,3.95),rot('z',90),.8);o.append(solid('hall_do',[(G(0,.3,.05),V(.5,.8,.55)*.8,G.R)],plaster()));B.window(Fr(G(0,-.53,.05),G.R,1),.4,.5,shut=False);B.gable(Fr(G(0,.3,.45),G.R),.62,.95,.75,.22,.17,.02,.1,(1,0));[B.bm.append(beam(G(q*.5,-.55,-.6),G(q*.5,-.55,.6),.12,.12,G.R@V(0,-1,0))) for q in (1,-1)]
    # tower (left front), slightly crooked
    T=Fr((-W-.55,-.35,0),rot('y',-2.2)@rot('z',-3));tw=.88;th=4.75;o.append(solid('hall_tc',[(T(0,0,th/2),(tw-.04,tw-.04,th/2),T.R)],darkm()));win=lambda x,z:abs(x)<.24 and abs(z-3.75)<.4
    for i in range(4): F=T.sub((0,0,0),rot('z',i*90));B.wall(Fr(F(0,-tw,0),F.R),-tw-.04,tw+.04,0,th,.27,.42,.1,.012,(win,) if i in (0,3) else ())
    for i in (0,3): F=T.sub((0,0,0),rot('z',i*90));B.window(Fr(F(0,-tw-.0,3.75),F.R),.36,.66,shut=False)
    for i in range(4):
        F=T.sub((0,0,th),rot('z',i*90))
        for x in np.linspace(-.9,.9,6): B.st.append((F(x*1.0,-tw-.12,-.08),V(.095,.2,.13),F.R))
        B.bm.append(beam(F(-1.12,-1.05,.1),F(1.12,-1.05,.1),.2,.2,F.R@V(0,-1,0)));B.bm.append(beam(F(-.9,-.9,.1),F(-.88,-.88,1.45),.2,.2,F.R@V(0,-1,0)));B.bm.append(beam(F(-1.1,-.95,1.42),F(1.1,-.95,1.42),.17,.17,F.R@V(0,-1,0)))
        for q in (1,-1): B.bm.append(beam(F(q*.88,-.92,.85),F(q*.42,-.94,1.38),.1,.1,F.R@V(0,-1,0)))
        for x in (-.4,0,.4): B.bm.append(beam(F(x,-.95,.15),F(x,-.95,.5),.08,.08,F.R@V(0,-1,0)))
        B.bm.append(beam(F(-.85,-.95,.52),F(.85,-.95,.52),.09,.1,F.R@V(0,-1,0)))
    fl=T(0,0,th+.05);o.append(solid('hall_tf',[(fl,(.98,.98,.05),T.R)],beamm()))
    TR=T.sub((0,0,th+1.45));tip=V(.16,.05,3.0);hw3=1.38
    def tr(i):
        R=rot('z',i*90)
        def P(u,t): w=hw3*((1-t)**1.0-.16*math.sin(math.pi*t))+.02;p=R@V((-1+2*u)*w,-w,0);return TR(p[0]+tip[0]*t*t,p[1]+tip[1]*t*t,3.0*t-.02)
        return P
    for i in range(4): P=tr(i);B.sh+=slope(P,3.3,.27,.215,rg);o.append(under('hall_tu%d'%i,P));[B.sh.append(((P(0,t)+P(0,t+.05))/2+nrm((P(0,t)-TR(0,0,3*t))*V(1,1,.0))*.03,V(.085,.12,.05),frame_to(P(0,t+.05)-P(0,t))@rot('x',-90))) for t in np.arange(0,.94,.055)]
    tp=TR(*tip);B.br.cone(tp-V(0,0,.15),tp+V(0,0,.5),.1,.035);B.br.ell(tp+V(0,0,.12),.13);B.br.cone(tp+V(0,0,.4),tp+V(0,0,1.5),.028,.018,k=0);B.br.ell(tp+V(0,0,1.52),.05,k=0)
    pe=flap('hall_pen',[tp+V(0,0,1.45-.6*x) for x in np.linspace(0,1,5)],(.96,-.25,.04),1.5,hcloth(dev='#f0b83c'),30,50,.07,1.2,.02,.012,9,out=(.25,.96,0));me=pe.data;N=len(me.vertices);co=np.zeros(N*3,f32);me.vertices.foreach_get('co',co);co=co.reshape(-1,3);v=np.zeros(N,f32);me.attributes['t'].data.foreach_get('value',v);zc=tp[2]+1.15;co[:,2]=zc+(co[:,2]-zc)*(1-.86*v)-.22*v*v;me.vertices.foreach_set('co',co.ravel());o.append(pe)
    # bell
    bs=S(.011);bc=T(0,0,th+.42);ax=nrm(T.R@V(.1,.16,1));k=1.75;rev(bs,bc,ax,[(.31*k,.045*k),(.285*k,.075*k),(.255*k,.14*k),(.225*k,.25*k),(.19*k,.33*k),(.12*k,.385*k),(0,.4*k)],[.035,.03,.024,.022,.024,.025,.026],n=24)
    for a,r in ((.1,.275),(.13,.262),(.29,.215)): bs.tor(bc+ax*a*k,ax,r*k,.018)
    bs.tor(bc+ax*.45*k,V(0,1,0),.09,.035);bs.cone(bc+ax*.35*k,bc-ax*.04,.02,.03,k=0);bs.ell(bc-ax*.05,.09,k=.02);bs.disp(lambda p:fbm(p,5,3,1)*.012,'bl');o.append(bs.mesh('hall_bell',hbrass()));B.bm.append(beam(T(-1.,0,th+1.34),T(1.,0,th+1.34),.16,.18))
    # crooked chimney
    c=V(1.25,.95,3.2);z=0
    for r in range(15):
        t=r/14;ct=c+V(.42*math.sin(t*2.6)*1.0,.0,r*.2);w=.36-.05*t+(.08 if r>=13 else 0);Rr=rot('y',18*math.cos(t*2.6))@rot('z',r*4)
        for q in (1,-1): B.st.append((ct+Rr@V(q*w*.5 if r%2 else 0,0 if r%2 else q*w*.5,0),V(w*.5 if r%2 else w,w if r%2 else w*.5,.1)*.97,Rr))
    ct=c+V(.42*math.sin(2.6),0,2.95);pots=S(.012);[pots.cone(ct+V(q*.17,0,0),ct+V(q*.18,0,.38),.12,.09) for q in (1,-1)];[pots.cyl(ct+V(q*.18,0,.3),ct+V(q*.18,0,.6),.065,.01,m='s') for q in (1,-1)];pots.disp(lambda p:fbm(p,8,3,1)*.01,'pt');n=NT('pot');o.append(pots.mesh('hall_pots',n.bsdf(n.mix(n.noise(6,5),h('#c46a3c'),h('#7a3a20')),.8,n.bump(n.noise(20,5),.4,.02))));info=dict(smoke=ct+V(0,0,.7),bell=bc+V(0,0,.4),door=V(0,-D-.6,.3),window=V(0,-D2-.4,2.5),top=tp+V(0,0,1.5))
    # side banners, barrels and crates
    for q in (1,): B.banner((q*1.55,-D2-.3,z2-.12),(.52,0,0),1.35,2)
    B.banner(T(0,-tw-.32,3.05),(.72,0,0),1.6,3)
    bw=S(.014)
    for x,y in ((2.75,-1.15),(2.95,-.5)): rev(bw,(x,y,0),(0,0,1),[(.0,.06),(.24,.05),(.3,.35),(.24,.68),(0,.66)],.035,n=16);[B.ir.tor((x,y,z),(0,0,1),r,.02,sq=2.) for z,r in ((.12,.29),(.24,.315),(.48,.315),(.6,.285))];[bw.dent([(x+.33*math.cos(a),y+.33*math.sin(a),.05),(x+.36*math.cos(a),y+.36*math.sin(a),.35),(x+.33*math.cos(a),y+.33*math.sin(a),.7)],.013,.025) for a in np.arange(12)*.5236]
    bw.disp(lambda p:fbm(p,(6,6,2),4,7)*.012,'w');o.append(bw.mesh('hall_barr',wood(2,'#8a5a30','#4a2a14')))
    B.done(glow)
    if on_clod: o+=clod('hall',path=(0,-3.),runes=runes,excl=lambda p:((np.abs(p[:,0])<2.3)&(np.abs(p[:,1])<1.95))|((np.abs(p[:,0]+2.6)<1.)&(np.abs(p[:,1]+.4)<1.))|((np.abs(p[:,0])<1.)&(p[:,1]<0)))
    T_=place(o,pos,rt,sc);return o,{k_:T_(v_) for k_,v_ in info.items()}
