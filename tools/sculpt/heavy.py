from hall import *
def wheel(wd,ir,br,c,r,s,sp=8,tilt=5):
    """c hub centre, r radius, s=+1/-1 side (axis x)"""
    R=rot('y',-s*tilt)@rot('x',11*r);c=V(c);A=lambda a,q,x=0:c+R@V(x*s,q*math.cos(a),q*math.sin(a));ax=R[:,0]
    wd.cyl(A(0,0,-.075),A(0,0,.075),r,.03,r*.76);wd.cyl(A(0,0,-.14),A(0,0,.2),.17*max(r,.75),.03)
    for i in range(sp): a=i*6.2832/sp;wd.tube([A(a,.1),A(a,r*.5),A(a,r*.82)],[.07,.05,.065],6,k=.02);wd.dent([A(a+3.1416/sp,r*.75,.08),A(a+3.1416/sp,r*1.0,.08)],.012,.03);ir.ell(A(a+.4,r*.88,.085),.028,k=0);ir.ell(A(a+.0,r*.88,.085),.028,k=0)
    ir.cyl(A(0,0,-.095),A(0,0,.095),r+.05,.015,r-.005)
    for i in range(int(r*22)): a=i*6.2832/int(r*22);ir.box(A(a,r+.055),(.085,.05,.03),R@rot('x',math.degrees(a)),rd=.012)
    ir.cyl(A(0,0,.13),A(0,0,.17),.185*max(r,.75),.01);br.ell(A(0,0,.2),(.09,.13,.13),R,k=0);br.ell(A(0,0,.28),.05,k=.02)
def cart(pos=(0,0,0),rt=0.,pose='roll',sc=1.,glow=1.):
    """steam-driven wall breaker with a giant iron fist. pose 'roll' | 'punch' (fist driven forward, front reared up)"""
    pn=pose=='punch';B=Build('cart',7);o=B.o;rg=B.rg;wd=S(.0125);ir=B.ir;br=S(.0105);bl=S(.0125);ir.vox=.0125
    wheel(wd,ir,br,(1.18,-1.2,.68),.62,1);wheel(wd,ir,br,(-1.18,-1.2,.68),.62,-1);wheel(wd,ir,br,(1.25,1.15,1.0),.94,1,10);wheel(wd,ir,br,(-1.25,1.15,1.0),.94,-1,10)
    ir.cyl((-1.2,-1.2,.68),(1.2,-1.2,.68),.07);ir.cyl((-1.25,1.15,1.),(1.25,1.15,1.),.08)
    # chassis
    for s in (1,-1): B.bm.append(beam((s*.78,-1.95,1.0),(s*.78,2.25,1.15),.17,.24,(s,0,0)));[ir.box((s*.88,y,1.04+.036*y/1),(.02,.06,.15),rd=.01) for y in (-1.6,-.6,.3,1.7)];[ir.ell((s*.91,y,1.04+.036*y+z),.028,k=0) for y in (-1.6,-.6,.3,1.7) for z in (-.08,.08)]
    for y in (-1.85,-.7,.45,1.2,2.2): B.bm.append(beam((-.98,y,1.02+.036*y),(.98,y,1.02+.036*y),.18,.16,(0,-1,0)))
    # boiler
    a,b=V(0,-1.72,1.86),V(0,.55,1.92);R_=.72;bl.cyl(a,b,R_,.05);bl.ell(b,(.68,.3,.68),k=.03);bl.disp(lambda p:fbm(p,3.2,4,2)*.022,'bo');bl.dent([(-.4,-1.0,2.4)],.13,.05);bl.dent([(.55,-.3,2.3)],.12,.045);bl.mask('paint',lambda P:np.maximum(np.abs(P[...,1]+.62)-.93,-9),.005);bl.sig.append('bp');o.append(bl.mesh('cart_boil',steel('#7f858f',.3)))
    for y in (-1.5,-.8,-.05,.45): c=a+(b-a)*(y+1.72)/2.27;br.cyl(c-V(0,.05,0),c+V(0,.05,0),R_+.045,.012,R_-.03);[br.ell(c+V((R_+.05)*math.cos(t),0,(R_+.05)*math.sin(t)),.027,k=0) for t in np.arange(16)*.3927]
    # face plate
    fc=a+V(0,-.02,0);Ff=Fr(fc);sm=lambda P:np.maximum(np.maximum(np.hypot(P[...,0]/.47,(P[...,2]-fc[2]-.02)/.42)-1,-(np.hypot(P[...,0]/.62,(P[...,2]-fc[2]-.27)/.42)-1))*.4,np.abs(P[...,1]-fc[1])-.25)
    pl=S(.0095);pl.cyl(fc-V(0,.07,0),fc+V(0,.1,0),.78,.03);pl.ell(fc+V(0,-.03,0),(.62,.14,.62),k=.05);pl.op('s',sm,.03,sig='smile')
    for s in (1,-1): pl.cyl(Ff(s*.29,-.05,.2),Ff(s*.29,-.21,.2),.19,.02,.13,k=.03);pl.cyl(Ff(s*.29,-.4,.2),Ff(s*.29,.05,.2),.135,.01,m='s');pl.tube([Ff(s*.52,-.16,.43),Ff(s*.3,-.25,.4),Ff(s*.1,-.22,.27)],[.05,.075,.055],10,k=.03);pl.dent([Ff(s*.62,-.05,-.1),Ff(s*.5,-.15,-.25)],.02,.02)
    pl.disp(lambda p:fbm(p,7,4,2)*.01,'fp');o.append(pl.mesh('cart_face',steel('#737a84',.35)))
    for i in range(18): t=i*.349;br.ell(Ff(.7*math.cos(t),-.08,.7*math.sin(t)),.033,k=0)
    br.tube([Ff(-.5,-.13,.02),Ff(-.36,-.2,-.24),Ff(0,-.23,-.43),Ff(.36,-.2,-.24),Ff(.5,-.13,.02)],.032,22,k=0);br.tube([Ff(-.5,-.13,.02),Ff(-.3,-.2,-.06),Ff(0,-.23,-.15),Ff(.3,-.2,-.06),Ff(.5,-.13,.02)],.028,22,k=0)
    for x in np.linspace(-.34,.34,7): zb=-.42*math.sqrt(max(0,1-(x/.47)**2))+.02;zt=.27-.42*math.sqrt(1-(x/.62)**2);ir.cone(Ff(x,-.13,zb-.02),Ff(x,-.13,zt+.02),.026,k=0)
    br.cone(Ff(0,-.05,.05),Ff(0,-.36,.0),.085,.115,k=.02);br.ell(Ff(0,-.38,.0),(.12,.06,.12),k=.02)
    for s in (1,-1): br.tor(Ff(s*.29,-.215,.2),(0,1,0),.155,.026)
    n=NT('furn');g=n.noise(3.5,5,.6);z=n.new('ShaderNodeSeparateXYZ');n.put(z.inputs[0],n.obj());hz=n.mr(z.outputs[2],1.45,1.9);n.bsdf((.02,.01,.01),.9,em=n.ramp(n.ma('ADD',g,n.ma('MULTIPLY',hz,-.25)),[(.2,(.5,.03,0)),(.4,(1,.2,.01)),(.62,(1,.5,.07))]),ems=5*glow);o.append(solid('cart_fire',[(Ff(0,.02,-.2),(.52,.02,.3),None)],n.m))
    for i,s in enumerate((1,-1)): o.append(eyeball('cart_e%d'%i,Ff(s*.29,-.07,.2),.15,nrm(V(s*-.12,-1,-.1)),lampeye(glow)))
    # chimney, dome, pipes
    c=V(0,-1.05,2.5);P=[c,c+V(0,.02,.5),c+V(.1,.05,.95),c+V(.03,.05,1.4)];st=S(.0125);st.tube(P,[.21,.2,.19,.2],16,k=0);st.cone(P[3]-V(0,0,.05),P[3]+V(0,0,.32),.2,.34,k=.02);st.cone(P[3]+V(0,0,.1),P[3]+V(0,0,.42),.12,.27,k=.02,m='s');st.cone(c-V(0,0,.05),c+V(0,0,.13),.33,.23,k=.04);st.op('i',(lambda z_:lambda Q_:Q_[...,2]-f32(z_))(P[3][2]+.36),.02,sig='cmtop');st.dent([c+V(-.2,-.1,.75)],.1,.05);st.disp(lambda p:fbm(p,5,4,2)*.014,'cm');o.append(st.mesh('cart_chim',iron('#4a4a4c',.4)))
    br.tor(P[1]+V(.0,0,.02),(0,0,1),.215,.035);br.tor(P[2],(-.05,0,1),.205,.035);br.tor(P[3]+V(0,0,.3),(0,0,1),.335,.035)
    rev(br,(0,-.42,2.55),(0,0,1),[(.25,.0),(.24,.16),(.17,.28),(.06,.33),(.05,.42),(.09,.46),(0,.5)],.03,n=20);br.cone((-.33,-.1,2.45),(-.33,-.1,2.85),.035,k=0);br.cone((-.33,-.1,2.85),(-.33,-.1,3.05),.07,k=0)
    for s in (1,-1): br.tube([(s*.5,-1.4,2.42),(s*.78,-1.1,2.3),(s*.86,-.4,1.9),(s*.86,.3,1.75),(s*.8,.75,1.55)],.05,24,k=0);[br.tor((s*x,y,z),(0,1,-.3),.055,.022) for x,y,z in ((.86,-.35,1.88),(.86,.25,1.76))]
    # the fist
    dy=-.75 if pn else 0;w=S(.0125);w.tube([(0,.7+dy,1.0),(0,-.8+dy,.92),(0,-2.15+dy,.86)],[.25,.27,.27],8);w.disp(lambda p:fbm(p,(6,2,6),4,3)*.025,'lg');o.append(w.mesh('cart_log',wood(1)))
    fs=S(.0125);dm=S(.03);hc=V(0,-2.72+dy,.92);grip(fs,dm,hc,(1,0,0),V(0,.12,1),.1,side=1,s=2.75,wr=None);fs.cone(V(0,-2.35+dy,.95),V(0,-1.85+dy,.88),.36,.40,k=.08)
    for i in range(4): x=(i-1.5)*.242;fs.dent([V(x-.121,-3.2+dy,1.35),V(x-.121,-3.3+dy,1.0),V(x-.121,-3.2+dy,.6)],.02,.02);
    fs.dent([V(.2,-2.6+dy,1.4)],.1,.04);fs.disp(lambda p:fbm(p,5,4,2)*.02,'fi');o.append(fs.mesh('cart_fist',steel('#b4bac4',.15)))
    for y in (-1.88,-2.2): br.tor((0,y+dy,.89),(0,1,0),.41-.02*(y<-2),.05)
    for i in range(10): t=i*.628;br.ell((.41*math.cos(t),-2.04+dy,.89+.41*math.sin(t)),.04,k=0)
    for i in range(4): x=(i-1.5)*.242*1.0;q=V(x,hc[1]-.42,hc[2]+.33);br.cone(q,q+V(0,-.1,.1),.075,.03,k=.01)
    ch=[np.array([(s*.62,y,1.35),(s*.32,y+dy*.6,1.05)]) for s in (1,-1) for y in (-1.45,.1)];o.append(chain('cart_ch',ch,.024,iron('#6a635c',.35)))
    # driver platform and cabin
    for x in (-.3,0,.3): B.bm.append(beam((x,.62,1.62),(x,1.3,1.62),.28,.42,(0,0,1)))
    for i in range(9): B.bm.append(beam((-.95,.62+i*.2,1.33),(.95,.62+i*.2,1.33),.19,.06,(0,0,1)))
    for s in (1,-1):
        for i in range(3): B.bm.append(beam((s*.96,.7,1.5+i*.21),(s*.96,2.3,1.5+i*.21),.2,.05,(s,0,0)))
        for y in (.72,1.5,2.28): B.bm.append(beam((s*1.0,y,1.2),(s*1.0,y,2.15 if y<2 and y>1 else 2.05),.12,.12,(s,0,0)))
        for y,z in ((1.45,3.25),(2.28,3.1)): B.bm.append(beam((s*.9,y,2.),(s*.86,y,z),.11,.11,(s,0,0)))
        B.bm.append(beam((s*1.02,.68,2.12),(s*1.02,2.33,2.12),.11,.13,(s,0,0)));B.bm.append(beam((s*.9,1.5,2.5),(s*.88,2.1,3.15),.09,.08,(s,0,0)))
    for i in range(3): B.bm.append(beam((-.95,2.3,1.5+i*.21),(.95,2.3,1.5+i*.21),.2,.05,(0,1,0)))
    B.gable(Fr((0,1.95,3.12),rot('x',-3)),1.18,.68,.85,.24,.19,.05,.12)
    for s in (1,-1): o+=shield('cart_sh%d'%(s>0),(s*1.09,1.52,1.72),np.stack([V(0,s,0),V(0,0,1),V(s,0,0)],1),s>0,2)
    # driver
    ax=nrm(V(.0,-.25,1));hL=V(.34,-.42,1.02);d_,dd=soldier('cdrv',dict(che=(0,-.03,1.06),hd=(0,-.22,1.47),hr=eul(2,3,-6),elL=(.62,-.1,.96),haL=hL,shR=(-.4,-.04,1.3),elR=(-.8,-.08,1.4),haR=(-1.0,-.42,1.72)),'roar',{'L':('grip',ax,(.6,.3,0),.035),'R':('open',(-.05,-1,.25),(-.2,.2,1),-1)},'ginger','curl',look=(0,-1,-.1),visor=True,plume=True,seed=4)
    dp=V(.0,.92,1.84);place(d_,dp,0,.95);o+=d_;lv=dp+hL*.95;ir.cone(lv-ax*1.0,lv+ax*.18,.03,k=0);br.ell(lv+ax*.2,.06,k=0)
    # banner, sacks, lanterns, rope
    B.bm.append(beam((-.75,2.42,1.2),(-.85,2.5,4.55),.09,.09));B.banner((-.36,2.46,4.4),(.85,0,0),1.35,5,(0,-1,0));br.ell((-.85,2.5,4.62),.09,k=0)
    sk_=S(.013)
    for x,y,z,q in ((.45,2.0,1.6,.3),(-.35,2.05,1.6,.32),(.1,1.95,1.95,.28)): sk_.ell((x,y,z),(q,q*.9,q*.8),k=.02);sk_.cone((x,y,z+q*.6),(x+.05,y,z+q*1.05),.06,.13,k=.05)
    sk_.disp(lambda p:fbm(p,6,4,3)*.03+ridge(p,(7,7,3),2,3)*.012,'sk');o.append(sk_.mesh('cart_sack',burlap()));B.lantern((.98,-1.95,1.42));B.lantern((-.98,-1.95,1.42))
    o.append(rope('cart_rp',[[V(.95+.09*math.sin(a*.13),-.05+.2*math.cos(a),1.02+.2*math.sin(a)) for a in np.linspace(0,25,120)]],.03,ropem()))
    wd.disp(lambda p:fbm(p,(7,7,7),4,3)*.014,'wh');o.append(wd.mesh('cart_wh',wood(2,'#80502c','#40240f')));br.disp(lambda p:fbm(p,8,3,3)*.006,'cb');o.append(br.mesh('cart_br',hbrass()));B.done(1.5)
    if pn: place(o,(0,.0,0),0,1.);pv=V(0,1.15,1.);Rm=rot('x',-7);place(o,pv-Rm@pv,Rm)
    tf=(lambda p:pv+Rm@(V(p)-pv)) if pn else V
    T=place(o,pos,rt,sc);return o,{k:T(tf(v)) for k,v in dict(smoke=P[3]+V(0,0,.45),fire=Ff(0,-.35,-.2),fist=hc+V(0,-.5,0),steam=V(-.33,-.1,3.1),head=dp+dd['F'].o*.95).items()}
@memo
def lampeye(e=1.):
    n=NT('lampeye');c=n.ramp(n.attr('r'),[(0,(.02,.005,0)),(.17,(.02,.005,0)),(.22,(1,.3,.02)),(.5,(1,.55,.1)),(1,(.7,.18,.01))]);return n.bsdf(c,.08,em=c,ems=2.2*e,coat=1,coatr=.03)
