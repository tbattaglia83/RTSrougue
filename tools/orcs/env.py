from props import *
CR=[V(4.0,-.75),V(4.7,.15),V(5.2,.5),V(5.9,.35),V(6.7,1.0),V(7.8,1.1)]
def crackd(X,Y):
    d=np.full(X.shape,1e9);wx=X+.22*vn(np.stack([X,Y,X*0],-1),2.6,3)+.1*vn(np.stack([X,Y,X*0],-1),6.5,4);wy=Y+.22*vn(np.stack([X,Y,X*0],-1),2.6,8)
    br=[(CR,[.02,.42,.72,.7,.5,.2])]+[([V(4.7,.1),V(3.9,.9),V(3.4,1.8)],[.2,.1,.0]),([V(5.6,.4),V(5.3,-.7),V(5.6,-1.7),V(5.3,-2.6)],[.25,.12,.07,0]),([V(6.4,.7),V(6.9,-.4),V(7.6,-1)],[.2,.1,0]),([V(4.1,-.7),V(3.1,-.9),V(2.4,-1.4)],[.1,.05,0])]
    for L,w in br:
        for i in range(len(L)-1):
            a,b=L[i],L[i+1];e=b-a;t=np.clip(((wx-a[0])*e[0]+(wy-a[1])*e[1])/(e@e),0,1);d=np.minimum(d,np.hypot(wx-a[0]-e[0]*t,wy-a[1]-e[1]*t)-(w[i]*(1-t)+w[i+1]*t))
    return d
def mudmask(X,Y):
    p=np.stack([X,Y,X*0],-1);r=np.hypot((X-.6)/6.4,(Y+.6)/3.6);return np.clip(1.35-r+fbm(p,.55,4,3)*.55,0,1)
TURF=('#1e2110','#4d4a22');HEATH=.33;HN=1100;GR=('#2b3018','#6b6a38');STEPS=[];EDGE=6.2;NOGRASS=[]
def steps(path,gap,side,sz,dep,seed=0):
    P=spl([(*p,0) for p in path],200)[:,:2];L=np.r_[0,np.cumsum(np.linalg.norm(np.diff(P,axis=0),axis=1))];rg=np.random.default_rng(seed)
    for k,l in enumerate(np.arange(gap/2,L[-1],gap)):
        x=V(np.interp(l,L,P[:,0]),np.interp(l,L,P[:,1]));y=V(np.interp(l+.05,L,P[:,0]),np.interp(l+.05,L,P[:,1]));d=(y-x);d/=np.linalg.norm(d)+1e-9;STEPS.append((x+V(-d[1],d[0])*side*(1 if k%2 else -1)+rg.normal(size=2)*.03,d,sz,dep))
steps([(-5,3.2),(-3.5,.5),(-2,-1.6),(1.7,-1.7)],.42,.2,.15,.075,1);steps([(-4.6,2.5),(-2.8,0),(-1.,-2.6)],.42,.2,.15,.07,2);steps([(-5.5,3),(-5,0),(-4.3,-2.4)],.42,.2,.15,.075,3);steps([(-5,4),(-3,2.6),(-.2,2.5),(1.6,1.0)],1.05,.7,.36,.15,4);steps([(-6,-1),(-3,-4),(1,-4.4),(5,-3.4)],.44,.2,.15,.07,5);steps([(4.6,-.3),(3.6,-1.5),(2,-3.2)],.5,.18,.1,.05,6);steps([(1,-3.6),(3,-4.6)],.42,.2,.15,.07,7)
def gz(X,Y,fine=True):
    X=np.asarray(X,dtype=float);Y=np.asarray(Y,dtype=float);p=np.stack([X,Y,X*0],-1);m=mudmask(X,Y)
    z=fbm(p,.28,4,1)*.42*(1-.75*m)-.05*m+fbm(p,1.3,4,2)*.09
    edge=np.clip((Y-(EDGE+1.*vn(p,.5,9)+.1*np.abs(X-3)))/2.5,0,30);z=z-edge**1.6*2.2
    z=z+np.clip(-Y-4.5,0,9)*.12*fbm(p,.4,3,6)+.25*np.clip((np.abs(X)-6)/3,0,1)
    c=crackd(X,Y);z=z+.2*np.exp(-np.clip(c,0,9)/.28)*(c>0)+np.where(c<0,.2-np.clip(-c*7,0,1)**.8*2.6,0)
    if fine:
        z=z+fbm(p,4.5,5,5)*(.05+.035*m)+m*ridge(p,(3.1,5.0,3),3,7)*.03
        for x,d,s,dp in STEPS:
            q=(np.abs(X-x[0])<s*3)&(np.abs(Y-x[1])<s*3)
            if q.any():
                u=(X[q]-x[0])*d[0]+(Y[q]-x[1])*d[1];w=-(X[q]-x[0])*d[1]+(Y[q]-x[1])*d[0];r=np.hypot(u/1.35,w/.85)/s;z[q]=z[q]-dp*np.exp(-r**4)+dp*.55*np.exp(-((r-1.35)/.28)**2)
                for k in range(4 if s<.3 else 3): zu=u-s*1.45;zw=w-(k-(1.5 if s<.3 else 1))*s*.5;z[q]-=dp*.6*np.exp(-((zu/(s*.3))**2+(zw/(s*.24))**2))
    return z
def terrain():
    o=[]
    def grid(x0,x1,y0,y1,nx,ny,nm,mat,cut=None):
        X,Y=np.meshgrid(np.linspace(x0,x1,nx),np.linspace(y0,y1,ny),indexing='ij');ch=np.array_split(np.arange(nx),24);pool=ThreadPoolExecutor(20);Z=np.concatenate(list(pool.map(lambda i:gz(X[i],Y[i]),ch)));C=np.concatenate(list(pool.map(lambda i:crackd(X[i],Y[i]),ch)));pool.shutdown()
        i,j=np.meshgrid(np.arange(nx-1),np.arange(ny-1),indexing='ij');i=i.ravel();j=j.ravel();P=np.stack([X,Y,Z],-1).reshape(-1,3)
        if cut is not None: k=~((X[i,j]>cut[0])&(X[i,j]<cut[1])&(Y[i,j]>cut[2])&(Y[i,j]<cut[3]));i=i[k];j=j[k]
        g=Z-sum(np.roll(np.roll(Z,a,0),b,1) for a,b in ((9,0),(-9,0),(0,9),(0,-9)))/4
        return mkmesh(nm,P,np.stack([i*ny+j,(i+1)*ny+j,(i+1)*ny+j+1,i*ny+j+1],1),mat,{'mud':mudmask(X,Y).ravel(),'crk':C.ravel(),'hol':g.ravel(),'z':Z.ravel()})
    n=NT('ground');m=n.mr(n.attr('mud'),.35,.62);g=n.noise(2.2,8,.68);mud=n.mix(n.mr(g,.36,.66),h('#1b130d'),h('#4a3624'));mud=n.mix(n.mr(n.noise(9,6,.7),.55,.75,0,.6),mud,h('#6b5439'))
    tf=n.mix(n.mr(n.noise(5,6,.7),.35,.65),h(TURF[0]),h(TURF[1]));tf=n.mix(n.mr(n.noise(1.1,5),.5,.65,0,.6),tf,h('#3a2a30'));col=n.mix(m,tf,mud)
    ck=n.attr('crk');col=n.mix(n.mr(ck,.03,-.05),col,n.mix(n.mr(g,.4,.6),h('#120d0e'),h('#3a3230')));col=n.mix(n.mr(n.attr('hol'),.0,-.05,0,.6),col,h('#0d0907'));col=n.mix(n.mr(n.attr('hol'),.01,.07,0,.4),col,h('#8a7355'))
    wet=n.ma('MULTIPLY',m,n.mr(n.ma('ADD',n.attr('hol'),n.ma('MULTIPLY',n.noise(1.6,5),-.12)),-.04,-.10));r=n.mix(wet,n.mr(n.noise(12,5),.3,.7,.45,.85),(.1,.1,.1));hh=n.ma('ADD',n.noise(26,7,.7),n.ma('MULTIPLY',n.noise(80,4,.7),.5))
    gm=n.bsdf(col,r,n.bump(hh,.75,.03),spec=.5);o.append(grid(-8,8.6,-6.2,4.2,1150,740,'g1',gm));o.append(grid(-22,24,-12,16,700,420,'g2',gm,(-7.9,8.5,-6.1,4.1)))
    for ob in o[-1:]: ob.location.z=-.015
    w=NT('water');w.bsdf((.012,.012,.012),.04,w.bump(w.noise(9,3),.08,.02),spec=.6);pl=mkmesh('puddle',[(-7,-6,-.155),(4,-6,-.155),(4,2.6,-.155),(-7,2.6,-.155)],[(0,1,2,3)],w.m);o.append(pl);return o
def drapes(P): return gz(P[:,0],P[:,1],False)
def free(P):
    k=np.ones(len(P),bool)
    for x,y,r in NOGRASS:k&=np.hypot(P[:,0]-x,P[:,1]-y)>r
    return k
def plants():
    o=[];rg=np.random.default_rng(3);P=np.stack([rg.uniform(-14,14,190000),rg.uniform(-7,12.5,190000)],1);m=mudmask(P[:,0],P[:,1]);d=crackd(P[:,0],P[:,1]);cl=fbm(np.c_[P,P[:,0]*0],.9,3,31);k=(m<.42+cl*.3)&(d>.15)&(rg.random(len(P))<.9)&free(P);P=P[k]
    z=gz(P[:,0],P[:,1],True);R=np.c_[P,z-.02];n=len(R);D=np.c_[rg.normal(size=(n,2))*.42+V(.25,.05),np.ones(n)];o.append(hair('grass',R,D,rg.uniform(.14,.42,n)*(1.1+cl[k]),.0085,grass(*GR),6,(.35,0,-.9),.06,12,.35,5))
    # stray tufts in mud
    c=rg.uniform((-7,-6),(8,3.5),(150,2));c=np.repeat(c,45,0)+rg.normal(size=(150*45,2))*.07;c=c[crackd(c[:,0],c[:,1])>.1];n=len(c);o.append(hair('tufts',np.c_[c,gz(c[:,0],c[:,1])-.02],np.c_[rg.normal(size=(n,2))*.6,np.ones(n)],rg.uniform(.08,.24,n),.008,grass('#3a3318','#7d6c3c'),5,(.2,0,-1),.05))
    # heather
    C=rg.uniform((-12.5,-6.8),(12.5,11),(5200,2));m=mudmask(C[:,0],C[:,1]);cl=fbm(np.c_[C,C[:,0]*0],.7,3,77);C=C[(m<HEATH)&(cl>-.02)&(crackd(C[:,0],C[:,1])>.4)&free(C)][:HN];ns=40;q=np.repeat(C,ns,0);a=rg.random(len(q))*6.28;r=np.sqrt(rg.random(len(q)));sz=np.repeat(rg.uniform(.7,1.35,len(C)),ns)
    root=np.c_[q+np.c_[np.cos(a),np.sin(a)]*(r*.1*sz)[:,None],gz(q[:,0],q[:,1],False)-.03];D=np.c_[np.cos(a)*r*.75,np.sin(a)*r*.75,np.ones(len(q))];n=NT('heather');t=n.attr('ht');rr=n.attr('rnd');fl=n.mix(rr,h('#5a2f50'),h('#94688a'));cc=n.mix(n.mr(t,.38,.55),n.mix(rr,h('#28301a'),h('#46482a')),fl);n.bsdf(cc,.75,sss=.1,ssss=.02)
    o.append(hair('heather',root,D,rg.uniform(.25,.42,len(q))*sz,.007,n.m,11,(.15,0,-.35),.13,0,seed=6,taper=False))
    ob=o[-1].data;rad=np.zeros(len(q)*11,f32);ob.attributes['radius'].data.foreach_get('value',rad);tt=np.tile(np.linspace(0,1,11),len(q));rad=.005+np.where(tt>.42,0.0095*(1.1-.7*tt)*rg.uniform(.6,1.3,len(rad)),0);ob.attributes['radius'].data.foreach_set('value',rad.astype(f32));return o
def rocks(big=None):
    o=[];rg=np.random.default_rng(12);ms=[];rm=rock()
    for i in range(6):
        b=S(.022);
        for k in range(4): b.box(rg.normal(size=3)*.22,rg.uniform(.25,.5,3),eul(*rg.uniform(0,90,3)),rd=.05,k=.06)
        for k in range(4): d=nrm(rg.normal(size=3));b.op('i',(lambda d,c:lambda P:(P@d.astype(f32)-f32(c)))(d,rg.uniform(.38,.55)),.03,sig=('pl',*d.round(4)))
        b.disp(lambda p,i=i:fbm(p,1.8,4,i)*.1+ridge(p,(3,3,7),4,i)*.03,'rk%d'%i);r=b.mesh('rock%d'%i,rm,(.05,.2));r.location=(0,-200,-50);ms.append(r.data);bpy.data.objects.remove(r)
    def put(x,y,s,dz=-.1,z=None):
        ob=bpy.data.objects.new('rk',ms[rg.integers(6)]);bpy.context.scene.collection.objects.link(ob);R=eul(rg.normal()*25,rg.normal()*25,rg.random()*360);group([ob],(x,y,(float(gz(np.array([x]),np.array([y]),False)[0]) if z is None else z)+dz*s),R,s);o.append(ob)
    for x,y,s in big if big is not None else ((-6.6,.6,1.1),(-7.4,1.6,1.7),(7.3,-1.6,1.1),(8.1,-.7,1.6),(2.6,4.4,.8),(4.2,4.9,1.1),(7.7,3.4,2.0),(6.4,4.6,1.3),(-6.9,-3.9,1.2),(6.7,-4.6,.9),(2.2,4.2,.6),(5.4,-4.9,.45)): put(x,y,s)
    q=spl([(*c,0) for c in CR],60)
    for k in range(95 if big is None else 0):
        p=q[rg.integers(60)][:2]+rg.normal(size=2)*.75
        if crackd(np.array([p[0]]),np.array([p[1]]))[0]>.08: put(p[0],p[1],rg.uniform(.1,.42)*(1 if rg.random()<.8 else 1.6),.12)
    for k in range(170): put(rg.uniform(-8,8.5),rg.uniform(-6,4),rg.uniform(.04,.13),.1)
    return o,put
def fortress():
    o=[];b=S(.042);U=1.45
    b.box((-5.6,6.9,U-.75),(4.3,3.1,.75),eul(1,0,6),rd=.25,k=.2);b.box((-2.4,6.3,U-.7),(1.7,2.1,.7),eul(0,3,-14),rd=.2,k=.3);b.box((-7.8,4.6,U-.75),(2,1.6,.7),eul(0,0,20),rd=.2,k=.3)
    rg=np.random.default_rng(4)
    for x,y,l in ((-6.6,4.0,.9),(-5.,4.5,1.),(-2.6,4.8,.95),(-1.6,5.4,1.2),(-3.8,4.7,.8),(-8.4,3.8,.9),(-1.2,6.6,1.6),(-4,7,2)): b.cone((x,y,U-1.),(x+.1,y+.1,U-1.05-l*.75),.7,.12,k=.4)
    b.disp(lambda p:np.where(p[...,2]<U-.2,1,.1)*(ridge(p+fbm(p,.5,2,5)[...,None]*.5,(.6,.6,1.9),5,4)*.33+np.abs(vn(p,(1.3,1.3,.5),8))*.3-.05)+fbm(p,2.2,5,3)*.05,'f2');o.append(b.mesh('fort',rock('#6a5f54','#2a2624',.35),(.12,.5)));return o,b
def hills():
    o=[]
    n=NT('hill');n.bsdf(n.mix(n.mr(n.noise(.12,8,.65),.4,.6),h('#20271f'),h('#544a40')),.9);
    X,Y=np.meshgrid(np.linspace(-90,110,420),np.linspace(16,220,420),indexing='ij');P=np.stack([X,Y,X*0],-1);Z=-33+ridge(P,.022,6,3)*15+fbm(P,.05,5,4)*5+(Y-16)*.045+np.clip(np.abs(X-22)-25,0,60)*.16;i,j=np.meshgrid(np.arange(419),np.arange(419),indexing='ij');i=i.ravel();j=j.ravel();w=NT('river');w.bsdf((.05,.06,.07),.12);o.append(mkmesh('river',[(-300,20,-36),(300,20,-36),(300,300,-36),(-300,300,-36)],[(0,1,2,3)],w.m));o.append(mkmesh('hills',np.stack([X,Y,Z],-1).reshape(-1,3),np.stack([i*420+j,(i+1)*420+j,(i+1)*420+j+1,i*420+j+1],1),n.m));return o
def card(c,w,hh_,cam_,col,dens,seed,kind='smoke',rotz=0.,em=1.):
    """camera-facing soft card. col: colour (emission), noise alpha"""
    c=V(c);e=V(cam_.matrix_world.translation);z=nrm(e-c);x=nrm(np.cross(V(0,0,1),z));y=np.cross(z,x);a=math.radians(rotz);x,y=x*math.cos(a)+y*math.sin(a),y*math.cos(a)-x*math.sin(a);n=NT('card')
    uv=n.new('ShaderNodeTexCoord').outputs['Generated'];ob=mkmesh('card',[c-x*w/2-y*hh_/2,c+x*w/2-y*hh_/2,c+x*w/2+y*hh_/2,c-x*w/2+y*hh_/2],[(0,1,2,3)],n.m)
    ua=np.array([(0,0,0),(1,0,0),(1,1,0),(0,1,0)],f32);ob.data.attributes.new('uvw','FLOAT_VECTOR','POINT').data.foreach_set('vector',ua.ravel());at=n.new('ShaderNodeAttribute',attribute_name='uvw').outputs['Vector'];ctr=n.new('ShaderNodeVectorMath',operation='SUBTRACT');n.put(ctr.inputs[0],at);ctr.inputs[1].default_value=(.5,.5,0);ln=n.new('ShaderNodeVectorMath',operation='LENGTH');n.put(ln.inputs[0],ctr.outputs[0]);sh=n.new('ShaderNodeVectorMath',operation='ADD');n.put(sh.inputs[0],n.scl(at,(w/max(w,hh_)*2.2,hh_/max(w,hh_)*2.2,0)));sh.inputs[1].default_value=(seed*3.7,seed*1.9,seed*.77)
    ns=n.noise(1.4,7,.58,sh.outputs[0],.6)
    if kind=='smoke': al=n.ma('MULTIPLY',n.mr(n.ma('ADD',ln.outputs[1],n.ma('MULTIPLY',n.ma('SUBTRACT',ns,.5),-.9)),.5,.12),n.mr(ns,.3,.62))
    elif kind=='mist': sp=n.new('ShaderNodeSeparateXYZ');n.put(sp.inputs[0],at);al=n.ma('MULTIPLY',n.ma('MULTIPLY',n.mr(sp.outputs[1],0,.35),n.mr(sp.outputs[1],1,.4)),n.ma('MULTIPLY',n.ma('MULTIPLY',n.mr(sp.outputs[0],0,.2),n.mr(sp.outputs[0],1,.8)),n.mr(ns,.32,.66)))
    else: # shaft: bright at top (y=1), fades down, streaky across x
        sp=n.new('ShaderNodeSeparateXYZ');n.put(sp.inputs[0],at);st=n.noise(1,3,.6,n.scl(sh.outputs[0],(7,.12,1)));al=n.ma('MULTIPLY',n.ma('MULTIPLY',n.mr(sp.outputs[1],0.0,.8),n.mr(sp.outputs[1],1.,.93)),n.ma('MULTIPLY',n.ma('MULTIPLY',n.mr(sp.outputs[0],0,.25),n.mr(sp.outputs[0],1,.75)),n.mr(st,.42,.62)))
    e_=n.new('ShaderNodeEmission');n.put(e_.inputs[0],n.mix(n.mr(ns,.35,.65,0,1),tuple(np.array(col)*.55),col));e_.inputs[1].default_value=em;tr=n.new('ShaderNodeBsdfTransparent');m=n.new('ShaderNodeMixShader');n.put(m.inputs[0],n.ma('MULTIPLY',al,dens));n.t.links.new(tr.outputs[0],m.inputs[1]);n.t.links.new(e_.outputs[0],m.inputs[2]);n.t.links.new(m.outputs[0],n.out.inputs[0])
    ob.visible_shadow=False;ob.visible_diffuse=False;ob.visible_glossy=False;ob.hide_select=True;return ob
def embers(n,lo,hi,seed,r=.012,mat=None,wind=(.06,0,.05)):
    rg=np.random.default_rng(seed);c=rg.uniform(lo,hi,(n,3));d=V(wind)+rg.normal(size=(n,3))*.03;P=np.stack([c,c+d*.5+rg.normal(size=(n,3))*.006,c+d],1);ob=curves('emb',P,r*rg.uniform(.35,1.2,n)[:,None],mat,taper=False);ob.visible_shadow=False;return ob
