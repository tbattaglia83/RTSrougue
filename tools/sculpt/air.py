from builds import *
@memo
def featherm():
    n=NT('feather');t=n.attr('t');u=n.attr('u');c=n.mix(n.attr('tone'),h('#efd6a2'),h('#8a4a1c'));b=n.ma('SINE',n.ma('MULTIPLY',t,n.attr('bars')));c=n.mix(n.ma('MULTIPLY',n.mr(b,.2,.6),n.attr('bar')),c,h('#35190a'));c=n.mix(n.mr(n.attr('rnd'),0,1,0,.35),c,h('#d89a50'))
    c=n.mix(n.ma('MULTIPLY',n.mr(t,.5,.56),n.attr('blue')),c,n.mix(n.attr('rnd'),h(BLUE),h('#3f86f0')));c=n.mix(n.mr(n.ma('ABSOLUTE',u),.1,.05),c,h('#f0dcb0'));c=n.mix(n.ma('MULTIPLY',ao(n,.08),.6),c,h('#3a1e0c'))
    return n.bsdf(c,.6,n.bump(n.ma('SINE',n.ma('ADD',n.ma('MULTIPLY',n.ma('ABSOLUTE',u),30),n.ma('MULTIPLY',t,60))),.25,.01),spec=.3,sheen=.3)
def feathers(n,it,seed=0,th=.012):
    """it: (root, dir, normal, length, width, tone, bar, blue, curl)"""
    rg=np.random.default_rng(seed);a=5;b=10;T,U=np.meshgrid(np.linspace(0,1,b),np.linspace(-1,1,a),indexing='ij');T=T.ravel();U=U.ravel();w=np.sqrt(np.clip(T/.18,.12,1))*np.sqrt(np.clip(1-T**5,0.0,1));w=np.maximum(w,.06);VS=[];at={k:[] for k in ('t','u','rnd','tone','bar','bars','blue')}
    for p,d,nn,L,W,tone,bar,blue,curl in it:
        d=nrm(d);nn=nrm(V(nn)-d*np.dot(V(nn),d));x=np.cross(d,nn);VS.append(V(p)+d*(T*L)[:,None]+x*(U*w*W/2)[:,None]+nn*(-(U*w)**2*W*.13-curl*T*T*L+.02*L*np.sin(T*3.14))[:,None]);r=rg.random()
        for k,v in (('t',T),('u',U),('rnd',r),('tone',tone),('bar',bar),('bars',L*22),('blue',blue)): at[k].append(np.broadcast_to(v,T.shape))
    i,j=np.meshgrid(np.arange(b-1),np.arange(a-1),indexing='ij');i=i.ravel();j=j.ravel();q=np.stack([i*a+j,i*a+j+1,(i+1)*a+j+1,(i+1)*a+j],1);o=mkmesh(n,np.concatenate(VS),(q[None]+(np.arange(len(it))*a*b)[:,None,None]).reshape(-1,4),featherm(),{k:np.concatenate(v) for k,v in at.items()});m=o.modifiers.new('s','SOLIDIFY');m.thickness=th;return o
@memo
def plumm(c='#c08a50',b='#8a5426'): n=NT('plum');return n.bsdf(n.mix(n.mr(n.noise(5,5),.35,.7),h(c),h(b)),.8,n.bump(n.noise(18,5),.7,.03))
def cover(n,sk,N,flow,L,W,tone,seed,where=None,blue=0,bar=.5,tilt=.16):
    P,Q=scatter(sk,N,seed,where);rg=np.random.default_rng(seed);it=[]
    for p,q in zip(P,Q):
        f=V(flow(p) if callable(flow) else flow);d=f-q*np.dot(f,q)
        if np.linalg.norm(d)<.15: continue
        it.append((p-q*.01,nrm(d)+q*tilt+rg.normal(size=3)*.07,q,L*rg.uniform(.8,1.2),W*rg.uniform(.85,1.15),float(np.clip((tone(p) if callable(tone) else tone)+rg.normal()*.1,0,1)),bar,blue,.12))
    return feathers(n,it,seed)
def owlhead(n,F,helm_=True,N=420,sleepy=False):
    """big round owl head, forward -y of F"""
    s=F.s;o=[];b=S(.014*s);b.ell(F(0,0,0),V(.54,.48,.5)*s,F.R,k=0);b.ell(F(0,-.2,-.12),V(.44,.34,.36)*s,F.R,k=.1*s);b.disp(lambda p:fbm(p,6,3,2)*.01,'oh')
    for q in (1,-1): b.ell(F(q*.2,-.56,.03),V(.2,.13,.21)*s,F.R,k=.05*s,m='s')
    hb=b.mesh(n+'_hbase',plumm());o.append(hb);loc=lambda p:F.R.T@(V(p)-F.o)/s
    o.append(cover(n+'_hf',hb,N,lambda p:F.R@V(0,.9,-.5),.2*s,.13*s,lambda p:1. if loc(p)[1]>-.2 else .6,3,where=lambda C:(((C-F.o)@F.R)[:,1]/s>-.3)*1.))
    it=[];rg=np.random.default_rng(4)
    for q in (1,-1):
        for rr,L,tn in ((.25,.21,1.),(.215,.17,.05),(.17,.13,.0)):
            k=26
            for i in range(k):
                a=i*6.2832/k+rg.normal()*.04;d=V(math.cos(a),0,math.sin(a))
                if q*d[0]<-.45 and rr>.17: continue
                it.append((F(q*.2+d[0]*rr,-.485+.35*(rr-.17)+(.05 if tn>.5 else 0),.03+d[2]*rr*1.05),F.R@(d+V(0,.22,0)),F.R@V(0,-1,0),L*s,.1*s,tn,0,0,.1))
        for i in range(7): t=i/6;it.append((F(q*(.05+.22*t),-.6+.14*t,.13+.2*t),F.R@V(q*(.75+.2*t),.12+.5*t,.75+.25*t),F.R@V(-q*.2,-1,.3),(.2+.13*t)*s,.1*s,.0 if i%2 else .12,0,0,-.1))
        for i in range(5): it.append((F(q*(.26+.03*i),-.2+.06*i,.36),F.R@V(q*(.42+.1*i),.25+.08*i,1),F.R@V(0,-1,.2),(.5-.06*i)*s,.15*s,.8,.3,0,-.15))
        e=S(.007*s);e.ell(F(q*.215,-.45,.03),.185*s,k=0);g=NT('owleye%d'%(q>0));e=e.mesh(n+'_eyeb%d'%q,g.bsdf(g.mix(g.noise(6,4),h('#ffb41e'),h('#ff7a08')),.08,em=(1,.42,.03),ems=.7,coat=1));o.append(e)
        p=S(.006*s);p.ell(F(q*.205,-.605,.02),V(.1,.045,.105)*s,F.R,k=0);pm=NT('owlpup');o.append(p.mesh(n+'_pup%d'%q,pm.bsdf((.005,.005,.008),.05,coat=1)))
        gl=S(.004*s);gl.ell(F(q*.205-.035,-.645,.065),.026*s,k=0);o.append(gl.mesh(n+'_gl%d'%q,emit((1,1,1),2.)))
        l=S(.007*s);l.ell(F(q*.215,-.445,.035),.2*s,k=0);u_=F.R@nrm(V(q*-.38,-.25 if not sleepy else -.6,1));c_=F(q*.215,-.45,.13 if not sleepy else .07);l.op('i',lambda P,u_=u_.astype(f32),c_=c_.astype(f32):-((P-c_)@u_),.01,sig=('lid',q,tuple(u_.round(3)),tuple(c_.round(3))));o.append(l.mesh(n+'_lid%d'%q,plumm('#c88a4a','#8a5226')))
    k=S(.007*s);k.tube([F(0,-.48,.04),F(0,-.62,-.03),F(0,-.67,-.16),F(0,-.63,-.29)],V(.07,.095,.07,.012)*s,18);k.dent([F(.0,-.75,-.12),F(.0,-.7,-.2)],.01*s,.0);o.append(k.mesh(n+'_beak',bone('#f0b040','#6a3a10')));o.append(feathers(n+'_face',it,5,.01))
    if helm_:
        c=S(.0085*s);c.ell(F(0,.06,.07),V(.565,.5,.52)*s,F.R,k=0);nn=[(F.R@nrm(V(*v)),F(*p)) for v,p in (((0,-.75,-1),(0,-.3,.36)),((1,0,-.62),(.24,0,.5)),((-1,0,-.62),(-.24,0,.5)),((0,1,-.5),(0,.25,.4)))]
        for i,(v,p) in enumerate(nn): c.op('i',lambda P,v=v.astype(f32),p=p.astype(f32):(P-p)@v,.02,sig=('ch',i,tuple(p.round(3)),tuple(v.round(3))))
        c.mask('paint',lambda P:P[...,0]*0-9.,.005);c.sig.append('chp');o.append(c.mesh(n+'_chan',steel()));br=S(.008*s);bp=[(.05*math.cos(a),0,.05*math.sin(a)) for a in (0,)];br.tube([F(-.25,-.3,.45),F(0,-.45,.36),F(.25,-.3,.45)],.03*s,20,k=0);rev(br,F(0,-.32,.52),F.R@V(0,-.4,1),[(.0,.02),(.09,.02),(.07,.07),(.05,.13),(0,.17)],.01);o.append(br.mesh(n+'_chbr',hbrass()))
    return tg(flat(o),'head')
def rocket(n,a,d,s=1.,lit=False):
    """firework: a = tail end of the paper tube, d = flight direction"""
    d=nrm(d);R=frame_to(d);a=V(a);A=lambda x,y,z:a+R@(V(x,y,z)*s);m=S(.0075*s);m.cyl(A(0,0,0),A(0,0,.62),.125*s,.015);o=[m.mesh(n+'_pap',hcloth('#f4ead0','#d8c498',1.,None,.1))]
    o.append(tubemesh(n+'_spi',[np.array([A(.128*math.cos(t+q),.128*math.sin(t+q),.02+.58*t/7) for t in np.linspace(0,7,50)]) for q in (0,2.094,4.189)],[.036*s]*3,hcloth(BLUE,BLUE2,1.,None,0),6));c=S(.0075*s);c.cone(A(0,0,.66),A(0,0,.95),.16*s,.012*s,k=0);c.op('s',f_box(A(0,0,.5),V(.4,.4,.11)*s,R),.01,sig=('rk',tuple(A(0,0,.5).round(3))));o.append(c.mesh(n+'_cap',hbrass()))
    g=S(.0075*s);g.tor(A(0,0,.03),d,.13*s,.022*s);g.tor(A(0,0,.6),d,.13*s,.022*s);g.ell(A(0,0,.96),.035*s,k=0);o.append(g.mesh(n+'_rbr',hbrass()));w=S(.0075*s);w.cone(A(.12,0,.45),A(.12,0,-.75),.026*s,.022*s,k=0);o.append(w.mesh(n+'_stk',wood(2,'#b08050','#6a4424')));o.append(rope(n+'_fuse',[np.array([A(0,0,.02),A(-.03,.02,-.1),A(-.09,0,-.17)])],.014*s,ropem()))
    if lit:
        f=S(.012*s);[f.cone(A(0,0,-.05),A(x,y,-z),.1*s,.012*s,k=.03) for x,y,z in ((0,0,.75),(.12,.05,.5),(-.1,.09,.55),(0,-.13,.45))];o.append(f.mesh(n+'_fire',emit((1,.5,.08),7.)))
        rg=np.random.default_rng(3);o.append(bricks(n+'_spk',[(A(*(rg.normal(size=2)*.16),-.3-rg.random()*.8),V(.02,.02,.02)*s*rg.uniform(.6,1.4),eul(*rg.uniform(0,90,3))) for _ in range(40)],emit((1,.72,.25),8.),.006,0,(-1,0,1)))
    return o
def owl(pos=(0,0,0),rt=0.,pose='rest',sc=1.):
    """knight on a giant owl with a rack of fireworks. pose 'rest' (gliding, wings level) | 'fire' (wings raised, a rocket leaving)"""
    n='owl';fi=pose=='fire';o=[];pv={};tilt=rot('x',-10);F=Fr((0,0,1.35),tilt)
    b=S(.02);b.ell(F(0,0,0),(.56,.86,.52),F.R,k=0);b.ell(F(0,-.5,.08),(.5,.46,.5),F.R,k=.15);b.cone(F(0,.5,-.02),F(0,1.05,-.02),.38,.14,k=.15);b.cone(F(0,-.55,.2),(0,-.85,1.85),.42,.36,k=.12);bd=b.mesh(n+'_base',plumm());o.append(bd);o.append(cover(n+'_bf',bd,1300,lambda p:V(0,1,-.12),.27,.17,lambda p:.15 if p[2]<1.3 and p[1]<.3 else .95,1))
    for q in (1,-1):   # legs
        k='leg_'+('l' if q>0 else 'r');l=S(.013);hp=V(q*.26,.12,.98);ft=V(q*.3,-.05,.42);l.cone(hp,ft+V(0,0,.12),.24,.09,k=0);lb=l.mesh(n+'_th'+k,plumm());g=[lb,cover(n+'_tf'+k,lb,120,(0,.1,-1),.2,.14,.15,6)];t=S(.009);c=S(.007)
        t.cone(ft+V(0,0,.15),ft,.085,.09,k=.03)
        for a in (-35,0,35,180): d=rot('z',a)@V(0,-1,0);p=[ft,ft+d*.16+V(0,0,.03),ft+d*.29-V(0,0,.06)];t.tube(p,[.075,.07,.06],10,k=.03);c.tube([p[2],p[2]+d*.09-V(0,0,.05),p[2]+d*.09-V(0,0,.17)],[.05,.04,.008],10)
        g+=[t.mesh(n+'_toe'+k,bone('#f2b23c','#9a5a14')),c.mesh(n+'_claw'+k,iron('#3a3634',.1))];o+=tg(g,k);pv[k]=hp
    it=[]
    for i in range(11): a=math.radians(-48+9.6*i);u=1-abs(i-5)/5;it.append((F(math.sin(a)*.12,.86,.05+.012*(5-abs(i-5))),F.R@V(math.sin(a),math.cos(a),0),(0,0,1),.85+.12*u,.27,.6,.9,1,.05))
    for i in range(8): a=math.radians(-40+11.4*i);it.append((F(math.sin(a)*.12,.7,.15),F.R@V(math.sin(a),math.cos(a),-.02),(0,0,1),.5,.24,.3,.3,0,.08))
    o+=tg([feathers(n+'_tail',it,7,.016)],'tail');pv['tail']=F(0,.8,.03)
    hF=Fr((0,-1.02,2.0),rot('x',-24),1.18);o+=owlhead(n,hF);pv['head']=V(0,-.8,1.8)
    for q in (1,-1):   # wings
        s='l' if q>0 else 'r';Sh=V(q*.42,-.22,1.62);Wr=Sh+V(q*.95,-.3,.14);Hd=Wr+V(q*.55,.12,.0);up=V(-q*.06,0,1);A_=S(.014);A_.cone(Sh-V(q*.1,0,0),(Sh+Wr)/2+V(0,.02,.03),.2,.15,k=0);A_.cone((Sh+Wr)/2+V(0,.02,.03),Wr,.15,.13,k=.05);H_=S(.014);H_.cone(Wr,Hd,.13,.06,k=0);a_=A_.mesh(n+'_arm'+s,plumm());h_=H_.mesh(n+'_hnd'+s,plumm());I=[];T_=[]
        for i in range(9): t=i/8;I.append((Sh*(1-t)+Wr*t+V(0,.04,-.05-.006*i),(q*(.02+.3*t),1,-.06),up,1.02+.1*t,.3,.55,.9,1,.06))
        for i in range(9): t=i/8;a=math.radians(74-66*t);T_.append((Wr*(1-t)+Hd*t+V(0,.02,-.05-.006*i),(q*math.cos(a),math.sin(a),.02),up,1.12+.12*math.sin(t*2.4),.27,.55,.9,1,.05))
        for r_,(L,W,tn,dz) in enumerate(((.66,.24,1.,.0),(.42,.2,.12,.05),(.26,.17,1.,.1))):
            for i in range(11): t=i/10;I.append((Sh*(1-t)+Wr*t+V(0,.03-.045*r_,dz+.02),(q*(.05+.25*t),1,-.1),up,L,W,tn,.2,0,.12))
            for i in range(9): t=i/8;a=math.radians(74-62*t);T_.append((Wr*(1-t)+Hd*t+V(0,.02-.035*r_,dz+.01),(q*math.cos(a),math.sin(a),-.04),up,L*.92,W,tn,.2,0,.12))
        wi=[a_,feathers(n+'_wf'+s,I,8,.014)];wt=[h_,feathers(n+'_wt'+s,T_,9,.014)]
        def turn(ob,p,deg): R=rot('y',-q*deg);bpy.context.view_layer.update();group(ob,V(p)-R@V(p),R);bpy.context.view_layer.update()
        if fi: turn(wt,Wr,22);turn(wi+wt,Sh,34)
        else: turn(wt,Wr,-7);turn(wi+wt,Sh,7)
        o+=tg(wi,'wing_'+s)+tg(wt,'wingtip_'+s);pv['wing_'+s]=Sh;pv['wingtip_'+s]=Sh+rot('y',-q*(34 if fi else 7))@(Wr-Sh)
    # tack: blanket, collar with a bell, saddle
    c=S(.014);c.ell(F(0,0,.0),(.66,.93,.63),F.R,k=0);c.op('i',f_box(F(0,.12,.35),(.9,.42,.52),F.R,.05),.03,sig='bl1');c.op('s',f_ell(F(0,0,0),(.62,.89,.59),F.R),.01,sig='bl2');c.disp(lambda p:fbm(p,(5,5,2),3,3)*.012,'blk');o.append(c.mesh(n+'_blan',hcloth()));br=S(.011)
    for y in (-.28,.53): e=math.sqrt(1-(y/.93)**2);br.tube([F(.665*e*math.cos(a),y,.64*e*math.sin(a)) for a in np.linspace(-.28,3.42,40)],.03,raw=True)
    B_=[(.56*math.cos(a),-.62+.14*math.sin(a),.2+.55*math.sin(a)) for a in np.linspace(0,6.283,44)];col=S(.012);col.tube(F.pts(B_),.075,raw=True);o.append(col.mesh(n+'_coll',leather('#6a3f20','#2c1709')));rev(br,F(0,-.93,-.32),(0,-.15,1),[(0,-.02),(.2,.0),(.17,.08),(.13,.2),(.1,.3),(.04,.36),(0,.37)],.012);br.ell(F(0,-.93,-.36),.06,k=0)
    sd=S(.012);sd.ell(F(0,.08,.6),(.34,.42,.13),F.R,k=0);sd.ell(F(0,.46,.76),(.3,.09,.22),F.R,k=.08);sd.ell(F(0,-.3,.72),(.12,.09,.16),F.R,k=.06);o.append(sd.mesh(n+'_sadd',leather('#8a5228','#3a1e0c',1.6)))
    # rocket racks, 3 a side
    rk=S(.011)
    for q in (1,-1):
        for i in range(3):
            d=nrm(V(q*[.1,.42,.25][i],-.62,[.75,.7,1.1][i]));a=V(q*[.72,.98,.7][i],[.32,.4,.72][i],[1.8,1.72,1.9][i]);k='rocket_%s%d'%('l' if q>0 else 'r',i+1);lit=fi and q<0 and i==1;a2=a+(V(-.25,-1.7,.75) if lit else V(0,0,0));o+=tg(rocket(n+k,a2,d,1.15,lit),k)
        for y in (.1,.42): rk.cone(V(q*.5,.45,1.75+y),V(q*1.02,.36,1.68+y),.045,k=0);rk.cone(V(q*.62,.75,1.75+y),V(q*.75,.25,1.75+y),.045,k=0)
    o.append(rk.mesh(n+'_rack',iron()));o.append(br.mesh(n+'_br',hbrass()));tg(o,'body')
    # the knight
    ax=nrm(V(-.35,-.35,1)) if not fi else nrm(V(-.15,-1,.35));hR=V(-.72,-.35,1.0) if not fi else V(-.5,-.72,1.3)
    r,dd=split(soldier)(n+'_kn',dict(pel=(0,.08,.66),che=(0,.0,1.06),hd=(0,-.16,1.48),hr=eul(0),elL=(.62,-.1,.92),haL=(.2,-.52,.88),elR=(-.68,.0,.96) if not fi else (-.7,-.25,1.12),haR=hR,knL=(.56,-.3,.5),knR=(-.56,-.3,.5),ftL=(.74,-.1,.12),ftR=(-.74,-.1,.12)),'grin' if not fi else 'roar',{'L':('grip',(1,0,.0),(0,.3,1),.03),'R':('grip',ax,(-1,.1,0),.033)},'ginger','curl',look=(0,-1,-.05),visor=True,seed=6)
    G=dd['F'];gg=S(.0065);[gg.tor(G(q*.095,-.33,.2),G.R@V(q*.25,-1,.25),.085,.026) for q in (1,-1)];gl=S(.006);[gl.ell(G(q*.095,-.33,.2),(.075,.03,.075),k=0) for q in (1,-1)];gm=NT('goggle');tg(r,'body');r+=tg([gg.mesh(n+'_gog',hbrass()),gl.mesh(n+'_gogl',gm.bsdf(h('#8fd0ff'),.05,coat=1,em=(.2,.5,1),ems=.4))],'head')
    w=S(.008);w.cone(hR-ax*.35,hR+ax*.75,.034,k=0);tip=hR+ax*.8;r+=tg([w.mesh(n+'_lin',wood(2))],'weapon');em=S(.008);em.ell(tip,(.075,.075,.1),k=0);r+=tg([em.mesh(n+'_ember',emit((1,.4,.05),7.))],'weapon')
    r+=tg([flap(n+'_cape',[(x,.3+.03*abs(x),1.28-.12*abs(x)) for x in np.linspace(-.34,.34,7)],(0,1,-.12),1.25,hcloth('#2f74e8',BLUE),50,50,.03,2,.07,.018,5,out=(0,.2,1),curl=-.05,taper=.6)],'cape')
    RN={'body':'rider','leg_l':'rider','leg_r':'rider','head':'rider_head','arm_l':'rider_arm_l','arm_r':'rider_arm_r','weapon':'rider_arm_r','cape':'cape'}
    for x in r: x['part']=RN[x['part']]
    zz=(0,.1,1.56);T2=place(r,zz,0,.84);j=dd['j'];pv.update(rider_head=T2(G(0,.05,-.2)),rider_arm_l=T2(j['shL']),rider_arm_r=T2(j['shR']),rider=T2(j['pel']));o+=r;o+=tg([tubemesh(n+'_rein',[np.array(spl([T2(V(.2,-.52,.88)),V(q*.35,-.62,2.05),hF(q*.45,-.2,-.2)],16)) for q in (1,-1)],[.02]*2,leather('#4a2a14','#1f0f06'),6)],'rider')
    o=flat(o);T=place(o,pos,rt,sc);return o,dict(ember=T(T2(tip)),muzzle=T((0,-.6,2.1)),pivot={k:T(v) for k,v in pv.items()})
def roost(pos=(0,0,0),rt=0.,pose='rest',sc=1.,on_clod=False,runes=True,glow=1.5):
    """owl house on an old tree. parts body, perch (swinging hoop), owlet, flag (windsock), runes, clod. door -Y"""
    n='rst';B=Build(n,8);o=B.o;rg=B.rg;I=np.eye(3);hl=lambda a,z:abs(((a+math.pi/2+math.pi)%6.2832)-math.pi)<.36 and z<1.15
    ringwall(B,(0,0,0),1.28,1.1,0,1.3,.27,.44,.13,hl);pane_door(B,Fr((0,-1.26,0)),.62,1.08,4,True);t=S(.024);t.tube([(0,0,1.0),(.06,0,1.6),(-.1,.05,2.6),(0,.1,3.9)],[1.0,.72,.6,.72],24,k=0)
    for a in np.arange(7)*.9+.2: t.tube([(.55*math.cos(a),.55*math.sin(a),2.0),(.95*math.cos(a),.95*math.sin(a),1.42),(1.25*math.cos(a),1.25*math.sin(a),1.2)],[.2,.17,.06],10,k=.12)
    t.tube([(-.2,-.1,2.3),(-1.0,-.35,2.6),(-1.65,-.45,3.0)],[.36,.26,.24],14,k=.15);t.tube([(.2,0,2.7),(1.1,-.3,3.1),(1.75,-.45,3.75),(2.3,-.5,3.9)],[.32,.22,.17,.09],16,k=.15);t.tube([(1.3,-.35,3.3),(1.65,-.1,4.1),(1.6,0,4.6)],[.13,.09,.03],10,k=.06)
    t.disp(lambda p:ridge(p,(5,5,1.1),4,3)*-.07+fbm(p,3,3,2)*.04,'bark');nn=NT('bark');g=nn.noise(4,6,.7,nn.scl(nn.obj(),(3,3,.7)));o.append(t.mesh(n+'_tree',nn.bsdf(nn.mix(nn.mr(nn.noise(2,5),.55,.7,0,.6),nn.mix(nn.mr(g,.35,.65),h('#4a2e1a'),h('#a07448')),h('#7f9a38')),.85,nn.bump(g,.8,.05))))
    lf=[];
    for c in ((2.3,-.5,4.05),(1.6,0,4.75),(-1.0,.3,2.9),(.9,.6,3.1)): lf+=[(V(c)+rg.normal(size=3)*V(.26,.26,.18),V(.13,.09,.02),eul(*rg.uniform(-70,70,3))) for _ in range(90)]
    lm=NT('leafy');o.append(bricks(n+'_leaf',lf,lm.bsdf(lm.mix(lm.attr('rnd'),h('#4f8a28'),h('#a8c848')),.6),.015,0,(-1,-.4,.4,1)))
    # the bird house
    H=Fr((0,.1,3.85));w=.95;B.bm+=[(H(x,0,0),V(.115,1.35,.06),I) for x in np.linspace(-1.05,1.05,10)];hh=1.45;o.append(solid(n+'_in',[(H(0,.06,hh/2),(w-.06,w-.1,hh/2),I)],darkm()))
    R2=.53;zc=.78
    for x in np.linspace(-w+.095,w-.095,10):
        top=hh+max(0,(1-abs(x)/1.35))*.95;dz=math.sqrt(max(0,R2*R2-x*x))
        for z0,z1 in (((0,zc-dz),(zc+dz,top)) if dz>.05 else ((0,top),)): B.bm.append((H(x,-w,(z0+z1)/2),V(.09,.045,(z1-z0)/2),I))
        B.bm.append((H(x,w,top/2-.06),V(.09,.045,top/2-.06),I))
    for q in (1,-1): B.bm+=[(H(q*w,y,hh/2),V(.045,.09,hh/2),I) for y in np.linspace(-w+.095,w-.095,10)];B.bm+=[beam(H(q*w,-w-.03,0),H(q*w,-w-.03,hh+.1),.16,.16)]
    B.br.tor(H(0,-w-.06,zc),(0,1,0),R2+.02,.07);B.gable(Fr(H(0,0,hh-.12)),1.4,1.4,1.75,.27,.22,.1,.15);B.bm.append(beam(H(0,-w+.1,.1),H(0,-2.35,.1),.17,.17,(0,0,1)));B.bm.append(beam(H(-.5,-2.2,.18),H(.5,-2.2,.18),.12,.12));B.bm.append(beam(H(0,-.8,-.9),H(0,-1.7,.05),.13,.13,(1,0,0)))
    # nest with eggs and an owlet
    N=V(-1.75,-.5,3.12);P=[]
    for i in range(150): a=rg.uniform(0,6.28);r=rg.normal(.62,.08);z=rg.uniform(-.05,.27);k=np.linspace(a,a+rg.uniform(.5,1.1),7);P.append(np.array([N+V((r+rg.normal()*.02)*math.cos(t_),(r+.0)*math.sin(t_),z+.05*math.sin(t_*3+i)) for t_ in k]))
    o.append(tubemesh(n+'_nest',P,[.03]*150,straw(),5));fl=S(.02);fl.ell(N+V(0,0,-.02),(.62,.62,.16),k=0);o.append(fl.mesh(n+'_nfl',straw()));eg=S(.011);[eg.ell(N+V(*c),(.2,.2,.27),eul(*e),k=0) for c,e in (((.28,-.18,.25),(20,15,0)),((.22,.25,.25),(-15,20,0)))];em=NT('egg');o.append(eg.mesh(n+'_eggs',em.bsdf(em.mix(em.mr(em.noise(9,3),.6,.64),h('#f6ecd6'),h('#4a80d8')),.35)))
    ob=S(.012);ob.ell(N+V(-.22,-.05,.32),(.27,.25,.33),k=0);ob=ob.mesh(n+'_olb',plumm());ol=[ob,cover(n+'_olf',ob,260,(0,.2,-1),.14,.1,.1,11,tilt=.35)]+owlhead(n+'ol',Fr(N+V(-.22,-.12,.78),rot('z',12),.56),False,260,True);tg(ol,'x');[x.__setitem__('part','owlet') for x in ol];o+=ol
    # swinging hoop
    hp=V(2.0,-.5,3.72);hc=hp-V(0,0,1.35);q_=S(.011);q_.tor(hc,(0,1,0),.5,.05);pc=[q_.mesh(n+'_hoop',hbrass()),rope(n+'_hrp',[np.array([hp,hc+V(0,0,.5)])],.03,ropem())];w_=S(.011);w_.cone(hc+V(-.42,0,-.28),hc+V(.42,0,-.28),.06,k=0);pc.append(w_.mesh(n+'_hbar',wood(0)));o+=tg(pc,'perch')
    # windsock and ladder
    mp=H(0,1.1,2.4);B.bm.append(beam(H(0,1.1,1.0),mp+V(0,0,.95),.09,.09));sk=[]
    for i in range(5):
        a,b=i/5,(i+1)/5;f=lambda t:mp+V(.1+1.35*t,0,.82-.28*t*t);sk.append(tubemesh(n+'_sock%d'%i,[np.array([f(a+(b-a)*u) for u in np.linspace(0,1,5)])],[np.linspace(.25-.13*a,.25-.13*b,5)],hcloth() if i%2==0 else shirt(),18))
    for x in sk: m=x.modifiers.new('s','SOLIDIFY');m.thickness=.02
    rg_=S(.01);rg_.tor(mp+V(.1,0,.82),(1,0,0),.25,.03);rg_.cone(mp+V(0,0,.82),mp+V(.1,0,.82),.03,k=0);sk.append(rg_.mesh(n+'_sockr',hbrass()));o+=tg(sk,'flag')
    for q in (1,-1): B.bm.append(beam((.75+q*.2,-1.45,0),(.55+q*.2,-.98,3.85),.08,.08))
    for i in range(12): z=.25+i*.3;f=z/3.85;B.bm.append(beam((.75-.2*f-.22,-1.45+.47*f,z),(.75-.2*f+.22,-1.45+.47*f,z),.055,.055))
    B.lantern((-.62,-1.45,1.35));base(o,n,1.7,1.6,on_clod,runes,lambda p:np.hypot(p[:,0],p[:,1])<1.35);B.done(glow);return fin(o,pos,rt,sc,dict(door=V(0,-1.8,0),perch=hp,land=H(0,-2.2,.3),flag=mp+V(0,0,.82)))
def smithy(pos=(0,0,0),rt=0.,pose='rest',sc=1.,on_clod=False,runes=True,glow=1.5):
    """fat brick furnace, open shed and a trip hammer. parts body, hammer (turns about Y at info hammer), runes, clod. fire mouth -Y"""
    n='smi';B=Build(n,14);o=B.o;rg=B.rg;I=np.eye(3);K=Build(n+'k',3);kc=V(-1.25,.55,0);hl=lambda a,z:abs(((a+math.pi/2+math.pi)%6.2832)-math.pi)<.46 and z<1.2
    Z=[(1.5,0),(1.55,1.1),(1.25,2.2),(.8,3.2),(.62,4.1),(.74,4.6)]
    for (r0,z0),(r1,z1) in zip(Z,Z[1:]): ringwall(K,kc,r0,r1,z0,z1,.22,.42,.13,hl if z0<1.2 else None)
    o.append(bricks(n+'_kiln',K.st,blockm('#c4703e','#8a3f26','#d8935a',.05),.04,.014,seed=5));co=S(.03);co.cone(kc+V(0,0,1.25),kc+V(0,0,3.4),1.2,.6,k=0);co.op('s',f_box(kc+V(0,-1.2,.6),(.75,.9,.8),None,.1),.05,sig='mouth');o.append(co.mesh(n+'_core',darkm()));hot=NT('coals');fv=hot.vor(9);o.append(solid(n+'_coal',[(kc+V(0,-.45,.55),V(.95,.06,.75),I),(kc+V(0,-.95,.12),V(.6,.5,.1),I),(kc+V(0,0,4.35),V(.42,.42,.05),I)],hot.bsdf((.1,.02,0),.9,em=hot.mix(hot.mr(fv.outputs[0],.1,.6),(1,.45,.03),(1,.06,.0)),ems=2.2)))
    for z,r in ((1.35,1.57),(2.75,1.06),(4.1,.74)): B.ir.tor(kc+V(0,0,z),(0,0,1),r+.05,.05,sq=1.)
    for i in range(9): a=math.pi*(i+.5)/9;B.st.append((kc+V(.8*math.cos(a),-1.55,.62+.72*math.sin(a)),V(.14,.22,.14),rot('y',-math.degrees(a))))
    for q in (1,-1): [B.st.append((kc+V(q*.82,-1.55,.12+.25*k),V(.17,.22,.12),I)) for k in range(3)]
    # shed
    H=Fr((1.45,.95,0));[B.bm.append(beam(H(x,y,0),H(x,y,2.05),.2,.2)) for x in (-1.05,1.15) for y in (-.95,.85)];B.bm+=[beam(H(-1.3,y,2.05),H(1.35,y,2.05),.18,.18) for y in (-.95,.85)];B.wall(Fr(H(0,.85,0),rot('z',180)),-1.2,1.1,0,1.0,.27,.46,.12);B.gable(Fr(H(0.05,-.05,2.05),rot('z',90)),1.4,1.45,1.15,.29,.22,.1,.14)
    [B.bm.append(beam(H(x,-.95,1.5),H(x+q*.45,-.95,2.0),.11,.11)) for x,q in ((-1.05,1),(1.15,-1))]
    for i,(x,L) in enumerate(((-.55,1.),(-.05,1.2),(.45,1.))): o+=tg(flat(sword(n+'_sr%d'%i,H(x,.62,1.62),(0,.05,-1),(1,0,0),L,1.6)),'body')
    B.bm.append(beam(H(-.9,.7,1.75),H(.9,.7,1.75),.1,.1));o+=tg(flat(shield(n+'_shl',H(1.32,.1,1.15),np.stack([V(0,1,0),V(0,0,1),V(1,0,0)],1),False,1)),'body')
    # anvil and trip hammer in the yard
    an=V(.55,-1.45,0);st=S(.018);st.cyl(an,an+V(0,0,.5),.5,.04);st.disp(lambda p:fbm(p,(8,8,1),3,2)*.02,'stm');o.append(st.mesh(n+'_stump',wood(2)));av=S(.015);A=lambda x,y,z:an+V(x,y,z);av.box(A(0,0,.6),(.3,.26,.1),rd=.04);av.box(A(0,0,.78),(.17,.17,.15),rd=.04,k=.08);av.box(A(.05,0,1.0),(.48,.24,.12),rd=.03,k=.05);av.cone(A(-.4,0,1.02),A(-.95,0,1.08),.2,.03,k=.05);av.disp(lambda p:fbm(p,5,3,2)*.012,'anv');o.append(av.mesh(n+'_anvil',steel('#6a717c',.2)))
    ht=NT('hotblade');o.append(solid(n+'_hot',[(A(.05,-.12,1.15),V(.085,.55,.025),I)],ht.bsdf((.3,.05,0),.6,em=(1,.22,.01),ems=3.)));pv=V(2.45,-1.45,1.35);[B.bm.append(beam(pv+V(0,q*.33,-1.35),pv+V(0,q*.33,.35),.2,.2)) for q in (1,-1)];B.bm.append(beam(pv+V(0,-.5,.35),pv+V(0,.5,.35),.17,.17,(1,0,0)));B.bm+=[beam(pv+V(.75,q*.33,-1.3),pv+V(0,q*.33,-.2),.13,.13) for q in (1,-1)]
    T=Build(n+'h',5);R=rot('y',14);q=lambda x,y,z:pv+R@V(x,y,z);T.bm.append(beam(q(.75,0,0),q(-1.95,0,0),.22,.24,(0,0,1)));T.ir.cyl(q(0,-.42,0),q(0,.42,0),.08,.02);hd=S(.014);hd.box(q(-1.88,0,-.08),(.27,.3,.38),R,rd=.05);hd.disp(lambda p:fbm(p,5,3,2)*.012,'thm');hd.mask('paint',lambda P,c=q(-1.88,0,.02).astype(f32),u=R[:,2].astype(f32):-((P-c)@u),.006);hd.sig.append('thp');T.o.append(hd.mesh(n+'_hh',steel()));T.br.tube([q(-1.88+.29*x,.32*y,.02) for x,y in ((-1,-1),(1,-1),(1,1),(-1,1),(-1,-1))],.025,4,raw=True);[T.ir.box(q(x,0,0),(.03,.14,.145),R,rd=.01) for x in (-1.3,-.7,.5)];o+=tg(T.done(),'hammer')
    bk=S(.013);bc=V(-.45,-2.05,0);bk.cone(bc,bc+V(0,0,.5),.27,.33,k=0) if 0 else bk.cyl(bc,bc+V(0,0,.55),.33,.03);bk.op('s',f_cyl(bc+V(0,0,.45),bc+V(0,0,.9),.27),.01,sig='bkt');o.append(bk.mesh(n+'_tub',wood(2)));[B.ir.tor(bc+V(0,0,z),(0,0,1),.335,.022) for z in (.12,.42)];wt=NT('wat');wa=S(.02);wa.cyl(bc+V(0,0,.3),bc+V(0,0,.47),.28,.01);o.append(wa.mesh(n+'_water',wt.bsdf(h('#4a90c8'),.05,coat=1)))
    o+=flag(n,(2.75,1.75,2.0),1.9,1.0,15,.42);base(o,n,3.05,2.35,on_clod,runes,lambda p:(np.hypot(p[:,0]+1.25,p[:,1]-.55)<1.6)|((p[:,0]>.1)&(p[:,1]>-.1)));B.done(glow);return fin(o,pos,rt,sc,dict(fire=kc+V(0,-1.75,.75),smoke=kc+V(0,0,4.8),hammer=pv,spark=A(0,0,1.2),door=kc+V(0,-2,0)))
def siege_yard(pos=(0,0,0),rt=0.,pose='rest',sc=1.,on_clod=False,runes=True,glow=1.5):
    """open yard, crane and a half built wagon. parts body, crane (turns about Z at info crane), load (hangs from crane), wheel (tread wheel, about X), flag, runes, clod. open side -Y"""
    n='yrd';B=Build(n,15);o=B.o;rg=B.rg;I=np.eye(3);fl=[]
    for i in range(24): x=-2.9+i*.252;fl.append((V(x,-.25,.06),V(.118,(2.15 if abs(x)<2.2 else 1.85 if abs(x)<2.6 else 1.6)+rg.normal()*.05,.06),rot('z',rg.normal()*.6)))
    B.bm+=fl
    H=Fr((-.55,1.35,0));[B.bm.append(beam(H(x,y,0),H(x,y,1.9),.2,.2)) for x in (-2.1,0,2.1) for y in (-.7,)];B.wall(Fr(H(0,.75,0),rot('z',180)),-2.2,2.2,0,1.9,.28,.5,.12);[B.wall(Fr(H(q*2.15,0,0),rot('z',q*90)),-.75,.75,0,1.9,.28,.5,.12) for q in (1,-1)];o.append(solid(n+'_in',[(H(0,.55,.95),(2.1,.04,.95),I)],darkm()));B.bm.append(beam(H(-2.3,-.7,1.9),H(2.3,-.7,1.9),.2,.2))
    for i in range(3): B.gable(Fr(H(-1.47+1.47*i,0,1.9),I),.84,1.15,1.05,.27,.21,.06,.13)
    for i in range(3): G=H(-1.47+1.47*i,-.72,1.95);o.append(mkmesh(n+'_g%d'%i,[G+V(-.78,0,0),G+V(.78,0,0),G+V(0,0,.95)],[(0,1,2)],plaster(),smooth=False));B.br.tor(G+V(0,-.03,.35),(0,1,0),.17,.035);B.pn.append((G+V(0,-.0,.35),V(.12,.02,.12),rot('y',45)))
    # crane
    c=V(2.05,-.15,0);[B.bm.append(beam(c+V(a,b,.0),c+V(a*.35,b*.35,2.0),.18,.18,(b,-a,0))) for a,b in ((.8,.8),(-.8,.8),(.8,-.8),(-.8,-.8))];B.ir.tor(c+V(0,0,2.05),(0,0,1),.36,.07);B.bm+=[beam(c+V(-.62,q*.62,.65),c+V(.62,q*.62,.65),.13,.13,(0,0,1)) for q in (1,-1)]
    C=Build(n+'c',4);an=math.radians(205);dr=V(math.cos(an),math.sin(an),0);sd=np.cross(V(0,0,1),dr);C.bm.append(beam(c+V(0,0,1.9),c+V(0,0,5.0),.3,.3,dr));e=c+dr*2.9+V(0,0,5.0);C.bm.append(beam(c+V(0,0,2.9)+dr*.1,e+dr*.15+V(0,0,.05),.24,.24,sd));C.bm.append(beam(c+V(0,0,4.75)+dr*.0,c+dr*1.7+V(0,0,4.15),.15,.15,sd));C.bm.append(beam(c+V(0,0,4.0),c-dr*1.25+V(0,0,3.5),.2,.2,sd));cw=S(.018);cw.box(c-dr*1.25+V(0,0,3.2),(.33,.33,.36),frame_to(V(0,0,1),dr),rd=.07);cw.disp(lambda p:fbm(p,4,4,2)*.03,'cwt');C.o.append(cw.mesh(n+'_cwt',blockm(moss=.1)));C.ir.cone(c-dr*1.25+V(0,0,3.75),c-dr*1.25+V(0,0,3.45),.05)
    C.br.cyl(e-sd*.16,e+sd*.16,.2,.03);C.br.ell(c+V(0,0,5.12),(.2,.2,.24),k=0);lp=e-V(0,0,.0)+dr*.2;C.o.append(rope(n+'_cr',[np.array([c+V(0,0,5.0),e+V(0,0,.2)]),np.array([lp,lp-V(0,0,1.05)])],.035,ropem()));C.sh+=[(c+V(0,0,4.95)-dr*.0+V(0,0,-.0),V(.3,.3,.04),frame_to(V(0,0,1),dr))];o+=tg(C.done(),'crane')
    L=lp-V(0,0,1.95);lo=ramhead(n+'ld',Fr(L,rot('z',20),.85));k_=S(.011);k_.tor(L+V(0,.0,.72),(1,0,0),.17,.045);k_.tube([L+V(0,0,.9),L+V(0,0,.85),L+V(.0,.12,.74)],.04,8);lo.append(k_.mesh(n+'_hook',iron()));lo.append(rope(n+'_sl',[np.array([L+V(q*.45,.1,.35),L+V(0,0,.75)]) for q in (1,-1)],.03,ropem()));o+=tg(lo,'load')
    # tread wheel
    tc=c+V(0,0,1.05);W=[S(.014),S(.013),S(.012)]
    for q in (1,-1): W[0].tor(tc+V(q*.24,0,0),(1,0,0),.78,.06);[W[0].cone(tc+V(q*.24,0,0),tc+V(q*.24,.76*math.cos(a),.76*math.sin(a)),.04,k=0) for a in np.arange(8)*.785]
    [W[0].box(tc+V(0,.74*math.cos(a),.74*math.sin(a)),(.25,.07,.02),rot('x',math.degrees(a)+90),rd=.008) for a in np.arange(20)*.314];W[1].cyl(tc-V(.42,0,0),tc+V(.42,0,0),.07,.01);W[2].ell(tc+V(.42,0,0),.1,k=0);W[2].ell(tc-V(.42,0,0),.1,k=0);tw=[W[0].mesh(n+'_tw',wood(1)),W[1].mesh(n+'_twi',iron()),W[2].mesh(n+'_twb',hbrass())];o+=tg(tw,'wheel')
    # half built wagon
    wc=V(-1.0,-1.15,0);[B.bm.append(beam(wc+V(q*.55,-.9,.75),wc+V(q*.55,1.0,.8),.17,.22,(q,0,0))) for q in (1,-1)];[B.bm.append(beam(wc+V(-.75,y,.82),wc+V(.75,y,.82),.16,.13,(0,0,1))) for y in (-.75,-.1,.4,.85)];w_=S(.0125);i_=S(.0125);b_=S(.0105);wheel(w_,i_,b_,tuple(wc+V(.92,.6,.62)),.6,1,8);wheel(w_,i_,b_,tuple(wc+V(-.92,.6,.62)),.6,-1,8);wheel(w_,i_,b_,tuple(wc+V(-.92,-.6,.62)),.6,-1,8);w_.disp(lambda p:fbm(p,(7,7,7),4,3)*.014,'wh');o+=[w_.mesh(n+'_ww',wood(2,'#8a5830','#472812')),i_.mesh(n+'_wi',iron('#57504a',.35)),b_.mesh(n+'_wb',hbrass())];B.st.append((wc+V(.8,-.65,.3),V(.22,.22,.18),I));B.st.append((wc+V(.8,-.65,.6),V(.18,.2,.13),rot('z',15)))
    w2=[S(.0125),S(.0125),S(.0105)];wheel(*w2,(0,0,0),.6,1,8);q=[w2[0].mesh(n+'_sw',wood(2,'#8a5830','#472812')),w2[1].mesh(n+'_si',iron('#57504a',.35)),w2[2].mesh(n+'_sb',hbrass())];place(q,(1.0,-1.95,.2),eul(0,-82,20));o+=q
    lg=S(.018);[lg.cyl((-2.75+x,-1.9,z),(-2.75+x,-.5,z),.16,.02) for x,z in ((0,.28),(.33,.28),(.165,.56))];lg.disp(lambda p:fbm(p,(8,1.5,8),4,3)*.03,'lgs');o.append(lg.mesh(n+'_logs',wood(1,'#8a5c38','#4a2c18')));o+=flag(n,(-2.75,1.35,1.9),2.3,1.1,165,.45);B.lantern((-1.6,.45,1.35));B.lantern((.4,.45,1.35))
    base(o,n,3.5,2.8,on_clod,runes,lambda p:(np.abs(p[:,0])<3)&(np.abs(p[:,1]+.1)<2.2));B.done(glow);return fin(o,pos,rt,sc,dict(crane=c+V(0,0,2.05),load=lp,wheel=tc,door=V(0,-2.6,0),flag=V(-2.75,1.35,4.2)))
def beacon(pos=(0,0,0),rt=0.,pose='rest',sc=1.,on_clod=False,runes=True,glow=1.5):
    """slender tower with an outer stair, a great fire bowl and a turning brass mirror. parts body, mirror (turns about Z at 0,0), flame, runes, clod. door -Y"""
    n='bcn';B=Build(n,16);o=B.o;rg=B.rg;hl=lambda a,z:abs(((a+math.pi/2+math.pi)%6.2832)-math.pi)<.42 and z<1.2
    ringwall(B,(0,0,0),1.25,.92,0,1.5,.27,.42,.13,hl);ringwall(B,(0,0,0),.88,.62,1.5,4.0,.26,.38,.11);co=S(.03);co.cone((0,0,.95),(0,0,3.6),.9,.52,k=0);o.append(co.mesh(n+'_core',darkm()));pane_door(B,Fr((0,-1.22,0)),.6,1.08,4,True)
    for i in range(27):   # winding stair
        a=-1.0+i*.42;z=1.4+i*.092;r=.88-.26*(z-1.5)/2.5+.27;B.st.append((V(r*math.cos(a),r*math.sin(a),z),V(.32,.2,.07),rot('z',math.degrees(a))));B.bm.append(beam((1.*(r+.25)*math.cos(a),(r+.25)*math.sin(a),z),((r+.25)*math.cos(a),(r+.25)*math.sin(a),z+.42),.05,.05)) if i%2==0 else 0
    B.ir.tube([((1.13-.26*(1.4+t*.092-1.5)/2.5+.27)*math.cos(-1.+t*.42),(1.13-.26*(1.4+t*.092-1.5)/2.5+.27)*math.sin(-1.+t*.42),1.84+t*.092) for t in np.linspace(0,26,90)],.025,raw=True)
    for r,z,k in ((.78,4.05,12),(.98,4.24,14)): B.st+=[(V(r*math.cos(a),r*math.sin(a),z),V(6.283*r/k/2*.96,.26,.1),rot('z',math.degrees(a)+90)) for a in np.arange(k)*6.2832/k]
    dk=S(.02);dk.cyl((0,0,4.2),(0,0,4.38),1.0,.03);o.append(dk.mesh(n+'_dk',blockm()));bw=S(.013);rev(bw,(0,0,4.4),(0,0,1),[(0,.0),(.3,.0),(.22,.18),(.5,.32),(.86,.62),(.98,.86),(.9,.9),(.8,.7),(.45,.45),(0,.4)],.02);bw.tor((0,0,5.27),(0,0,1),.95,.06);[bw.ell((.88*math.cos(a),.88*math.sin(a),5.04),.06,k=0) for a in np.arange(12)*.5236];bw.disp(lambda p:fbm(p,6,3,3)*.012,'bwl');o.append(bw.mesh(n+'_bowl',hbrass()))
    f=S(.022);rf=np.random.default_rng(7)
    for i in range(11): a=i*2.4;r=.62*math.sqrt(i/11);x,y=r*math.cos(a),r*math.sin(a);H_=1.85-1.2*r+rf.uniform(-.3,.3);f.tube([(x,y,5.05),(x*1.1+.08*math.sin(i),y*1.1,5.05+H_*.4),(x*.75-.08*math.sin(i),y*.75,5.05+H_*.75),(x*.6+.1*math.sin(i*2),y*.6,5.05+H_)],[.2,.21,.11,.01],14,k=.012)
    fm=NT('flame');z_=fm.new('ShaderNodeSeparateXYZ');fm.put(z_.inputs[0],fm.obj());lw=fm.new('ShaderNodeLayerWeight');gg=fm.ma('ADD',fm.mr(z_.outputs[2],5.0,6.7,0,.75),fm.ma('MULTIPLY',lw.outputs['Facing'],.45));o+=tg([f.mesh(n+'_flame',fm.bsdf((.1,.02,0),.9,em=fm.ramp(gg,[(0,(1,.6,.08)),(.35,(1,.3,.01)),(.75,(1,.08,.0)),(1,(.7,.02,0))]),ems=1.7))],'flame')
    # mirror on a ring rail
    B.ir.tor((0,0,4.42),(0,0,1),1.12,.05);m=S(.013);c=V(0,1.32,5.75);ax=nrm(V(0,-1,-.1));m.ell(c,(1.05,.3,1.05),rot('x',-5),k=0);m.ell(c+ax*.28,(1.0,.36,1.0),rot('x',-5),k=.01,m='s');m.op('i',(lambda c,u:lambda P:(P-c)@u)(c.astype(f32)+ax.astype(f32)*.05,ax.astype(f32)),.01,sig='mir');mm=NT('mirror');mi=[m.mesh(n+'_mir',mm.bsdf(mm.mix(mm.noise(3,4),h('#ffd070'),h('#e8a030')),.13,mm.bump(mm.noise(5,3),.15,.03),metal=1))];q_=S(.012);q_.tor(c+ax*.05,ax,1.03,.075);[q_.ell(c+rot('x',-5)@V(1.12*math.cos(a),-.02,1.12*math.sin(a)),(.1,.07,.1),k=0) for a in np.arange(8)*.785];mi.append(q_.mesh(n+'_mrim',steel('#a3a9b2')));p_=S(.013);[p_.tube([(q*.35,1.12,4.45),(q*.7,1.5,5.0),(q*1.08,1.38,5.72)],[.08,.07,.06],14) for q in (1,-1)];[p_.cyl((q*.35-.07,1.12,4.42),(q*.35+.07,1.12,4.42),.12,.02) for q in (1,-1)];mi.append(p_.mesh(n+'_marm',iron()));o+=tg(mi,'mirror')
    B.banner((0,-1.28,4.2),(.62,0,0),1.25,1);[B.lantern((s*.6,-1.45,1.3)) for s in (1,-1)];lw_=[(V(.3*math.cos(a)*1.6,.3*math.sin(a)*1.6,5.1),V(.08,.4,.08),rot('z',math.degrees(a)+90)) for a in np.arange(6)*1.047];o.append(bricks(n+'_wood',lw_,beamm()))
    base(o,n,1.6,1.6,on_clod,runes,lambda p:np.hypot(p[:,0],p[:,1])<1.35);B.done(glow);return fin(o,pos,rt,sc,dict(door=V(0,-1.7,0),fire=V(0,0,5.8)))
UNITS=dict(villager=villager,footman=ftm,crossbow=crossbow,friar=friar,wagon=wagon,owl=owl)
BUILDINGS=dict(keep=keep,cottage=cottage,barracks=barracks,siege_yard=siege_yard,roost=roost,smithy=smithy,beacon=beacon,watchtower=watchtower,catapult=catapult)
ASSETS={**UNITS,**BUILDINGS}
