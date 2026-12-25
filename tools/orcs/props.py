from beast import *
def skull(o,F,s=1.):
    b=S(.014*s);E=lambda c,r,k=.06,m='u':b.ell(F(*c),V(r)*F.s,F.R,k=k*F.s,m=m);T=lambda P,r,k=.03,m='u',n=16:b.tube(F.pts(P),np.array(r)*F.s,n,k=k*F.s,m=m)
    E((0,.05,.1),(.36,.34,.28));E((0,-.32,-.18),(.22,.26,.36));E((0,-.45,-.45),(.17,.16,.16))
    for q in (1,-1):
        T([(q*.08,-.3,.2),(q*.22,-.3,.24),(q*.36,-.1,.16)],[.04,.055,.05]);E((q*.29,-.12,-.13),(.09,.17,.06));E((q*.2,-.3,.05),(.105,.17,.1),.03,'s');E((q*.07,-.58,-.32),(.045,.12,.12),.03,'s')
        T([(q*.3,.05,.2),(q*.62,.0,.32),(q*.95,-.12,.22),(q*1.12,-.3,.5),(q*1.05,-.4,.85)],[.13,.12,.09,.06,.012],n=26)
        for i in range(4): b.cone(F(q*.13,-.52+i*.09,-.55),F(q*.135,-.53+i*.09,-.68),.035*F.s,.012*F.s,k=.005)
        b.dent(F.pts([(q*.05,-.4,.05),(q*.09,-.5,-.15)]),.015,.02);b.mtube('paint',F.pts([(q*.2,-.36,.2),(q*.2,-.4,-.15)]),.05,.02)
    b.dent(F.pts([(.02,-.2,.35),(-.03,-.35,.2),(.03,-.45,0)]),.012,.03);b.disp(lambda p:fbm(p,8,4,3)*.018,'s');o.append(b.mesh('skull',bone()))
def hut(roof=None,ban=('#8a2a14','#7c4a18')):
    o=[];b=S(.02);rg=np.random.default_rng(6);NY=5;ys=np.linspace(-1.5,1.7,NY)
    arch=lambda s,y:[(s*1.55,y,-.2),(s*1.86,y,.6),(s*1.72,y,1.5),(s*1.12,y,2.35),(s*.32,y,2.95),(-s*.28,y,3.3)]
    for i,y in enumerate(ys):
        if i==0: continue
        for s in (1,-1): b.tube([V(p)+rg.normal(size=3)*.02 for p in arch(s,y+.04*s)],[.15,.12,.1,.085,.075,.05],26);b.ell((s*1.55,y,0),.22,k=.1)
    for s in (1,-1): # front tusks
        y=-1.62;b.tube([(s*1.75,y,-.2),(s*2.12,y-.1,.8),(s*1.95,y-.15,1.9),(s*1.1,y-.12,2.9),(-s*.15,y-.1+.14*s,3.65),(-s*1.05,y-.25,4.5)],[.3,.3,.26,.2,.13,.02],34)
        for z in np.linspace(.1,.9,4): b.dent([(s*2.4,y,z),(s*2,y-.4,z+.05),(s*1.6,y-.1,z)],.03,.02)
    b.disp(lambda p:fbm(p,(4,4,4),5,3)*.035,'r');o.append(b.mesh('ribs',bone()))
    # hide roof
    nu,nv=220,200;U=np.linspace(0,1,nu);v=np.linspace(-1,1,nv);base=spl([(1.5,0,.12),(1.8,0,.6),(1.66,0,1.5),(1.06,0,2.32),(.3,0,2.88),(0,0,2.96)],100)[:,[0,2]]
    Yv=-1.55+U*3.35;fr=(U*(NY-1))%1;sag=np.sin(fr*np.pi)**1.2;t=1-np.abs(v);X=np.interp(t,np.linspace(0,1,100),base[:,0]);Z=np.interp(t,np.linspace(0,1,100),base[:,1])
    sg=np.sign(v);inw=(1.055-.17*sag[:,None]*np.sin(np.clip(t,0,1)*np.pi*.9+.25));P=np.stack([X*sg*inw,np.repeat(Yv[:,None],nv,1),-.0+Z*(1.035-.07*sag[:,None]*t)],-1)
    P[...,2]+=np.where(t<.06,(.06-t)*4*(fbm(np.stack([Yv*3,Yv*0,Yv*0],1),1,3)[:,None]),0);nz=fbm(P,(2.5,4,2.5),4,8)*.05+ridge(P,(1.2,7,1.2),3,4)*.028;P[...,0]+=nz*sg*np.clip(np.abs(X)/.6,0,1);P[...,2]+=nz*.6
    pat=np.floor(U*(NY-1)).clip(0,NY-2)[:,None]*3.1+np.floor(t*2.6+(np.floor(U*(NY-1))[:,None]*.37))*1.7+sg*.9;pat=(np.sin(pat*12.9)*43758.5)%1
    seam=np.minimum(np.abs(((t*2.6+np.floor(U*(NY-1))[:,None]*.37)%1)-.0),1)[...]*1.15;i,j=np.meshgrid(np.arange(nu-1),np.arange(nv-1),indexing='ij');i=i.ravel();j=j.ravel()
    n=NT('hide');pt=n.attr('pat');c=n.ramp(pt,[(p,h(q)) for p,q in zip((0,.35,.6,.85,1),roof or ('#5a3a22','#8a6238','#4a2f22','#77604a','#93512c'))]);c=n.mix(n.mr(n.noise(3,7,.7),.4,.7,0,.8),c,h('#2a1a10'));c=n.mix(n.mr(n.attr('seam'),.05,.0),c,h('#170d07'));c=n.mix(n.mr(n.noise(1.4,5,.6),.55,.7,0,.6),c,h('#4a4a2c'));tr=n.noise(14,6,.7)
    hm=n.bsdf(c,.65,n.bump(n.ma('ADD',tr,n.ma('MULTIPLY',n.noise(5,5),2)),.7,.03),spec=.35,sss=.15,sssr=(1,.4,.15),ssss=.1);r=mkmesh('roof',P.reshape(-1,3),np.stack([i*nv+j,(i+1)*nv+j,(i+1)*nv+j+1,i*nv+j+1],1),hm,{'pat':pat.ravel()*np.ones(nu*nv) if pat.size==nu*nv else np.broadcast_to(pat,(nu,nv)).ravel(),'seam':seam.ravel()})
    m=r.modifiers.new('s','SOLIDIFY');m.thickness=.04;o.append(r)
    # stitches + lashings
    st=[];kk=[]
    for q in range(1,NY-1):
        y=ys[q];
        for s in (1,-1):
            A=spl(arch(s,y),60)
            for a in range(8,52,4): p=A[a]+nrm(A[a]*V(1,0,.3))*.06;st.append(spl([p+V(0,-.2,.0),p+V(0,0,.13),p+V(0,.2,.0)],6))
    o.append(tubemesh('stitch',st,[.02]*len(st),ropem()));R=[]
    for q in range(NY): y=ys[q]-(.15 if q==0 else 0);R.append([V(.0+.19*math.cos(a),y+.22*math.sin(a),3.0+(.35 if q==0 else .02)+.012*a) for a in np.linspace(0,26,110)])
    R.append(spl([(0,-1.7,3.42),(0,0,3.05),(0,1.7,3.1)],20));o.append(rope('hrope',R,.035,ropem()))
    # door hides drawn aside, floor, forge
    for s in (1,-1): o.append(flap('drape%d'%s,[(s*1.62,-1.5,1.5),(s*1.2,-1.55,2.2),(s*.62,-1.52,2.68)],(s*.16,-.05,-1),1.75 if s>0 else 1.5,leather('#6d4527','#2f1a0e',.6),50,60,.07,3,.12,.03,11+s,(0,-1,0),taper=-.05))
    f=S(.022);
    for a in np.arange(11)*.571: f.ell((math.cos(a)*.62,.2+math.sin(a)*.55,.18),rg.uniform(.17,.25,3),k=.03)
    f.disp(lambda p:fbm(p,5,4,2)*.05,'r');o.append(f.mesh('forge',rock(moss=0)));cn=NT('coal');g=cn.noise(9,4,.6);cn.bsdf((.02,.012,.01),.9,em=cn.ramp(g,[(.4,(.05,.0,0)),(.55,(1,.16,.01)),(.7,(1,.5,.1))]),ems=9);k=S(.025)
    for p in rg.normal(size=(40,3))*V(.27,.25,.06):k.ell(V(0,.2,.24)+p,rg.uniform(.07,.13,3),k=.01)
    k.disp(lambda p:fbm(p,14,3,2)*.03,'c');o.append(k.mesh('coals',cn.m));o.append(flame('forgef',(0,.2,.28),1.15,.4,8))
    an=S(.014);an.box((.85,-.95,.52),(.3,.12,.09),rd=.03);an.cone((1.1,-.95,.55),(1.42,-.95,.58),.085,.012,k=.05);an.box((.85,-.95,.38),(.12,.08,.14),rd=.02,k=.08);an.disp(lambda p:fbm(p,9,3,1)*.01,'a');o.append(an.mesh('anvil',iron('#4a4745',.2)));lg=S(.018);lg.cyl((.85,-.95,-.1),(.85,-.95,.27),.27,.03);lg.disp(lambda p:fbm(p,(7,7,2),4,1)*.03,'l');o.append(lg.mesh('stump',wood(2)))
    skull(o,Fr((0,-1.95,2.75),eul(12,0,0),1.25))
    # posts, banners, torches
    w=S(.018)
    for s,x,y in ((1,2.75,-2.0),(-1,-2.7,-1.9)):
        w.tube([(x,y,-.2),(x+.05*s,y,1.6),(x,y+.05,3.3)],[.085,.075,.05],12);w.tube([(x-.6,y-.04,2.95),(x,y-.07,3.02),(x+.6,y-.04,2.93)],[.04,.05,.04],8);o.append(banner('hban%d'%s,(x,y-.13,2.95),(1.05,0,0),1.75,(.06*s,.05,-1),a=ban[0] if s>0 else ban[1],b='#34120a',seed=5+s))
    for i in range(5): x=-1.2+rg.random()*.2;
    w.box((-2.35,-1.5,.35),(.05,.6,.05),rd=.01)
    # barrels
    for x,y,z in ((2.45,-1.15,0),(2.95,-.75,0),(2.65,-.9,.0)): 
        if y==-.9: continue
        rev(w,(x,y,z),(0,0,1),[(.0,.06),(.24,.05),(.3,.35),(.24,.68),(0,.66)],.035,n=16)
        for a in np.arange(12)*.5236: w.dent([(x+.33*math.cos(a),y+.33*math.sin(a),z+.05),(x+.36*math.cos(a),y+.36*math.sin(a),z+.35),(x+.33*math.cos(a),y+.33*math.sin(a),z+.7)],.013,.025)
    w.disp(lambda p:fbm(p,(6,6,2),4,7)*.02,'w');o.append(w.mesh('hwood',wood(2)));ir=S(.014)
    for x,y in ((2.45,-1.15),(2.95,-.75)):
        for z,r in ((.16,.31),(.55,.315)): ir.tor((x,y,z),(0,0,1),r,.022,sq=2.2)
    for s in (1,-1):
        c=V(s*1.95,-1.95,1.55);ir.tube([(s*1.95,-1.75,1.0),(s*2.05,-2.0,1.1),c],[.035,.03,.03],8);rev(ir,c,(0,0,1),[(.02,0),(.13,.06),(.16,.2)],.02);o.append(flame('torch%d'%s,c+V(0,0,.1),.55,.12,20+s))
    ir.disp(lambda p:fbm(p,8,3,2)*.012,'i');o.append(ir.mesh('hiron',iron()));return o
def chest():
    o=[];w=S(.0085);ir=S(.007);gd=S(.006);L,D,Hh=.68,.43,.5
    for i in range(3): z=.11+i*.165;[w.box((0,s*D,z),(L,.045,.08),rd=.014) for s in (1,-1)];[w.box((s*L,0,z),(.045,D,.08),rd=.014) for s in (1,-1)]
    w.box((0,0,.05),(L,D,.04),rd=.01)
    for x in (-.4,.4,-L,L):
        for s in (1,-1): ir.box((x,s*(D+.045),.27),(.055,.018,.28),rd=.009);[ir.ell((x,s*(D+.066),z),.02,k=.004) for z in (.08,.2,.34,.48)]
    for s in (1,-1):
        for z in (.045,.5): ir.box((0,s*(D+.04),z),(L+.05,.02,.035),rd=.009);ir.box((s*(L+.04),0,z),(.02,D+.05,.035),rd=.009)
        ir.tor((s*(L+.1),0,.32),(.4*s,0,1),.1,.02)
        for y in (1,-1): gd.ell((s*(L+.03),y*(D+.03),.03),(.09,.09,.07),k=.02);gd.ell((s*(L+.05),y*(D+.05),.52),(.07,.07,.05),k=.02)
    gd.ell((0,-D-.06,.4),(.14,.035,.16),k=.02);gd.ell((0,-D-.09,.42),(.03,.04,.045),k=.01,m='s');gd.tor((0,-D-.08,.4),(0,1,0),.13,.018)
    for a in np.arange(5)*.5+2.14-.0: gd.cone((0,-D-.07,.52),(.13*math.cos(a-.0),-D-.07,.52+.13*math.sin(a)*(1 if math.sin(a)>0 else 0)),.018,.01) if math.sin(a)>.3 else 0
    # lid
    R=rot('x',-58);O=V(0,D,.53);A=lambda x,y,z:O+R@V(x,y-D,z);lw=S(.0085)
    for i in range(7): a=math.radians(12+i*26);y=math.cos(a)*D;z=math.sin(a)*.34;RR=R@rot('x',math.degrees(math.atan2(math.cos(a)*.34,-math.sin(a)*D)) if 0 else 0);lw.tube([A(-L,y,z),A(L,y,z)],[.075,.075],6)
    lw.op('s',f_cyl(A(-L+.06,0,-.02),A(L-.06,0,-.02),.31,.02),.02,sig='lid');lw.disp(lambda p:fbm(p,(2,14,14),4,3)*.012,'l');o.append(lw.mesh('lid',wood(0,'#5b2f1c','#2a120a')))
    for x in (-.4,.4,-L,L): ir.tube([A(x,math.cos(a)*(D+.06),math.sin(a)*(.34+.075)) for a in np.linspace(.02,3.12,24)],.034,raw=True)
    for x in (-.4,.4):[ir.ell(A(x,math.cos(a)*(D+.09),math.sin(a)*(.34+.108)),.02,k=.004) for a in np.linspace(.2,2.9,6)]
    gd.tube([A(-L,-D-.05,.01),A(L,-D-.05,.01)],.035,6);t=A(0,0,.45);gd.ell(t,(.1,.1,.05),R,k=.02);[gd.cone(t,t+R@V(.1*math.sin(a),.05*0,.13*math.cos(a)),.02,.008) for a in (-.9,-.45,0,.45,.9)]
    w.disp(lambda p:fbm(p,(2,14,14),4,3)*.012,'l');o.append(w.mesh('chestw',wood(0,'#5b2f1c','#2a120a')));ir.disp(lambda p:fbm(p,14,3,3)*.006,'l');o.append(ir.mesh('chesti',iron('#57504a',.45)));o.append(gd.mesh('chestg',brass()))
    # coins
    n=NT('gold');cc=n.mix(n.noise(9,4),h('#ffd650'),h('#dba024'));gm=n.bsdf(cc,.24,n.bump(n.noise(60,3),.3,.004),metal=1.);rg=np.random.default_rng(1);VS=[];QS=[];m=18;a=np.arange(m)/m*6.2832;prof=[(0.001,.55),(.72,.55),(.78,1),(.95,1),(1,.7),(1,-.7),(.95,-1),(.78,-1),(.72,-.55),(.001,-.55)];C=np.concatenate([np.stack([np.cos(a)*r,np.sin(a)*r,np.full(m,z*.16)],1) for r,z in prof]);i,j=np.meshgrid(np.arange(9),np.arange(m),indexing='ij');q=np.stack([i*m+j,i*m+(j+1)%m,(i+1)*m+(j+1)%m,(i+1)*m+j],-1).reshape(-1,4)[:,::-1]
    PT=[]
    for k in range(900):
        x,y=rg.uniform(-.62,.62),rg.uniform(-.38,.38);PT.append((x,y,.44+.27*max(0,1-(x/.75)**2-(y/.55)**2)+rg.random()*.05,38))
    for k in range(330): r=abs(rg.normal())*.42;x=rg.normal()*.42;y=-D-.1-r;PT.append((x,y,.03+max(0,.24-r*.42)*rg.random()*(abs(x)<.5),20))
    for k in range(60): PT.append((rg.uniform(-.55,.55),-D-.06+rg.normal()*.02,.52+rg.random()*.05,30))
    for k,(x,y,z,tl) in enumerate(PT): VS.append(V(x,y,z)+(C*rg.uniform(.05,.066))@(eul(rg.normal()*tl,rg.normal()*tl,rg.random()*360).T));QS.append(q+k*len(C))
    o.append(mkmesh('coins',np.vstack(VS),np.vstack(QS),gm,smooth=False))
    gb=S(.006);c=V(.27,-.05,.72);ax=nrm(V(.4,-.3,1));rev(gb,c,ax,[(.09,0),(.03,.03),(.022,.12),(.09,.18),(.115,.3)],.012,n=24);crn=V(-.24,-.12,.74);cx=nrm(V(-.3,-.45,1));gb.tor(crn,cx,.145,.016,sq=1.8);Rc=frame_to(cx)
    for a_ in np.arange(8)*.785: u=Rc@V(math.cos(a_),math.sin(a_),0);gb.cone(crn+u*.145,crn+u*.165+cx*.12,.02,.006,k=.01);gb.ell(crn+u*.167+cx*.13,.017,k=.004)
    o.append(gb.mesh('goblet',gm));gn=NT('gem');gr=gn.bsdf((.45,.0,.012),.05,em=(1,.03,.02),ems=.08,coat=1);g2=S(.006)
    for k in range(16): p=V(rg.uniform(-.5,.5),rg.uniform(-.33,.25),.0);p[2]=.55+.2*max(0,1-(p[0]/.75)**2-(p[1]/.55)**2);g2.box(p,(.035,.035,.045),eul(*rg.uniform(0,90,3)),rd=.006)
    o.append(g2.mesh('gems',gr))
    ch=[spl([(-.75,-.62,.02),(-.5,-.6,.1),(-.2,-.56,.3),(-.02,-.53,.36)],20),spl([(.05,-.53,.3),(.3,-.6,.06),(.7,-.7,.03),(1.1,-.55,.03),(1.35,-.75,.03)],24),spl([(.72,-.3,.52),(.82,-.2,.2),(.9,-.1,.03),(1.2,.05,.03)],16)];o.append(chain('chch',ch,.017,iron('#6a635c',.35)));return o
def balloon(c,r):
    o=[];b=S(.05);b.ell(c,(r,r,r*1.08),k=0);b.cone(V(c)-V(0,0,r*.7),V(c)-V(0,0,r*1.35),r*.62,r*.25,k=r*.5)
    for i in range(12): a=i*.5236;P=[V(c)+V(math.cos(a)*math.sin(t)*r,math.sin(a)*math.sin(t)*r,math.cos(t)*r*1.08) for t in np.linspace(.05,2.5,14)];b.dent(P,.09,.11,14)
    b.disp(lambda p:fbm(p,1.6,5,3)*.09,'b');n=NT('ball');v=n.vor(.75);c1=n.ramp(v.outputs['Color'],[(0,h('#7a4426')),(.35,h('#a8763f')),(.6,h('#5d3a2a')),(.8,h('#8f8062')),(1,h('#7c2c1a'))]);e=n.vor(.75,'DISTANCE_TO_EDGE');c1=n.mix(n.mr(e.outputs[0],.0,.03,.9,0),c1,h('#1c1009'));c1=n.mix(n.mr(n.noise(2.5,7,.7),.45,.72,0,.7),c1,h('#2e1e14'));o.append(b.mesh('balloon',n.bsdf(c1,.7,n.bump(n.noise(4,6),.6,.08),sss=.1,ssss=.3)))
    R=[];c=V(c)
    for z in (-.35,.15,.6): rr=r*math.sqrt(max(0,1-z*z))*1.03;R.append([c+V(rr*math.cos(a),rr*math.sin(a),z*r*1.08+.05*math.sin(a*12)) for a in np.linspace(0,6.283,90)])
    for i in range(12): a=i*.5236+.26;R.append([c+V(math.cos(a)*math.sin(t)*r*1.03,math.sin(a)*math.sin(t)*r*1.03,math.cos(t)*r*1.11) for t in np.linspace(.05,1.95,30)]+[c+V(math.cos(a)*r*.3,math.sin(a)*r*.3,-r*1.9)])
    o.append(rope('ballr',R,.045,ropem()));return o
def rotor(c,r,ax):
    o=[];F=Fr(c,frame_to(ax));w=S(.022);w.cyl(F(0,0,-.5),F(0,0,.2),.14,.03);w.ell(F(0,0,.18),.2,F.R,k=.04)
    for i in range(4):
        G=F.R@rot('z',i*90+20)@rot('x',24);w.tube([F.o,F.o+G@V(r,0,0)],[.08,.045],6)
        for j in range(5): w.box(F.o+G@V(r*(.32+.155*j),.12,0),(r*.07,.36,.022),G@rot('z',(j%3-1)*2.),rd=.01)
    w.disp(lambda p:fbm(p,5,4,3)*.02,'r');o.append(w.mesh('rotor',wood(1)));return o
