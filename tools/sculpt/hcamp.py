from heavy import *
@memo
def earth():
    n=NT('earth');t=topmask(n,.45,.75);g=n.noise(1.4,8,.68);col=n.mix(n.mr(g,.35,.68),h('#6e6258'),h('#b3a48c'));col=n.mix(n.mr(n.noise(.5,4),.5,.7,0,.6),col,h('#94704e'));grs=n.mix(n.noise(3,6,.7),h('#3f7a1c'),h('#8fb83c'));col=n.mix(t,col,grs);col=n.mix(n.mr(n.attr('cav'),.35,.95,.85,0),col,h('#241a16'));col=n.mix(n.mr(n.new('ShaderNodeNewGeometry').outputs['Pointiness'],.52,.6,0,.45),col,h('#e0d4b8'))
    return n.bsdf(col,.85,n.bump(n.ma('ADD',n.noise(5,8,.7),n.ma('MULTIPLY',n.noise(30,5,.7),.4)),.7,.06),spec=.3)
def grasson(name,ob,n,where,lo=.08,hi=.24,seed=5,r=.0095):
    p,N=scatter(ob,n,seed,where);k=N[:,2]>.55;p=p[k];rg=np.random.default_rng(seed);D=np.c_[rg.normal(size=(len(p),2))*.45,np.ones(len(p))];return hair(name,p-V(0,0,.02),D,rg.uniform(lo,hi,len(p)),r,grass('#4a8a1c','#a6cc44'),5,(.2,0,-.8),.06,12,.35,5)
def mine(pos=(0,0,0),rt=0.,sc=1.,light=True):
    """timbered gold mine in a grassy knoll, mouth towards -Y, rails and a loaded tub. about 7.5 w x 6 d x 4.6 h"""
    B=Build('mine',11);o=B.o;rg=B.rg;b=S(.05)
    b.ell((0,1.9,.6),(3.3,2.6,2.6),k=.3);b.ell((-1.7,1.6,.4),(1.9,2.,1.9),k=.5);b.ell((1.9,1.8,.3),(1.8,1.9,1.7),k=.5);b.ell((.5,2.4,2.4),(1.6,1.5,1.5),k=.6);b.ell((-2.6,.5,.1),(.9,.8,.8),k=.25);b.ell((2.5,.3,.1),(.8,.9,.75),k=.25)
    b.op('i',lambda P:-P[...,2]-.35,.0,sig='fl');b.disp(lambda p:np.clip(1.15-np.clip(p[...,2]-2.6,0,1),.15,1)*(ridge(p+fbm(p,.6,2,5)[...,None]*.5,(.75,.75,1.3),5,8)*.27+np.abs(vn(p,(1.2,1.2,.7),8))*.22-.05)+fbm(p,1.2,4,3)*.06,'mine')
    tn=f_box((0,.6,.9),(1.02,3.2,1.25),None,.35);b.disps=[(lambda g:lambda p:g(p))(b.disps[0]),];b.op('s',f_box((0,.2,1.0),(1.12,2.9,1.35),None,.4),.1,sig='tun');o.append(b.mesh('mine_rock',earth(),(.08,.3)))
    o.append(grasson('mine_gr',o[0],60000,lambda p:((p[:,2]>1.2)&~((np.abs(p[:,0])<1.6)&(p[:,1]<1.4)&(p[:,2]<2.9)))*1.))
    # portal frames
    for k,y in enumerate((-.95,.1,1.15)):
        q=1-.04*k
        for s in (1,-1): B.bm.append(beam((s*1.12*q,y,-.2),(s*.98*q,y,2.05),.32,.32,(0,-1,0)));B.bm.append(beam((s*.98,y-.02,1.35),(s*.42,y-.02,2.05),.18,.18,(0,-1,0)))
        B.bm.append(beam((-1.5,y-.03,2.2+.04*k),(1.55,y-.03,2.26),.34,.36,(0,-1,0)))
    for i in range(9): x=-1.25+i*.31;B.bm.append(beam((x,-1.3,2.42+rg.normal()*.02),(x,1.3,2.5),.27,.07,(0,0,1)))
    B.gable(Fr((0,-.75,2.62),None),1.6,.75,1.05,.27,.21,.05,.14);tri=[(-1.3,-1.2,2.62),(1.3,-1.2,2.62),(0,-1.2,3.5)];o.append(mkmesh('mine_tri',tri,[(0,1,2)],plaster(),smooth=False));B.bm.append(beam((0,-1.25,2.6),(0,-1.25,3.45),.14,.12))
    sg=S(.012);Rg=np.array([[1,0,0],[0,0,-1],[0,1,0]],float);poly(sg,V([(a*1.7,c*1.7) for a,c in BELL]),(0,-1.36,2.98),Rg,.05,.015);sg.tor((0,-1.36,3.36),(0,1,0),.075,.025);sg.ell((0,-1.36,2.63),.075);o.append(sg.mesh('mine_bell',hbrass()))
    for s in (1,-1): B.ir.ell((s*1.1,-1.16,2.2),.05,k=0);B.lantern((s*1.42,-1.5,1.75));B.ir.tube([(s*1.42,-1.15,2.1),(s*1.42,-1.4,2.12)],.025,4,k=0)
    for s in (1,-1):
        for k in range(5): B.bm.append(beam((s*1.35,-.6+k*.05,.15+k*.3),(s*2.0,-.35+k*.1,.12+k*.3+rg.normal()*.04),.24,.09))
    # rails and tub
    pt=lambda t:V(.35*math.sin(t*1.1)*t*.35,-1.5*t+1.3,.05)
    for s in (1,-1): B.ir.tube([pt(t)+V(s*.42,0,.07) for t in np.linspace(0,3.1,12)],.032,30,k=0)
    for t in np.arange(0,3.1,.24): p=pt(t);B.bm.append((p-V(0,0,.01),V(.66,.085,.05),rot('z',rg.normal()*4)))
    # tub
    c=V(2.35,-1.55,0);Rt=rot('z',-24);F=Fr(c,Rt)
    for q in (1,-1):
        for i in range(3): B.bm.append((F(q*.5,0,.38+i*.2),V(.035,.72,.095),Rt@rot('y',q*8)));B.bm.append((F(0,q*.72,.38+i*.2),V(.5,.035,.095),Rt))
        for y in (.42,-.42): B.ir.cyl(F(q*.5,y,.2),F(q*.62,y,.2),.2,.015);B.br.ell(F(q*.63,y,.2),.05,k=0)
        for y in (.72,-.72): B.ir.box(F(q*.52,y,.58),(.03,.05,.34),Rt,rd=.01)
        B.ir.tube([F(q*.55,-.76,.86),F(q*.55,.76,.86)],.035,3,k=0);B.ir.tube([F(-.55,q*.76,.86),F(.55,q*.76,.86)],.035,3,k=0)
    B.bm.append((F(0,0,.26),V(.46,.7,.04),Rt));o.append(nuggets('mine_au',F(0,0,.72),Rt,.45,.42,150,(.07,.15),3,1.2))
    # veins in the rock, loose lumps
    r,N=scatter(o[0],60,9,lambda p:((np.abs(p[:,0])>1.4)&(np.abs(p[:,0])<3.2)&(p[:,2]>.2)&(p[:,2]<2.2)&(p[:,1]<1.2))*1.);v=S(.013)
    for i in range(0,60,4):
        for k in range(5): z=rg.uniform(.05,.14);v.box(r[i]+rg.normal(size=3)*.13+N[i]*.02,V(z,z*.7,z*.8),eul(*rg.uniform(0,360,3)),rd=z*.3,k=.01)
    for k in range(26): z=rg.uniform(.03,.09);v.box((rg.normal()*.9+1.9,-2.3+rg.normal()*.45,z*.6),V(z,z*.8,z*.7),eul(*rg.uniform(0,360,3)),rd=z*.3)
    v.disp(lambda p:ridge(p,(7,7,7),3,3)*.015,'v');o.append(v.mesh('mine_vein',goldore(.9),(.03,.08)))
    o.append(solid('mine_dark',[((0,3.0,1.0),(1.3,.05,1.5),None)],darkm()));B.done(1.5);T=place(o,pos,rt,sc);info=dict(lamp=T((0,.7,1.7)),mouth=T((0,-1.4,0)),tub=T(F(0,0,1.4)))
    from studio import point
    if light: point(info['lamp'],300*sc*sc,(1,.45,.12),.25)
    return o,info
def hen(pos,rt=0.,sc=1.,peck=False,seed=0,c=('#f2e6d0','#b88a58')):
    o=[];b=S(.007);F=Fr((0,-.17,.34)) if not peck else Fr((0,-.3,.1),rot('x',50));b.ell((0,0,.22),(.13,.19,.13),rot('x',-8),k=.05);b.cone((0,-.1,.25),F(0,0,0),.09,.055,k=.06);b.ell(F(0,-.01,.02),(.055,.065,.06),k=.02);b.cone((0,.13,.27),(0,.25,.4),.08,.03,k=.06)
    for s in (1,-1): b.ell((s*.12,.02,.23),(.03,.13,.08),rot('x',-12),k=.01)
    n=NT('hen');v=n.vor(28,'F1',n.scl(n.obj(),(1,.6,1.2)));b.disp(lambda p:fbm(p,(16,9,22),2,3)*.012,'hen');o.append(b.mesh('hen%d%d'%(peck,seed),n.bsdf(n.mix(n.mr(v.outputs[0],.2,.6),h(c[0]),h(c[1])),.7,n.bump(v.outputs[0],.6,.02),sheen=.3)))
    r=S(.005);[r.ell(F(0,-.045+i*.03,.085-.006*i),(.012,.02,.03),k=.008) for i in range(4)];r.ell(F(0,-.075,-.035),(.014,.012,.03));n2=NT('comb');o.append(r.mesh('henc%d'%peck,n2.bsdf((.6,.03,.02),.45,sss=.2,ssss=.02)))
    y=S(.005);y.cone(F(0,-.06,.015),F(0,-.12,.0),.022,.004);[y.cone((s*.05,.0,.12),(s*.055,-.0,.01),.012,k=0) for s in (1,-1)];[y.cone((s*.055,0,.012),(s*.055+x,-.07,.01),.011,.005,k=.005) for s in (1,-1) for x in (-.03,0,.03)];o.append(y.mesh('heny%d'%peck,NT('beak').bsdf((.8,.33,.03),.4)))
    e=S(.004);[e.ell(F(s*.05,-.03,.03),.012) for s in (1,-1)];o.append(e.mesh('hene%d'%peck,NT('hey').bsdf((.005,.005,.005),.1)));place(o,pos,rt,sc);return o
_tm={}
def tree(pos,s=1.,kind=0,rt=0.):
    if kind not in _tm:
        rg=np.random.default_rng(kind+3);w=S(.03);w.tube([(0,0,-.3),(.06,0,.8),(-.05,.05,1.7),(.05,0,2.5)],[.3,.2,.17,.1],14);[w.cone((0,0,.1),(.5*math.cos(a),.5*math.sin(a),-.15),.14,.05,k=.1) for a in np.arange(5)*1.257];w.disp(lambda p:fbm(p,(5,5,1.5),4,2)*.04,'tr');t=w.mesh('trunk%d'%kind,wood(2,'#7a5a3c','#3a2616'))
        C=[(V(rg.normal()*.85,rg.normal()*.8,2.6+rg.random()*1.6),rg.uniform(.7,1.1)) for _ in range(9)]+[(V(0,0,3.2),1.3)];P=[];N=[]
        for c,r in C: n=int(3600*r*r);d=rg.normal(size=(n,3));d/=np.linalg.norm(d,axis=1)[:,None];d[:,2]=np.abs(d[:,2])*np.where(rg.random(n)<.8,1,-1);P.append(c+d*(r*rg.uniform(.82,1.06,n))[:,None]*V(1,1,.85));N.append(d)
        P=np.vstack(P);N=np.vstack(N);k=np.ones(len(P),bool)
        for c,r in C: k&=np.linalg.norm((P-c)/V(1,1,.85),axis=1)>r*.8
        P=P[k];N=N[k];n=len(P);N=N+rg.normal(size=(n,3))*.45;N/=np.linalg.norm(N,axis=1)[:,None];u=np.cross(N,rg.normal(size=(n,3)));u/=np.linalg.norm(u,axis=1)[:,None];v=np.cross(N,u);z=rg.uniform(.06,.11,n)[:,None]
        q=np.stack([P-u*z*.6,P-v*z+N*z*.2,P+u*z*.6,P+v*z*1.1+N*z*.2],1).reshape(-1,3);n_=NT('leaf%d'%kind);hz=n_.new('ShaderNodeSeparateXYZ');n_.put(hz.inputs[0],n_.obj());a=n_.mix(n_.attr('rnd'),h(('#3c8420','#5a9a22')[kind]),h(('#94c83c','#c4d448')[kind]));a=n_.mix(n_.mr(hz.outputs[2],1.9,4.2),n_.mix(.55,a,h('#1c4a24')),a);lf=mkmesh('leaves%d'%kind,q,np.arange(4*n).reshape(-1,4),n_.bsdf(a,.55,sss=.35,sssr=(.4,1,.1),ssss=.08,spec=.3),{'rnd':np.repeat(rg.random(n),4)},False);core=S(.06);[core.ell(c,V(r,r,r*.85)*.86) for c,r in C];nc=NT('core');co_=core.mesh('core%d'%kind,nc.bsdf(h('#2a5a1c'),.9))
        _tm[kind]=[t,lf,co_]
        for x in _tm[kind]: x.location=(0,-300,-90)
    o=[]
    for x in _tm[kind]: y=bpy.data.objects.new('tree',x.data);bpy.context.scene.collection.objects.link(y);o.append(y)
    place(o,pos,rt,s);return o
def cloud(c,s,seed):
    rg=np.random.default_rng(seed);b=S(.09);[b.ell((rg.normal()*1.6,rg.normal()*.5,abs(rg.normal())*.45),rg.uniform(.55,1.05)*V(1,1,.85),k=.12) for _ in range(13)];b.op('i',lambda P:-P[...,2]-.35,.3,sig='cf');b.disp(lambda p:fbm(p,1.6,5,seed)*.16,'cd%d'%seed);n=NT('cloud');o=b.mesh('cloud%d'%seed,n.bsdf((.9,.92,.96),1.,sss=.0,em=(.62,.76,1.),ems=.42));place([o],c,0,s);o.visible_shadow=False;return o
