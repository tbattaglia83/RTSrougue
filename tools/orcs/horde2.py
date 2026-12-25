from horde import *
"""second half of the horde: vulture, loot_pile, hex_totem, drum and the three chests. Same rules as horde.py"""
def rigid(o,piv,R): piv=V(piv);return group(o,piv-R@piv,R)
def pick_(o,*parts_): return [x for x in o if x.name.split('.')[1] in parts_]
def rename_(o,new,main,mp):
    """'<old>.<part>.<x>' -> '<new>.<mp[part] or main>.<x>'"""
    for x in o: a=x.name.split('.');x.name=f"{new}.{mp.get(a[1],main)}.{a[1]}_{'.'.join(a[2:])}"
    return o
@memo
def featherm(a,b,tip,t0=.62):
    n=NT('feather');t=n.attr('t');u=n.attr('u');r=n.attr('rnd');g=n.noise(1.,5,.7,n.scl(n.obj(),(30,30,30)));c=n.mix(n.mr(r,.2,.8),h(a),h(b));c=n.mix(n.mr(n.ma('ADD',t,n.ma('MULTIPLY',g,.16)),t0+.05,t0+.13),c,h(tip));c=n.mix(n.mr(u,.1,.02,0,.6),c,h('#c0a880'));c=n.mix(n.mr(g,.55,.75,0,.5),c,h('#1c120c'));c=n.mix(n.mr(t,.25,0.),c,h('#1c120c'))
    return n.bsdf(c,.6,n.bump(n.ma('ADD',g,n.mr(u,.16,.0)),.5,.02),spec=.3,sheen=.2)
def feathers(name,F,mat,seed=0,th=.014):
    """many flat feathers in one mesh; F = (root, direction, up side, length, width, bend)"""
    n,m=10,7;t=np.linspace(0,1,n);s=np.linspace(-1,1,m);T,Z=np.meshgrid(t,s,indexing='ij');pr=np.interp(t,[0,.12,.45,.8,.94,1],[.3,.6,1,.92,.55,.06])[:,None];rg=np.random.default_rng(seed);VS=[];QS=[];TT=[];U=[];RN=[];i,j=np.meshgrid(np.arange(n-1),np.arange(m-1),indexing='ij');q=np.stack([i*m+j,(i+1)*m+j,(i+1)*m+j+1,i*m+j+1],-1).reshape(-1,4)
    for k,(p,d,u,L,W,bd) in enumerate(F):
        d=nrm(d);u=nrm(V(u)-d*np.dot(V(u),d));x=np.cross(u,d);cut=1-.35*(np.abs(np.sin(T*11+rg.random()*6))>.97)*(np.abs(Z)>.6);w=W*pr*Z*cut
        P=V(p)+d*(L*T)[...,None]+x*w[...,None]+u*(bd*L*T**2-.3*W*Z**2*pr)[...,None]+x*(.06*L*T**2*rg.normal())[...,None];VS.append(P.reshape(-1,3));QS.append(q+k*n*m);TT.append(T.ravel());U.append(np.abs(Z).ravel());RN.append(np.full(n*m,rg.random()))
    o=mkmesh(name,np.vstack(VS),np.vstack(QS),mat,{'t':np.concatenate(TT),'u':np.concatenate(U),'rnd':np.concatenate(RN)});md=o.modifiers.new('s','SOLIDIFY');md.thickness=th;return o
# ------------------------------------------------------------------ vulture
def vulture(pos=(0,0,0),rt=0.,pose='rest',sc=1.):
    """rest = gliding, act = diving at the enemy, wings high. Flying height is up to the game; the jar hangs to z=0.1"""
    n='vulture';act=pose!='rest';Zb=1.45;b=S(.014);nl=S(.009);o=[];rg=np.random.default_rng(4);b.tag='torso'
    b.ell((0,.15,Zb),(.5,.82,.44),k=.1);b.ell((0,-.35,Zb+.1),(.5,.45,.44),k=.2);b.cone((0,.7,Zb+.05),(0,1.1,Zb+.12),.3,.14,k=.2);b.ell((0,-.62,Zb+.18),(.36,.3,.33),k=.15)
    b.tag='neck';b.tube([(0,-.7,Zb+.2),(0,-1.08,Zb+.12),(0,-1.36,Zb+.3),(0,-1.5,Zb+.55)],[.24,.19,.17,.19],18,k=.08)
    H=Fr((0,-1.62,Zb+.68),eul(8),1.3);b.tag='head';E=lambda c,r,k=.04,m='u':b.ell(H(*c),V(r)*H.s,H.R,k=k,m=m);T=lambda P,r,k=.03,m='u',q=None:(q or b).tube(H.pts(P),np.array(r)*H.s,14,k=k,m=m)
    E((0,.03,.03),(.22,.26,.21));E((0,-.12,-.05),(.18,.17,.15))
    for s in (1,-1):
        E((s*.11,-.15,.09),(.085,.06,.085),.02,'s');T([(s*.01,-.24,.13),(s*.1,-.25,.21),(s*.21,-.1,.2)],[.04,.05,.03]);T([(s*.03,-.22,.02),(s*.11,-.23,.0),(s*.2,-.12,.03)],[.025,.03,.02])
        for i in range(4): b.dent([H(s*.1,.12+.02*i,.2-.11*i),H(s*.21,.06,.12-.12*i),H(s*.17,-.02,.02-.12*i)],.014,.016)
    for i in range(5): z=.2+i*.09;b.dent([V(-.2,-1.0-.09*i,Zb+z),V(0,-1.24-.08*i,Zb+z-.12),V(.2,-1.0-.09*i,Zb+z)],.02,.025)
    b.tube([H(0,.0,.2),H(.03,.05,.3),H(.0,.14,.34)],[.05,.05,.012],8,k=.03)
    b.mtube('warm',[H(0,-.05,0),H(0,.2,.1)],.3,.1);b.mtube('warm',[(0,-1.36,Zb+.3)],.18,.1)
    bk=S(.009);bk.tag='head';T([(0,-.18,.02),(0,-.4,.09),(0,-.64,.04),(0,-.74,-.16)],[.13,.125,.095,.018],q=bk);[bk.ell(H(s*.09,-.36,.13),V(.03,.05,.02)*H.s,H.R,k=.01,m='s') for s in (1,-1)]
    jr=-9 if not act else -34;b.tag=bk.tag='jaw';JR=H.R@rot('x',-jr);J0=H(0,-.12,-.09);A=lambda y,z:J0+JR@V(0,y,z)*H.s;b.ell(A(-.02,-.02),V(.13,.14,.07)*H.s,JR,k=.03);bk.tube([A(-.02,0),A(-.25,-.01),A(-.42,.03)],np.array([.085,.075,.02])*H.s,10);b.tube([A(-.02,-.05),A(-.03,-.17),A(.0,-.27)],[.06,.06,.05],8,k=.03);b.mtube('warm',[A(0,-.2)],.12,.05)
    # legs with jar
    c=V(0,.12,.5)
    for s in (1,-1):
        b.tag=nl.tag='leg_'+('l' if s>0 else 'r');b.cone((s*.24,.3,Zb-.2),(s*.33,.22,Zb-.52),.2,.1,k=.08);b.cone((s*.33,.22,Zb-.52),(s*.27,.12,.78),.062,.055,k=.03);b.ell((s*.27,.12,.76),.085,k=.03)
        for i,a in enumerate((-.7,0,.7,3.14)): d=V(-s*.55,-math.cos(a),0);p=V(s*.27,.12,.75);q=[p,p+V(s*.05,-.2*math.cos(a)+.0,.0)+V(0,.1*math.sin(a),0)*0+V(0,0,-.02),V(s*.24,.12-.2*math.cos(a)+(.05*math.sin(a)),.52)];b.tube(q,[.055,.05,.036],8,k=.02);nl.tube([q[-1],q[-1]+V(-s*.03,-.02*math.cos(a),-.1),q[-1]+V(-s*.1,.02*math.cos(a),-.17)],[.036,.028,.006],8)
    b.disp(lambda p:fbm(p,7,3,3)*.012+ridge(p,14,2,5)*.004,'v');bald=skin('#d8826a','#b04a3c','#7a2c2a','#ead9b0','#c22a1a');o+=parts(b,n,bald,gap=.05)+parts(nl,n,bone('#4a3a2c','#120b07'),True,'claw');bk.disp(lambda p:fbm(p,9,3,2)*.007,'b');o+=parts(bk,n,skin('#e8a52a','#c8741c','#6a3410','#2a160c','#c8401a'),True,'beak')
    for i,s in enumerate((1,-1)): o.append(eyeball(f'{n}.head.eye{i}',H(s*.105,-.135,.095),.078*H.s,H.R@nrm(V(s*.25,-1,-.12)),eye('#ffe23a',.9)))
    bo=[x for x in o if x.name==n+'.torso.body'][0];P,N=scatter(bo,900,2,lambda p:(p[:,1]>-.75)*1.);dv=V(0,1,-.12);dk=featherm('#4a2c1c','#2c1a14','#7a4a2c',.8)
    o.append(feathers(n+'.torso.coat',[(p-m*.01,dv-m*np.dot(dv,m)+m*.22,m,rg.uniform(.24,.36),.085,-.12) for p,m in zip(P,N)],dk,1))
    for s in (1,-1):
        k='l' if s>0 else 'r';F=[]
        for i in range(60): a=rg.random()*6.283;u=rg.random();x=V(s*(.24+.09*u),.3-.08*u,Zb-.2-.32*u);m=V(math.cos(a),math.sin(a),0);F.append((x+m*(.17-.08*u),V(0,.12,-1)+m*.35,m,.26,.07,-.1))
        o.append(feathers(f'{n}.leg_{k}.trousers',F,dk,3))
    q=[];
    for i in range(3400): a=rg.random()*6.283;q.append(V(.3*math.cos(a),-.72-.06*rg.random(),Zb+.2+.28*math.sin(a)))
    q=np.array(q);d=q-V(0,-.72,Zb+.2);d/=np.linalg.norm(d,axis=1)[:,None];o.append(hair(n+'.torso.ruff',q,d+V(0,-.75,.15),rg.uniform(.22,.36,len(q)),.0065,fur('#8a7a60','#f2e8d0','#d8c8a4'),7,(0,.35,-.5),.08,34,.8,5))
    r=np.array([H(rg.normal()*.06,.1+rg.normal()*.08,.215) for _ in range(160)]);o.append(hair(n+'.head.tuft',r,V(0,.3,1)+rg.normal(size=(160,3))*.3,.3,.007,fur('#2a1a14','#c42a14','#6a1a10'),7,(0,.4,-.3),.1,20,.7,3))
    # wings: built spread flat, then raised as solid pieces
    pr_=featherm('#3a241a','#22140f','#a8170a',.66);cv=featherm('#6a4028','#4a2a1a','#8a5a34',.8);ls=featherm('#a8794c','#8a5a34','#d8b888',.75)
    for s in (1,-1):
        k='l' if s>0 else 'r';A=spl([(s*.36,-.2,Zb+.2),(s*1.1,-.62,Zb+.32),(s*1.95,-.36,Zb+.3),(s*2.55,.02,Zb+.24)],101);W={'wing_'+k:([],[],[]),'wingtip_'+k:([],[],[])}
        def add(l,u,an,L,w_,z,bd=.06): a=math.radians(an);W[('wing_' if u<.63 else 'wingtip_')+k][l].append((A[int(u*100)]+V(0,.03,z),V(s*math.cos(a),math.sin(a),-.04),V(0,-.05,1),L,w_,bd))
        for u in np.linspace(.03,.6,12): add(0,u,96-26*u/.6,1.0+.22*u,.15,0)
        for i,u in enumerate(np.linspace(.65,1,9)): add(0,u,60-7.2*i,1.25+.35*math.sin(i/8*2.6),.135,-.004*i,.12)
        for l,(L,w_,z,c_) in enumerate(((.62,.13,.05,19),(.42,.11,.085,23))): [add(1,u,(94-30*u/.6 if u<.63 else 60-7.2*(u-.65)/.35*8),L*rg.uniform(.92,1.08),w_,z) for u in np.linspace(.02,1,c_)]
        for u in np.linspace(.02,.98,26): add(2,u,75-55*u,.26,.08,.11,-.25)
        for u in np.linspace(.02,1,18): add(1,u,(94-30*u/.6 if u<.63 else 60-7.2*(u-.65)/.35*8),.6,.12,-.05,-.04)
        bw=S(.014);bw.tag='wing_'+k;bw.tube(A[:64],np.linspace(.115,.075,64),raw=True);bw.tag='wingtip_'+k;bw.tube(A[60:],np.linspace(.075,.035,41),raw=True);w=parts(bw,n,skin('#6a4028','#4a2a1a','#2c1a14'),gap=.04)
        for pn,L in W.items(): w+=[feathers(f'{n}.{pn}.{nm}',l,mt,7+i) for i,(nm,l,mt) in enumerate(zip(('quills','coverts','edge'),L,(pr_,cv,ls))) if l]
        rigid(pick_(w,'wingtip_'+k),A[62],rot('y',-s*(8 if not act else 26))@rot('z',0 if not act else s*14));rigid(w,A[0],rot('z',0 if not act else s*10)@rot('y',-s*(9 if not act else 40)));o+=w
    o.append(feathers(n+'.tail.fan',[(V(.035*i,1.02,Zb+.14-.006*abs(i)),V(.17*i,1,.02 if not act else .25),(0,0,1),.95-.035*abs(i),.14,.03) for i in range(-4,5)]+[(V(.05*i,.95,Zb+.2),V(.17*i,1,.05 if not act else .27),(0,0,1),.5,.12,.0) for i in range(-3,4)],pr_,5))
    o+=tagname(jar('bomb',c-V(0,0,.1),1.45,(0,-.1,1),True,5),n,'jar')
    # goblin on a red saddle
    sd=S(.012);sd.ell((0,.02,Zb+.42),(.33,.42,.12),k=.03);sd.ell((0,.4,Zb+.56),(.26,.09,.18),k=.06);sd.ell((0,-.3,Zb+.53),(.09,.08,.15),k=.05);sd.op('s',f_ell((0,.02,Zb+.6),(.2,.3,.1)),.04,sig='sd');o.append(sd.mesh(n+'.torso.saddle',leather('#a8301a','#4a1008')))
    s_,_,_=strap(n+'.torso.girth',b,[(.62*math.cos(a),.05,Zb+.6*math.sin(a)) for a in np.linspace(0,6.283,21)[:-1]],.13,.03,leather('#50301c','#1f1109'),off=.05);o.append(s_)
    hR=V(-.5,-.05,1.02) if not act else V(-.5,.12,1.12);ax=nrm(V(-.38,-1,.22) if not act else V(-.2,-1,-.35));hL=V(.13,-.44,.56);g,d=gob('vg',dict(pel=(0,.06,.42),che=(0,-.03 if not act else -.1,.68),hd=(0,-.18 if not act else -.28,.97 if not act else .93),haR=hR,elR=(-.46,.12,.82),haL=hL,elL=(.36,-.1,.5),knL=(.4,-.22,.34),knR=(-.4,-.22,.34),hpL=(.13,.03,.38),hpR=(-.13,.03,.38),ftL=(.45,-.05,.05),ftR=(-.45,-.05,.05),hr=eul(-8 if not act else -2)),{'R':('grip',ax,(-.4,.1,1),.03),'L':('grip',(1,0,0),(0,.5,.6),.03)},GOB(0),jaw=.35 if not act else 1.,vest='#7a4a2a')
    F=d['F'];cp=S(.007);cp.ell(F(0,.05,.1),V(.24,.25,.17)*F.s,F.R,k=.02);cp.op('s',f_box(F(0,-.05,-.06),V(.4,.4,.13)*F.s,F.R@rot('x',-14),.01),.01,sig='cp%s'%F.o.round(3));cp.tor(F(0,.05,.09),F.R@V(0,.25,1),.243*F.s,.022*F.s);g.append(cp.mesh('vg.head.helmet',leather('#7a4a2a','#3a2010')))
    go=S(.006)
    for s in (1,-1): go.tor(F(s*.1,-.19,.205),F.R@V(s*.15,-1,.35),.072*F.s,.022*F.s)
    g.append(go.mesh('vg.head.goggles',brass()));gl=S(.006);[gl.ell(F(s*.1,-.185,.205),V(.07,.03,.07)*F.s,F.R) for s in (1,-1)];nn=NT('lens');g.append(gl.mesh('vg.head.lens',nn.bsdf(h('#3fb8c8'),.05,spec=.9,coat=1,em=h('#3fb8c8'),ems=.25)))
    f1=S(.008);f1.tube(F.pts([(0,.3,-.2),(.06,.62,-.1),(-.03,.95,-.18),(.06,1.25,-.1)]),V(.07,.09,.08,.03)*F.s,16);f1.tor(F(0,.1,-.24),F.R@V(0,.35,1),.17*F.s,.06*F.s,k=.03);f1.disp(lambda p:fbm(p,8,3,2)*.02,'f');g.append(f1.mesh('vg.head.scarf',cloth('#d8301a','#6a130a',1.4)))
    w=S(.009);w.tube([hR-ax*.75,hR,hR+ax*.8],[.028,.032,.03],10);w.disp(lambda p:fbm(p,9,3,2)*.007,'w');m=S(.008);t=hR+ax*.76;m.tube([t-ax*.05,t+ax*.08,t+ax*.2,t+ax*.55],[.04,.09,.075,.006],10);m.tube([t+V(0,0,.05),t-ax*.06+V(0,0,.15),t-ax*.16+V(0,0,.19)],[.04,.03,.006],8);sp=[w.mesh('vg.weapon.pole',wood(1,'#8a5a30','#4a2a14')),m.mesh('vg.weapon.point',blade()),rope('vg.weapon.lash',[[t-ax*.02+(V(0,0,1)*math.cos(a)+V(1,0,0)*math.sin(a))*.045-ax*.012*a/2 for a in np.linspace(0,26,80)]],.016,ropem())]
    g+=sp;O_=V(0,.02,Zb+.1);group(g,O_);o+=rename_(g,n,'rider',dict(head='rider_head',arm_l='rider_arm_l',arm_r='rider_arm_r',hand_l='rider_hand_l',hand_r='rider_hand_r',weapon='weapon'))
    o.append(rope(n+'.reins.rope',[spl([O_+hL,V(s*.2,-.95,Zb+.75),H(s*.17,-.1,-.08)],24) for s in (1,-1)],.016,ropem()))
    I=dict(neck=V(0,-.7,Zb+.2),head=V(0,-1.5,Zb+.5),jaw=J0,wing_l=V(.36,-.2,Zb+.2),wing_r=V(-.36,-.2,Zb+.2),wingtip_l=V(1.87,-.4,Zb+.3),wingtip_r=V(-1.87,-.4,Zb+.3),tail=V(0,1.0,Zb+.14),leg_l=V(.24,.3,Zb-.2),leg_r=V(-.24,.3,Zb-.2),jar=c,rider=O_+V(0,0,.42),rider_head=O_+F(0,.16,-.12),rider_arm_r=O_+d['j']['shR'],ember=c+V(0,0,.5))
    if act: R=eul(20);q_=V(0,0,Zb);rigid(o,q_,R);I={k:q_+R@(v-q_) for k,v in I.items()}
    return place(o,pos,rt,sc,I)
# ------------------------------------------------------------------ gold things
def coinson(name,P,N,r=.075,seed=0,m=12):
    """coins lying on a surface"""
    rg=np.random.default_rng(seed);a=np.arange(m)/m*6.2832;prof=[(0.001,.55),(.74,.55),(.8,1),(1,.7),(1,-.7),(.8,-1)];C=np.concatenate([np.stack([np.cos(a)*q,np.sin(a)*q,np.full(m,z*.17)],1) for q,z in prof]);i,j=np.meshgrid(np.arange(5),np.arange(m),indexing='ij');q=np.stack([i*m+j,i*m+(j+1)%m,(i+1)*m+(j+1)%m,(i+1)*m+j],-1).reshape(-1,4)[:,::-1];VS=[];QS=[]
    for k,(p,n_) in enumerate(zip(P,N)): VS.append(V(p)+(C*r*rg.uniform(.8,1.15))@frame_to(nrm(V(n_)+rg.normal(size=3)*.45)).T);QS.append(q+k*len(C))
    return mkmesh(name,np.vstack(VS),np.vstack(QS),coinm(),smooth=False)
@memo
def coinm(): n=NT('coin');return n.bsdf(n.mix(n.noise(9,4),h('#ffd650'),h('#dba024')),.27,metal=.85)
@memo
def goldp(): n=NT('goldp');g=n.noise(6,5,.6);return n.bsdf(n.mix(n.mr(n.attr('cav'),.4,.95,.9,0),n.mix(n.mr(g,.4,.7),h('#ffcf45'),h('#e09a20')),h('#5a2c08')),n.mr(g,.3,.7,.2,.38),n.bump(g,.25,.02),metal=.9)
@memo
def gemm(c): n=NT('gem');lw=n.new('ShaderNodeLayerWeight');lw.inputs[0].default_value=.35;dk=tuple(x**1.35 for x in h(c));col=n.mix(lw.outputs['Facing'],dk,tuple(x*.35 for x in dk));return n.bsdf(col,.05,spec=.9,coat=1,coatr=.02,em=dk,ems=.12)
def gems(name,L):
    """cut stones: (centre, radius, up, colour)"""
    o=[]
    for i,(c,r,u,col) in enumerate(L):
        B=frame_to(u);m=8;a=np.arange(m)/m*6.2832;R=[(.55,.45),(1,.1),(1,-.05),(.02,-.85)];P=np.concatenate([np.stack([np.cos(a)*q,np.sin(a)*q,np.full(m,z)],1) for q,z in R]+[np.array([[0,0,.45]])]);Q=[(k*m+j,(k+1)*m+j,(k+1)*m+(j+1)%m,k*m+(j+1)%m) for k in range(3) for j in range(m)]+[(4*m,j,(j+1)%m,(j+1)%m) for j in range(m)]
        VS=V(c)+(P*r)@B.T;me=bpy.data.meshes.new(f'{name}{i}');me.from_pydata(VS.tolist(),[],[tuple(dict.fromkeys(q)) for q in Q]);x=bpy.data.objects.new(f'{name}{i}',me);bpy.context.scene.collection.objects.link(x);me.materials.append(gemm(col));o.append(x)
    return o
def crown(name,c,r,up=(0,0,1),n=7,mat=None,stones=True):
    b=S(.008*max(1,r/.25));B=frame_to(up);A=lambda x,y,z:V(c)+B@V(x,y,z);b.cyl(A(0,0,0),A(0,0,r*.5),r,.01,r*.86);[b.tor(A(0,0,z*r),B[:,2],r*.95,r*.075) for z in (.03,.5)]
    G=[]
    for i in range(n): a=i*6.2832/n;u=V(math.cos(a),math.sin(a),0);b.cone(A(*(u*r*.94+V(0,0,r*.45))),A(*(u*r*1.12+V(0,0,r*1.12))),r*.17,r*.045,k=.02);b.ell(A(*(u*r*1.13+V(0,0,r*1.18))),r*.1,k=.01);G.append((A(*(u*r*1.0+V(0,0,r*.27))),r*.14,B@u,('#e0201a','#2a7ae0','#28b850')[i%3]))
    return [b.mesh(name,mat or goldp())]+(gems(name+'g',G) if stones else [])
# ------------------------------------------------------------------ chests
@memo
def lacquer(a,b): n=NT('lacq');g=n.noise(3,5,.6);c=n.mix(n.mr(g,.35,.7),h(a),h(b));c=n.mix(n.mr(n.attr('cav'),.4,.95,.9,0),c,h('#12060a'));c=n.mix(n.mr(n.new('ShaderNodeNewGeometry').outputs['Pointiness'],.52,.6,0,.5),c,n.mix(.5,h(a),(1,.8,.7)));return n.bsdf(c,.3,n.bump(n.noise(12,4),.2,.01),coat=.6,coatr=.12)
def chest_(n,L,D,Hh,bands,wm,im,opened,vox=.008,rows=3,bt=.022,bw=.055,legs=0.,rough=.012,angle=112):
    """box with a round lid that hinges at the back; returns objects, hinge, lid radius and centre height"""
    v=vox;w=S(v);ir=S(v);lw=S(v);li=S(v);Z0=legs;T=Z0+Hh;zc=T-.25*D;Rl=1.031*D;th=.075*D/.43
    w.box((0,0,Z0+Hh/2),(L,D,Hh/2),rd=.02);w.op('s',f_box((0,0,Z0+Hh/2+th),(L-th,D-th,Hh/2),None,.01),.01,sig='in')
    for i in range(1,rows): z=Z0+Hh*i/rows;[w.dent([(-L,s*D,z),(L,s*D,z)],.014,.022) for s in (1,-1)];[w.dent([(s*L,-D,z),(s*L,D,z)],.014,.022) for s in (1,-1)]
    lw.cyl((-L,0,zc),(L,0,zc),Rl,.02);lw.op('s',f_cyl((-L+th,0,zc),(L-th,0,zc),Rl-th,.01),.01,sig='li')
    for i in range(1,6): a=math.radians(14+i*25.4);lw.dent([(-L,math.cos(a)*Rl,zc+math.sin(a)*Rl),(L,math.cos(a)*Rl,zc+math.sin(a)*Rl)],.014,.022)
    for x in bands:
        e=abs(abs(x)-L)<.02;li.cyl((x-bw,0,zc),(x+bw,0,zc),Rl+bt,.01,Rl-.02);[ir.box((x,s*(D+bt*.4),Z0+Hh/2),(bw,bt,Hh/2+.005),rd=.008) for s in (1,-1)];ir.box((x,0,Z0-.005),(bw,D+bt,bt),rd=.008)
        for s in (1,-1): [ir.ell((x,s*(D+bt*1.4),Z0+Hh*f),bw*.36,k=.004) for f in (.15,.5,.85)]
        for a in np.radians((22,55,90,125,158)): li.ell((x,math.cos(a)*(Rl+bt),zc+math.sin(a)*(Rl+bt)),bw*.36,k=.004)
        if e: s=np.sign(x);ir.box((s*(L+bt*.4),0,T-bw),(bt,D+bt,bw),rd=.008);ir.box((s*(L+bt*.4),0,Z0+bw),(bt,D+bt,bw),rd=.008)
    for s in (1,-1): ir.box((0,s*(D+bt*.3),T-bw*.8),(L+bt,bt*.8,bw*.8),rd=.008);li.box((0,s*(D+bt*.3),T+bw*.6),(L+bt,bt*.8,bw*.6),rd=.008);li.box((s*(L+bt*.3),0,T+bw*.6),(bt*.8,D+bt,bw*.6),rd=.008)
    for q in (lw,li): q.op('s',f_box((0,0,T-1.),(L*2,D*2,1.0),None,.002),.004,sig='cut')
    w.disp(lambda p:fbm(p,(2,12,12),4,3)*rough,'w');lw.disp(lambda p:fbm(p,(2,12,12),4,4)*rough,'w');ir.disp(lambda p:fbm(p,11,3,3)*.006,'i');li.disp(lambda p:fbm(p,11,3,3)*.006,'i')
    return w,ir,lw,li,V(0,D,T),Rl,zc
def heap(n,L,D,z,up,seed=0,r=.06,cnt=200):
    b=S(.014);b.box((0,0,z-.2),(L*.93,D*.92,.22),rd=.05);b.ell((0,.03,z-.02),(L*.86,D*.84,up),k=.05);b.disp(lambda p:fbm(p,8,3,seed)*.02,'h');x=b.mesh(n+'.loot.heap',goldm());P,N=scatter(x,cnt,seed,lambda p:(p[:,2]>z-.02)*1.);return [x,coinson(n+'.loot.coins',P+N*.01,N,r,seed)]
def lids(lo,hinge,opened,ang): return rigid(lo,hinge,rot('x',-ang)) if opened else lo
def chest_small(pos=(0,0,0),rt=0.,pose='closed',sc=1.):
    """plain planks, two thin hoops, a rope loop over a peg"""
    n='chest_small';op=pose!='closed';w,ir,lw,li,hg,Rl,zc=chest_(n,.52,.34,.38,(-.3,.3),0,0,op,.0065,3,.014,.035,0,.012);T=hg[2]
    w.cone((0,-.33,T-.12),(0,-.45,T-.11),.03,.035,k=.01);P=S(.0065);P.box((.33,-.35,.17),(.12,.02,.09),rot('y',11),rd=.008);P.disp(lambda p:fbm(p,(4,12,12),3,3)*.008,'p')
    o=[w.mesh(n+'.body.planks',wood(0,'#a06a38','#5a3418')),ir.mesh(n+'.body.hoops',iron('#8a857e',.35)),P.mesh(n+'.body.patch',wood(0,'#c08a50','#7a4a24')),rope(n+'.body.handles',[spl([(s*.53,-.13,.24),(s*.6,-.09,.17),(s*.6,.09,.17),(s*.53,.13,.24)],16) for s in (1,-1)],.018,ropem())]
    l=[lw.mesh(n+'.lid.planks',wood(0,'#a06a38','#5a3418')),li.mesh(n+'.lid.hoops',iron('#8a857e',.35)),rope(n+'.lid.loop',[spl([(-.03,-.36,T+.05),(-.05,-.41,T-.07),(0,-.42,T-.15),(.05,-.41,T-.07),(.03,-.36,T+.05)],20)],.014,ropem())]
    o+=lids(l,hg,op,105)+heap(n,.44,.27,T-.1,.13 if op else .06,1,.055,110);return place(o,pos,rt,sc,dict(hinge=hg,loot=V(0,0,T)))
def chest_large(pos=(0,0,0),rt=0.,pose='closed',sc=1.):
    """dark oak, thick iron everywhere, a padlock as big as a head"""
    n='chest_large';op=pose!='closed';L,D,Hh=.92,.56,.62;w,ir,lw,li,hg,Rl,zc=chest_(n,L,D,Hh,(-L+.05,-.42,.42,L-.05),0,0,op,.0095,3,.034,.085,.1,.014);T=hg[2]
    for s in (1,-1):
        ir.ell((s*(L+.06),0,.42),(.05,.16,.09),k=.02);ir.tor((s*(L+.12),0,.33),(1,0,.25*s),.13,.03)
        for y in (1,-1): ir.box((s*(L-.06),y*(D-.05),.05),(.13,.13,.07),rd=.03)
    ir.box((0,-D-.035,T-.1),(.19,.03,.15),rd=.02);k=S(.008);kc=V(0,-D-.12,T-.2) if not op else V(.42,-D-.42,.15);R=np.eye(3) if not op else eul(-78,0,30);k.box(kc,(.15,.065,.13),R,rd=.04);k.tube([kc+R@V(-.09,0,.1),kc+R@V(-.095,0,.23),kc+R@V(0,0,.31),kc+R@V(.095,0,.23),kc+R@V(.09,0,.1 if not op else .2)],.03,20);k.ell(kc+R@V(0,-.065,.02),(.032,.05,.032),R,k=.006,m='s');k.box(kc+R@V(0,-.065,-.035),(.014,.05,.05),R,rd=.004,k=.005,m='s');k.disp(lambda p:fbm(p,9,3,1)*.006,'k')
    m=iron('#8f959a',.22);o=[w.mesh(n+'.body.planks',wood(0,'#6a4026','#2c170c')),ir.mesh(n+'.body.iron',m),k.mesh(n+'.lock.padlock',brass())];li.box((0,-D-.045,T+.04),(.09,.03,.13),rd=.02,k=.01)
    l=[lw.mesh(n+'.lid.planks',wood(0,'#6a4026','#2c170c')),li.mesh(n+'.lid.iron',m)];o+=lids(l,hg,op,108)+heap(n,.8,.45,T-.12,.24 if op else .06,2,.075,230)
    if op: o+=tagname(gems('gem',[(V(-.35,-.18,T+.05),.12,(-.3,-.5,1),'#e0201a'),(V(.3,-.22,T+.05),.1,(.4,-.5,1),'#28b850'),(V(.05,.05,T+.15),.11,(0,-.3,1),'#2a7ae0')]),n,'loot')
    return place(o,pos,rt,sc,dict(hinge=hg,loot=V(0,0,T),lock=kc))
def chest_legend(pos=(0,0,0),rt=0.,pose='closed',sc=1.):
    """royal purple lacquer in a heavy gold frame, lion paws, jewels and a crown on the lid; light pours out"""
    n='chest_legend';op=pose!='closed';L,D,Hh=1.1,.66,.72;w,ir,lw,li,hg,Rl,zc=chest_(n,L,D,Hh,(-L+.07,-.44,.44,L-.07),0,0,op,.0105,1,.04,.075,.26,.002);T=hg[2]
    for s in (1,-1):
        ir.tube([(s*(L+.04),-.26,.72),(s*(L+.2),-.2,.62),(s*(L+.24),0,.56),(s*(L+.2),.2,.62),(s*(L+.04),.26,.72)],[.05,.04,.055,.04,.05],20)
        for y in (1,-1):
            q=V(s*(L-.08),y*(D-.07),0);ir.tube([q+V(0,0,.34),q+V(s*.07,y*.07,.24),q+V(s*.05,y*.05,.12),q+V(s*.1,y*.1,.06)],[.14,.12,.075,.1],12,k=.03)
            for a in (-.7,0,.7): d=rot('z',math.degrees(a))@nrm(V(s,y,0));ir.ell(q+V(s*.1,y*.1,.055)+d*.1,(.052,.052,.05),k=.015)
            ir.ell((s*(L+.02),y*(D+.02),T-.06),.1,k=.02);li.ell((s*(L+.02),y*(D+.02),T+.05),.1,k=.02)
        for x in (-.76,0,.76):   # curls on the panels
            c=V(x,s*(D+.01),.26+Hh*.42);[ir.tube([c+V(m*(.03+.05*t)*math.cos(t*1.5)*1.4,s*.012,(.03+.05*t)*math.sin(t*1.5)*1.6) for t in np.linspace(0,2.9,14)],[.028,.02,.014],14) for m in (1,-1)]
    ir.ell((0,-D-.03,T-.13),(.2,.07,.24),k=.03);ir.ell((0,-D-.1,T-.12),(.035,.05,.04),k=.008,m='s');ir.box((0,-D-.1,T-.19),(.017,.05,.06),rd=.004,k=.006,m='s');li.ell((0,-D-.04,T+.1),(.15,.06,.13),k=.03)
    G=goldp();lq=lacquer('#6a1fa0','#3a0e62');tp=zc+Rl;o=[w.mesh(n+'.body.panels',lq),ir.mesh(n+'.body.frame',G)]+tagname(gems('gem',[(V(x,-D-.055,.26+Hh*.42),.085,(0,-1,.1),c) for x,c in ((-.76,'#28d068'),(.76,'#28d068'))]+[(V(s*(L+.09),0,.26+Hh*.62),.1,(s,0,.1),'#e0201a') for s in (1,-1)]),n,'body')
    l=[lw.mesh(n+'.lid.panels',lq),li.mesh(n+'.lid.frame',G)]+tagname(gems('gem',[(V(x,math.cos(a)*(Rl+.045),zc+math.sin(a)*(Rl+.045)),.075,(0,math.cos(a),math.sin(a)),c) for x in (-.44,.44) for a,c in ((math.radians(215-360+0) if 0 else math.radians(142),'#2a9af0'),(math.radians(90),'#e0201a'),(math.radians(38),'#2a9af0'))]+[(V(0,-D-.1,T+.12),.1,(0,-1,.15),'#ff3020')]),n,'lid')
    cu=S(.012);cu.ell((0,0,tp+.03),(.3,.24,.085),k=.02);cu.disp(lambda p:fbm(p,8,3,2)*.012,'c');l.append(cu.mesh(n+'.lid.cushion',cloth('#d8301a','#7a130a',1.2)));l+=tagname(crown('crown',(0,0,tp+.08),.23),n,'lid')
    o+=lids(l,hg,op,104)
    if op:
        o+=heap(n,.96,.54,T-.1,.26,3,.08,260);o+=tagname(gems('gem',[(V(-.5,-.2,T+.05),.15,(-.3,-.6,1),'#e0201a'),(V(.45,-.22,T+.06),.14,(.3,-.6,1),'#2a9af0'),(V(.1,-.3,T+.05),.11,(.1,-.6,1),'#28d068')]),n,'loot')
        q=S(.012);q.ell((0,.05,T+.42),.2);x=NT('orb');lw_=x.new('ShaderNodeLayerWeight');lw_.inputs[0].default_value=.4;e=x.mix(lw_.outputs['Facing'],(1,.86,.4),(1,.42,.04));o.append(q.mesh(n+'.glow.orb',x.bsdf(e,.1,em=e,ems=2.2,coat=1)))
        m_=NT('ray');t=m_.attr('t');em=m_.new('ShaderNodeEmission');em.inputs[0].default_value=(1,.72,.2,1);em.inputs[1].default_value=1.6;tr=m_.new('ShaderNodeBsdfTransparent');mx=m_.new('ShaderNodeMixShader');m_.put(mx.inputs[0],m_.mr(t,0,1,.34,0));m_.t.links.new(tr.outputs[0],mx.inputs[1]);m_.t.links.new(em.outputs[0],mx.inputs[2]);m_.t.links.new(mx.outputs[0],m_.out.inputs[0]);VS=[];QS=[];TT=[]
        for i in range(9): a=-1.05+i*.262;d=V(math.sin(a),-.12*(i%2),math.cos(a));L_=1.25+.35*(i%3==0);p=V(.5*math.sin(a),0,T+.1);sd=nrm(np.cross(d,V(0,1,0)));k=len(VS);VS+=[p-sd*.05,p+sd*.05,p+d*L_+sd*.13,p+d*L_-sd*.13];TT+=[0,0,1,1];QS.append((k,k+1,k+2,k+3))
        ray=mkmesh(n+'.glow.rays',np.array(VS),np.array(QS),m_.m,{'t':np.array(TT)});ray.visible_shadow=False;o.append(ray)
    I=dict(hinge=hg,loot=V(0,0,T),crown=V(0,0,tp+.08))
    if op: I['glow']=V(0,-.1,T+.75)
    return place(o,pos,rt,sc,I)
# ------------------------------------------------------------------ loot pile
def goblet(b,c,ax,s): rev(b,c,ax,[(0,-.2*s),(.11*s,-.19*s),(.03*s,-.14*s),(.028*s,-.03*s),(.1*s,.05*s),(.12*s,.2*s)],[.018*s]*6,n=14)
def loot_pile(pos=(0,0,0),rt=0.,pose='-',sc=1.,on_clod=True,runes=True):
    n='loot_pile';o=[];b=S(.022);rg=np.random.default_rng(6)
    for c,r in (((0,.35,0),(1.95,1.5,1.62)),((-1.05,-.35,0),(1.2,1.05,.85)),((1.15,-.3,0),(1.15,1.1,.8)),((.1,-1.0,0),(1.2,.75,.5))): b.ell(c,r,k=.3)
    b.disp(lambda p:fbm(p,2.2,4,3)*.09+fbm(p,9,3,1)*.02,'lp');b.op('s',f_box((0,0,-1),(4,4,1),None,.01),.02,sig='g');bo=b.mesh('heap',goldm());P,N=scatter(bo,2300,4,lambda p:(p[:,2]>.03)*1.);o+=[bo,coinson('coins',P+N*.012,N,.085,2)]
    a=rg.random(150)*6.283;r_=rg.uniform(2.0,2.75,150);o.append(coinson('strays',[V(r*math.cos(t),r*math.sin(t)*.85-.05,.03) for t,r in zip(a,r_)],[V(0,0,1)]*150,.085,3));sf=lambda x,y:proj(b,np.array([[x,y,1.9 if abs(x)<1 and y>-.3 else 1.]]),0.)
    # chests, sacks, stolen human things
    c,_=chest_large((-1.25,-.55,.42),-28,'open',.92);o+=tagname(c,'x','chest');c,_=chest_small((1.42,-1.0,.22),30,'closed',.95);o+=tagname(c,'x','chest2')
    for p,r in (((1.75,.35,.42),.46),((-2.0,.65,.36),.4),((.95,1.35,.5),.5)): q=[];sack(q,p,r);q[0].data.materials[0]=cloth('#c89a5a','#7a5228',1.);o+=q;o.append(coinson('sackc',[V(p)+V(rg.normal()*r*.2,-.12*r+rg.normal()*r*.2,r*1.86+.03*rg.random()) for _ in range(26)],[V(rg.normal()*.3,-.2,1) for _ in range(26)],.075,int(r*50)))
    st=S(.012);g=S(.011);bl=S(.012)
    for p,d,L in ((V(.75,-.1,1.15),V(.28,-.15,1),1.05),(V(-.62,.75,1.35),V(-.35,.1,1),1.15)):   # swords stuck in the gold
        d=nrm(d);R=frame_to(d);st.box(p+d*(L*.35),(.085,.02,L*.5),R,rd=.01);g.box(p+d*L*.88,(.26,.05,.045),R,rd=.03);[g.ell(p+d*L*.88+R[:,0]*s*.27,.06) for s in (1,-1)];bl.cone(p+d*L*.88,p+d*L*1.13,.04);g.ell(p+d*L*1.18,.08)
    for p,d,s in (((-.3,-1.35,.62),(.3,-.7,.6),1.25),((.62,-1.35,.62),(-.2,-.2,1),1.35),((-2.1,-.65,.3),(-.8,-.3,.3),1.2),((.3,-.85,1.0),(.9,-.5,.35),1.2)): goblet(g,V(p),nrm(V(d)),s)
    K=V(-.02,-.62,1.12);rev(g,K+V(1.75,.95,.35),(.3,-.3,1),[(0,.34),(.1,.33),(.2,.2),(.24,0),(.34,-.12)],.028,n=16)   # bell
    c0=V(2.1,-.5,.25);g.tube([c0,c0+V(0,0,.8)],[.05,.03],6);g.ell(c0,(.2,.2,.05));[g.tube([c0+V(0,0,.45),c0+V(s*.2,0,.42),c0+V(s*.27,0,.62)],.028,10) for s in (1,-1)];[g.cone(c0+V(x,0,z),c0+V(x,0,z+.05),.05,.07) for x,z in ((0,.8),(.27,.62),(-.27,.62))];cn=S(.01);[cn.cyl(c0+V(x,0,z),c0+V(x,0,z+.18),.035) for x,z in ((0,.85),(.27,.67),(-.27,.67))];o.append(cn.mesh('candles',lacquer('#f0e4c4','#d0b890')))
    # a stolen blue shield
    Rs=eul(-28,14,-12);sc_=V(.2,-.98,.98);sh=S(.012);sh.ell(sc_,(.42,.09,.52),Rs,k=.02);sh.op('i',f_box(sc_+Rs@V(0,-.05,.02),(.4,.12,.46),Rs,.12),.03,sig='sh');bl2=lacquer('#1f55d8','#12307e');g.tube([sc_+Rs@V(.36*math.cos(t),-.045,.02+.44*math.sin(t)) for t in np.linspace(0,6.283,24)],.035,24);g.ell(sc_+Rs@V(0,-.1,.02),(.12,.06,.12),Rs);[g.box(sc_+Rs@V(0,-.075,.02),h_,Rs,rd=.01) for h_ in ((.035,.02,.42),(.34,.02,.035))]
    o+=[sh.mesh('shield',bl2),st.mesh('blades',blade()),bl.mesh('grips',leather('#2a50b0','#142a60')),g.mesh('goldware',goldp())];kn=nrm(V(-.15,-.45,1));o+=crown('crown',(1.05,.05,1.2),.36,nrm(V(.3,-.5,1)))
    o+=gems('gem',[((-.55,-1.3,.52),.2,(-.2,-.7,1),'#e0201a'),((1.0,-.75,.88),.17,(.3,-.6,1),'#28d068'),((-.1,-1.72,.2),.17,(.1,-.7,1),'#2a9af0'),((-1.75,-1.35,.14),.15,(-.3,-.6,1),'#28d068'),((1.75,-1.62,.12),.14,(.3,-.6,1),'#e0201a'),((.42,.1,1.55),.17,(.3,-.6,1),'#2a9af0'),((-.75,.1,1.42),.15,(-.4,-.6,1),'#b040f0')])
    w=S(.02);spikes(w,[(V(math.cos(t)*2.75,math.sin(t)*2.45,-.1),(math.cos(t),math.sin(t),.95)) for t in np.radians((20,42,64,86,108,130,152,174))],1.35,5);w.tube([(1.0,2.0,0),(1.02,2.0,2.),(1.0,2.0,3.5)],[.09,.08,.06],8);w.tube([(.3,1.97,3.2),(1.0,1.97,3.3),(1.75,1.97,3.22)],.05,6);w.tube([(-2.35,-1.2,0),(-2.4,-1.2,1.2)],[.08,.06],6);w.disp(lambda p:fbm(p,(5,5,2.5),4,3)*.025,'w');o.append(w.mesh('poles',wood(2,'#8a5a30','#432814')))
    ir=S(.012);rev(ir,(-2.4,-1.2,1.2),(0,0,1),[(0,0),(.16,.04),(.22,.18)],.025,n=10);o.append(ir.mesh('torch',iron('#6e6a66',.4)))
    for x in o: x.name=f'{n}.body.{x.name}'
    o+=[flame(n+'.fire.torch',(-2.4,-1.2,1.3),.6,.15,61),banner(n+'.banner.big',(1.02,1.92,3.2),(1.25,0,0),1.7,(0,-.05,-1),a=RED,b='#40100a',seed=19)]
    # the guard lounges on the gold, pan over one eye
    g_,d=gob('lg',dict(hr=eul(8,0,16),hd=(.03,-.1,.98),elL=(.44,.0,.62),haL=(.26,-.26,.5),elR=(-.45,.05,.95),haR=(-.34,.12,1.12),knL=(.2,-.2,.24),ftL=(.24,-.1,.04),knR=(-.2,-.26,.3),ftR=(-.3,-.22,.1)),{'L':('open',(-1,-.3,-.2),(0,-1,.3)),'R':('open',(1,.2,.4),(0,1,.2))},GOB(1),jaw=.5,vest='#b8240f',belly=1.25);F=d['F'];g_.append(pan('lg.head.pan',F.sub((0,-.085,-.045),eul(24))));group(g_,(.02,-.35,1.42),eul(-52,0,10),1.15);o+=rename_(g_,n,'guard',dict(head='guard_head'))
    o+=base(n,2.75,9,on_clod,runes,1.0,10);return place(o,pos,rt,sc,dict(fire=V(-2.4,-1.35,1.7),top=V(0,.3,1.7),guard=V(0,.62,1.5)))
# ------------------------------------------------------------------ hex totem
HEX=((.55,1.,.10),(.16,.95,.03),(.02,.6,.06),(.0,.2,.08))
@memo
def hexfire(z0,h_):
    n=NT('hexfire');t=n.new('ShaderNodeSeparateXYZ');n.put(t.inputs[0],n.obj());u=n.mr(t.outputs[2],z0-.05,z0+h_);lw=n.new('ShaderNodeLayerWeight');lw.inputs[0].default_value=.45;q=n.ma('ADD',n.ma('ADD',n.ma('MULTIPLY',u,.65),n.ma('MULTIPLY',lw.outputs['Facing'],.55)),n.ma('MULTIPLY',n.noise(5,4),.25))
    c=n.ramp(q,[(.1,HEX[0]),(.34,HEX[1]),(.66,HEX[2]),(1,HEX[3])]);e=n.new('ShaderNodeEmission');n.put(e.inputs[0],c);n.put(e.inputs[1],n.mr(q,.12,.9,1.3,.55));tr=n.new('ShaderNodeBsdfTransparent');m=n.new('ShaderNodeMixShader');n.put(m.inputs[0],n.mr(q,.62,.98,.92,0));n.t.links.new(tr.outputs[0],m.inputs[1]);n.t.links.new(e.outputs[0],m.inputs[2]);n.t.links.new(m.outputs[0],n.out.inputs[0]);return n.m
def hflame(name,c,h_,r,seed): x=flame(name,c,h_,r,seed);x.data.materials[0]=hexfire(round(c[2],2),h_);return x
@memo
def carved():
    n=NT('carved');o=n.scl(n.obj(),(7,7,.7));g=n.noise(2.2,6,.65,o,.8);g2=n.noise(9,4,.7,o);col=n.mix(n.mr(g,.38,.64),h('#5a3418'),h('#9a6838'));wr=n.mr(g2,.66,.48)
    for a,c in (('red','#c42a14'),('white','#ead9b0'),('teal','#2a8a6a'),('dark','#2a1810')): col=n.mix(n.ma('MULTIPLY',n.mr(n.attr(a),.3,.6),wr),col,h(c))
    col=n.mix(n.mr(n.attr('cav'),.4,.95,.95,0),col,h('#0e0703'));col=n.mix(n.mr(n.new('ShaderNodeNewGeometry').outputs['Pointiness'],.52,.6,0,.6),col,h('#c8a070'));return n.bsdf(col,.65,n.bump(n.ma('ADD',g,n.ma('MULTIPLY',g2,.6)),.7,.02),spec=.35)
def hex_totem(pos=(0,0,0),rt=0.,pose='-',sc=1.,on_clod=True,runes=True):
    n='hex_totem';b=S(.019);bn=S(.013);ey=S(.012);o=[]
    def face(F,k):
        E=lambda c,r,k_=.05,m='u':b.ell(F(*c),V(r)*F.s,F.R,k=k_,m=m);T=lambda P,r,k_=.04,m='u':b.tube(F.pts(P),np.array(r)*F.s,14,k=k_,m=m);M=lambda nm,P,r,w=.02:b.mtube(nm,F.pts(P),np.array(r)*F.s,w)
        for s in (1,-1):
            br=[(s*.06,-.6,.2),(s*.3,-.62,.36 if k!=1 else .24),(s*.56,-.36,.22 if k!=1 else .4)];T(br,[.1,.13,.08]);M('red',br,[.13,.16,.12]);E((s*.26,-.5,.1),(.17,.2,.14 if k!=1 else .18),.03,'s');ey.ell(F(s*.26,-.42,.1),V(.13,.09,.11)*F.s,F.R);E((s*.42,-.42,-.12),(.16,.16,.14));M('white',[(s*.36,-.6,-.12),(s*.6,-.3,-.05)],[.07,.05])
            if k==0: P=[(s*.3,-.5,-.34),(s*.5,-.72,-.32),(s*.5,-.82,-.02),(s*.42,-.78,.2)];bn.tube(F.pts(P),V(.11,.1,.07,.012)*F.s,18)
            if k==2: P=[(s*.5,-.1,.3),(s*.95,-.12,.36),(s*1.3,-.15,.75),(s*1.2,-.2,1.15)];bn.tube(F.pts(P),V(.17,.15,.1,.015)*F.s,24)
        T([(0,-.58,.18),(0,-.78,.0),(0,-.72,-.12)],[.08,.12,.14]) if k!=1 else T([(0,-.55,.15),(0,-.95,.08),(0,-1.12,-.12)],[.1,.12,.02]);M('teal' if k!=1 else 'red',[(0,-.8,.05),(0,-.8,-.12)],[.14,.16])
        if k==0: T([(-.42,-.46,-.22),(0,-.66,-.36),(.42,-.46,-.22)],[.08,.12,.08],.02,'s');M('dark',[(-.42,-.46,-.22),(0,-.6,-.36),(.42,-.46,-.22)],[.1,.14,.1]);[bn.cone(F(x,-.6+abs(x)*.25,-.24+abs(x)*.12),F(x,-.6+abs(x)*.25,-.4+abs(x)*.12),.05*F.s,.015*F.s) for x in (-.24,-.08,.08,.24)]
        if k==1: E((0,-.58,-.34),(.24,.24,.15),.02,'s');M('dark',[(0,-.55,-.34)],.24);T([(0,-.5,-.38),(0,-.75,-.44),(.03,-.8,-.66)],[.1,.11,.07]);M('red',[(0,-.62,-.42),(0,-.78,-.5),(.03,-.8,-.7)],[.11,.13,.1])
        if k==2: T([(-.4,-.48,-.3),(0,-.64,-.3),(.4,-.48,-.3)],[.08,.11,.08],.02,'s');M('dark',[(-.4,-.48,-.3),(0,-.6,-.3),(.4,-.48,-.3)],[.1,.13,.1]);[bn.cone(F(x,-.6+abs(x)*.25,-.3+z*.13),F(x+.04,-.6+abs(x)*.25,-.3-z*.05),.055*F.s,.01) for x,z in ((-.28,1),(-.14,-1),(0,1),(.14,-1),(.28,1))]
    b.cone((0,0,-.2),(0,0,.4),.95,.72,k=.1);z=.3;Z=[]
    for i,(hh_,r) in enumerate(((1.5,.8),(1.35,.7),(1.25,.62))):
        c=z+hh_/2;b.cyl((0,0,z+.05),(0,0,z+hh_-.05),r*.92,.1,k=.05);b.tor((0,0,z+hh_),(0,0,1),r*.86,.085,k=.03,sq=1.3);b.mask('teal' if i%2 else 'red',lambda P,z_=z+hh_:np.abs(P[...,2]-z_)-.09,.02);Z.append((c,r));z+=hh_
    for i,(c,r) in enumerate(Z): [face(Fr((0,0,c+.05),rot('z',a),r*1.42),i) for a in (0,180)]
    for s in (1,-1):   # painted board wings
        for j in range(5): a=math.radians(38-19*j);R=rot('y',-math.degrees(a));p=V(s*.45,.05*j-.05,3.15-.13*j);L=1.75-.17*j;d=V(s*math.cos(a),0,math.sin(a));RR=np.stack([d,V(0,1,0),np.cross(d,V(0,1,0))],1);b.box(p+d*L/2,(L/2,.045,.13),RR,rd=.03);b.mtube(('red','white','teal','red','white')[j],[p+d*L*.62,p+d*L*1.02],.15,.02,4)
    b.disp(lambda p:fbm(p,(5,5,2.5),4,3)*.03+ridge(p,(9,9,2),2,1)*.006,'t');bn.disp(lambda p:fbm(p,9,3,2)*.01,'b');o+=[b.mesh('pole',carved()),bn.mesh('bones',bone())];o.append(ey.mesh('eyes',emit(HEX[0],1.7)))
    bw=S(.014);rev(bw,(0,0,z),(0,0,1),[(0,.0),(.36,.06),(.52,.3),(.46,.36)],.045,n=16);[bw.tube([(math.cos(a)*.5,math.sin(a)*.5,z+.3),(math.cos(a)*.66,math.sin(a)*.66,z+.5),(math.cos(a)*.6,math.sin(a)*.6,z+.78)],[.05,.045,.008],10) for a in np.arange(6)*1.047];bw.disp(lambda p:fbm(p,8,3,2)*.012,'b');o.append(bw.mesh('bowl',iron('#6e6a66',.4)))
    rg=np.random.default_rng(5);cn=S(.014)
    for i in range(9): a=i*.7+.35;r=1.15+.18*(i%2);h_=.16+.22*rg.random();cn.cyl((r*math.cos(a),r*math.sin(a),0),(r*math.cos(a),r*math.sin(a),h_),.085,.02);cn.ell((r*math.cos(a)+.05,r*math.sin(a),.02),(.15,.13,.04),k=.03);o.append(hflame(f'c{i}',V(r*math.cos(a),r*math.sin(a),h_-.02),.24,.05,70+i))
    o.append(cn.mesh('candles',lacquer('#e8dcc0','#c0a880')));[skull(o,Fr((x,y,.2),eul(0,0,a),.42)) for x,y,a in ((-.75,-1.25,-20),(1.2,-.95,35))]
    for x in o: x.name=f"{n}.{'fire' if x.name[0]=='c' and x.name[1:].isdigit() else 'body'}.{x.name}"
    o.append(hflame(n+'.fire.top',V(0,0,z+.12),1.35,.4,81))
    # turning hoop with charms
    zr=2.05;R_=1.5;q=S(.014);q.tor((0,0,zr),(0,0,1),R_,.045);q.disp(lambda p:fbm(p,8,3,2)*.012,'q');ro=[];bb=S(.012);g2=S(.011)
    for i in range(12):
        a=i*.5236;p=V(math.cos(a)*R_,math.sin(a)*R_,zr);L=.22+.16*(i%3);ro.append([p+V(0,0,.05),p-V(0,0,L)]);e=p-V(0,0,L+.02)
        if i%4==0: [bb.ell(e+V(0,0,-.16),(.15,.15,.16),k=.03),bb.ell(e+V(0,0,-.3),(.09,.09,.08),k=.05)];u=V(math.cos(a),math.sin(a),0);t=V(-u[1],u[0],0);[bb.ell(e+u*.13+t*s*.065-V(0,0,.17),.045,k=.01,m='s') for s in (1,-1)]
        elif i%4==2: bb.tube([e,e-V(0,0,.38)],.035,4);[bb.ell(e-V(0,0,z_)+V(x,0,0),.055,k=.02) for z_ in (.02,.38) for x in (.04,-.04)]
        else: g2.ell(e-V(0,0,.1),(.09,.09,.12))
    ro+=[[V(math.cos(a)*R_,math.sin(a)*R_,zr),V(math.cos(a)*.7,math.sin(a)*.7,zr+.55)] for a in np.arange(4)*1.571+.785];o+=[q.mesh(n+'.ring.hoop',bone('#b89a68')),bb.mesh(n+'.ring.bones',bone()),rope(n+'.ring.cords',[spl(r,8) for r in ro],.02,ropem()),g2.mesh(n+'.ring.lights',emit(HEX[1],1.6))]
    o+=base(n,1.75,11,on_clod,runes,.9,8);return place(o,pos,rt,sc,dict(hexlight=V(0,-.2,z+1.3),ring=V(0,0,zr),top=V(0,0,z+.4)))
# ------------------------------------------------------------------ war drum
def drum(pos=(0,0,0),rt=0.,pose='rest',sc=1.):
    """giant war drum with a goblin drummer. act = both mallets high, mouth open"""
    n='drum';act=pose!='rest';ax=nrm(V(0,-.36,.93));c=V(0,-.35,1.22);B=frame_to(ax);A=lambda x,y,z:c+B@V(x,y,z);R,H_=1.3,.78;o=[]
    b=S(.018);rev(b,c,ax,[(R*.86,-H_),(R*1.02,-H_*.35),(R*1.04,H_*.35),(R*.98,H_)],.07,n=16)
    for i in range(20): a=i*.31416;b.dent([A(math.cos(a)*r,math.sin(a)*r,z) for r,z in ((R*.95,-H_),(R*1.1,-H_*.35),(R*1.12,H_*.35),(R*1.06,H_))],.014,.03)
    zz=lambda P:np.abs(((np.arctan2((P-c)@B[:,1],(P-c)@B[:,0])*10/6.2832)%1)*2-1);b.mask('paint',lambda P:np.abs((P-c)@B[:,2]-.42*(zz(P)-.5))-.1,.02);b.disp(lambda p:fbm(p,(6,6,3),4,2)*.018,'d');o.append(b.mesh('shell',wood(2,'#c42a14','#7a160c','#ead9b0')))
    # heads: skin pulled over the rim, painted jaw
    nr,na=40,120;r=np.linspace(0,1,nr);a=np.linspace(0,2*np.pi,na);rr,aa=np.meshgrid(r,a,indexing='ij')
    for sgn in (1,-1):
        rim=np.clip((rr-.86)/.14,0,1);X=np.where(rr<.86,rr/.86*R*(1.02 if sgn>0 else .9),R*((1.02 if sgn>0 else .9)+.07*np.sin(rim*np.pi/2)));Zz=sgn*(H_+.03-.03*(1-(rr/.86)**2)*(rr<.86)-(rim**1.6)*(.26+.07*np.sin(aa*20)+.05*np.sin(aa*7)));P=c+np.stack([X*np.cos(aa),X*np.sin(aa),Zz],-1).reshape(-1,3)@B.T
        x=rr*np.cos(aa)*1.18;y=-rr*np.sin(aa)*1.18;y2=y*.9+.05;d=np.maximum(np.hypot(x,y2)-.66,.6-np.hypot(x*1.02,y2+.22));d=np.minimum(d,np.maximum(np.abs(np.hypot(np.abs(x)-.3,y2+.38)-.0)-.12,0) if 0 else np.hypot(np.abs(x)-.3,(y2+.3)*1.3)-.13);d=np.minimum(d,np.abs(np.hypot(x,y)-.9)-.035);em=np.clip(.5-d/.05,0,1)*(rr<.86)
        i,j=np.meshgrid(np.arange(nr-1),np.arange(na-1),indexing='ij');i=i.ravel();j=j.ravel();q=np.stack([i*na+j,(i+1)*na+j,(i+1)*na+j+1,i*na+j+1],1);o.append(mkmesh('skin%d'%(sgn>0),P,q if sgn>0 else q[:,::-1],drumskin(),{'em':em.ravel()}))
    L=[]
    for i in range(20): a0,a1=i*.31416,(i+.5)*.31416;L+=[[A(math.cos(a0)*R*1.13,math.sin(a0)*R*1.13,H_-.2),A(math.cos((a0+a1)/2)*R*1.16,math.sin((a0+a1)/2)*R*1.16,0),A(math.cos(a1)*R*1.02,math.sin(a1)*R*1.02,-H_+.2)],[A(math.cos(a1)*R*1.02,math.sin(a1)*R*1.02,-H_+.2),A(math.cos(a1+.0785)*R*1.16,math.sin(a1+.0785)*R*1.16,0),A(math.cos(a1+.157)*R*1.13,math.sin(a1+.157)*R*1.13,H_-.2)]]
    t=np.linspace(0,6.2832,90);L+=[[A(math.cos(a)*R*1.12,math.sin(a)*R*1.12,H_-.2) for a in t],[A(math.cos(a)*R*1.0,math.sin(a)*R*1.0,-H_+.2) for a in t]];o.append(rope('lacing',[spl(l,14) if len(l)==3 else l for l in L],.026,ropem()))
    # cradle of tusks on runners
    k=S(.018);w=S(.018)
    for s in (1,-1):
        for y,yy in ((-1.0,-1.55),(.55,1.0)): k.tube([(s*1.0,y,.12),(s*1.5,(y+yy)/2,.55),(s*1.62,(y+yy)/2,1.25),(s*1.42,(y+yy)/2,1.95)],[.17,.16,.11,.015],22)
        w.tube([(s*1.02,-1.95,.42),(s*1.02,-1.6,.12),(s*1.02,0,.1),(s*1.02,1.7,.1)],[.08,.12,.12,.11],16)
    for y in (-1.0,.55,1.45): w.tube([(-1.2,y,.26),(1.2,y,.26)],.1,6)
    w.box((0,1.42,.5),(.66,.42,.42),rd=.03);w.box((.04,1.42,1.26),(.56,.38,.33),rot('z',5),rd=.03);[w.dent([(-.68,y_,z),(.68,y_,z)],.014,.025) for y_ in (1.0,1.84) for z in (.36,.64,1.15,1.37)];[w.box((x,1.42,1.62),(.135,.44,.035),rot('z',2*(-1)**i),rd=.012) for i,x in enumerate((-.45,-.15,.15,.45))];w.disp(lambda p:fbm(p,(4,5,5),4,3)*.022,'w');k.disp(lambda p:fbm(p,4,4,3)*.025,'k');o+=[k.mesh('tusks',bone()),w.mesh('sledge',wood(0,'#8a5a30','#432814'))]
    skull(o,Fr(A(0,-R*1.12,-.12),eul(14),.5));o=tagname(o,n,'body')
    # drummer
    TP=[A(s*.5,.35,H_+.02) for s in (1,-1)];O_=V(0,1.32,1.66);S_=1.12
    hs=[(TP[i]-O_)/S_ for i in (0,1)];sh=[V(s*.2,0,.76) for s in (1,-1)];HD=[];AX=[];lift=(0,.0)
    for i,s in enumerate((1,-1)):
        if act: hd=V(s*.5,-.12,1.16 if s>0 else 1.02);a_=nrm(V(s*.3,-.42,1.) if s>0 else V(s*.25,-.75,.85))
        else: a_=None;t_=hs[i]+V(0,0,.14);hd=V(s*.4,-.36,.62);a_=nrm(t_-hd)
        HD.append(hd);AX.append(a_)
    J=dict(haL=HD[0],haR=HD[1],elL=(.42,.0,.6 if not act else .9),elR=(-.42,.0,.6 if not act else .84),hd=(0,-.12,.98),hr=eul(-6 if not act else -14,0,0 if not act else 8))
    if act: J.update(pel=(0,.02,.46),che=(0,.0,.72),hd=(0,-.1,1.02),knR=(-.2,-.2,.36),ftR=(-.24,-.12,.16))
    g,d=gob('dg',J,{k_:('grip',a_,(s*.8,.3,.5),.032) for k_,a_,s in (('L',AX[0],1),('R',AX[1],-1))},GOB(0),jaw=.15 if not act else 1.,look=(0,-1,-.25))
    F=d['F'];hb=S(.008);hb.tor(F(0,.05,.1),F.R@V(0,.25,1),.235*F.s,.04*F.s,sq=1.5);hb.tube(F.pts([(0,.28,.06),(.1,.42,.04),(.14,.5,-.12)]),V(.04,.05,.01)*F.s,10,k=.02);g.append(hb.mesh('dg.head.band',cloth('#d8301a','#6a130a',1.6)));r_=np.array([F(rn[0]*.05,.02+rn[1]*.1,.22) for rn in np.random.default_rng(3).normal(size=(500,2))]);g.append(hair('dg.head.crest',r_,np.tile(F.R@V(0,.15,1),(500,1))+np.random.default_rng(4).normal(size=(500,3))*.18,.34,.008,fur('#2a1a14','#f07a1a','#c42a14'),7,(0,.2,-.2),.05,24,.8,2))
    for i,s in enumerate((1,-1)):
        k_='l' if s>0 else 'r';hd,a_=HD[i],AX[i];Lm=np.linalg.norm(hs[i]+V(0,0,.14)-hd) if not act else .72;w=S(.008);w.tube([hd-a_*.2,hd,hd+a_*Lm],[.032,.03,.03],8);m=S(.009);e=hd+a_*Lm;m.ell(e,(.15,.15,.17),frame_to(a_));m.dent([e+frame_to(a_)@V(.16*math.cos(t),.16*math.sin(t),0) for t in np.linspace(0,6.28,20)],.012,.02,20);m.disp(lambda p:fbm(p,9,3,3)*.012,'m');g+=[w.mesh(f'dg.stick_{k_}.handle',wood(2,'#8a5a30','#4a2a14')),m.mesh(f'dg.stick_{k_}.pad',leather('#e0c08a','#8a5a34'))]
    group(g,O_,None,S_);o+=rename_(g,n,'gob',dict(head='head',arm_l='arm_l',arm_r='arm_r',hand_l='hand_l',hand_r='hand_r',stick_l='stick_l',stick_r='stick_r'))
    I=dict(skin=A(0,0,H_));I.update({k:O_+v*S_ for k,v in joints(d).items()});return place(o,pos,rt,sc,I)
@memo
def drumskin():
    n=NT('dskin');g=n.noise(2.4,6,.65);c=n.mix(n.mr(g,.35,.68),h('#e6d2a0'),h('#c09a62'));c=n.mix(n.ma('MULTIPLY',n.mr(n.attr('em'),.35,.6),n.mr(n.noise(9,6,.7),.68,.48)),c,h('#b8200f'));c=n.mix(n.mr(n.noise(7,6,.75),.58,.75,0,.5),c,h('#6a4424'));return n.bsdf(c,.55,n.bump(n.noise(12,5),.4,.02),sss=.2,sssr=(1,.5,.25),ssss=.08)
# ------------------------------------------------------------------ shaman
def shaman(pos=(0,0,0),rt=0.,pose='rest',sc=1.):
    """the voice of the horde: a horned skull for a hat, a cloak of feathers, a staff with green fire"""
    n='shaman';hR=V(-1.0,-.36,1.1);hL=V(.86,-.42,1.12);J=dict(pel=(0,.04,.78),che=(0,-.02,1.24),hd=(0,-.36,1.55),hr=eul(-8),shL=(.44,-.02,1.46),shR=(-.44,-.02,1.46),elL=(.84,.04,1.12),elR=(-.86,.06,1.12),haL=hL,haR=hR)
    o,d=orc(n,J,face='grin',jaw=.25,tusk='B',paint='hand',mantle=False,braids=0,maneL=.9,belly=.86,hs=1.2,skinm=GREEN(3),split=True,hands={'R':('grip',(0,0,1),(-1,.25,0),.045),'L':('open',(.2,-.5,.85),(0,.6,1))});F=d['F']
    # headdress: the skull of something that lost an argument, feathers behind it
    K=Fr(F(0,.09,.36),F.R@rot('x',-14),F.s*.6);h_=[];skull(h_,K,.62);fm=featherm('#1f8a80','#c8361c','#f2e2b4');fe=[]
    for i in range(9): a=(i-4)*.3;fe.append((K(.34*math.sin(a),.34,.12),K.R@V(math.sin(a)*1.1,.75,.95-.25*abs(a)),K.R@V(0,-1,.4),.66-.05*abs(i-4),.085,-.12))
    h_.append(feathers('plume',fe,fm,3,.02));o+=tagname(h_,n,'head')
    # cloak in three rows, longest behind
    c=[];rows=((.45,1.6,.46,.11),(.5,1.4,.5,.115),(.53,1.17,.58,.12))
    for r_,(R_,z,L,W) in enumerate(rows):
        m=15+2*r_
        for i in range(m): a=-.62+(math.pi+1.24)*i/(m-1);u=V(math.cos(a),math.sin(a)*.8,0);bk=max(0,math.sin(a));c.append((V(0,.04,z+.03*math.cos(2*a))+u*(R_+.08*abs(math.cos(a))),u*.42+V(0,0,-1),u,L*(1+.45*bk*(r_==2)),W,.1))
    o+=tagname([feathers('cloak',c,featherm('#1d6f70','#144650','#e0702a',.66),7,.022)],n,'torso')
    # bones round the neck
    bn=S(.009);ro=[spl([V(.3*math.cos(a)*1.02,-.02+.4*math.sin(a)-.05,1.42+.17*math.sin(a)) for a in np.linspace(-3.3,.16,9)],50)]
    for i in range(7): p=ro[0][6+i*6];bn.cone(p+V(0,-.03,.02),p+V(0,-.06,-.17-.05*(i==3)),.036,.01,k=.004)
    bn.disp(lambda p:fbm(p,14,2,2)*.004,'nb');o+=tagname([bn.mesh('fangs',bone()),rope('cord',ro,.02,ropem())],n,'torso')
    # staff: a crooked branch, a claw of bones, green fire, charms
    x,y=hR[0],hR[1];w=S(.011);zt=2.12;w.tube([(x+.02,y,.02),(x-.03,y+.02,.55),(x,y,1.1),(x+.04,y,1.65),(x,y,zt)],[.055,.05,.05,.055,.085],30);w.tube([(x+.03,y,1.5),(x+.14,y-.05,1.68),(x+.13,y-.06,1.86)],[.04,.032,.015],10,k=.03);w.disp(lambda p:fbm(p,(9,9,3),4,1)*.018+ridge(p,(14,14,4),2,1)*.005,'st');W=[w.mesh('staff',wood(2,'#7a4e2c','#33200f'))]
    q=S(.01);[q.tube([(x+math.cos(a)*.05,y+math.sin(a)*.05,zt-.06),(x+math.cos(a)*.19,y+math.sin(a)*.19,zt+.07),(x+math.cos(a)*.2,y+math.sin(a)*.2,zt+.26),(x+math.cos(a)*.1,y+math.sin(a)*.1,zt+.4)],[.042,.045,.035,.008],14) for a in (.3,1.87,3.44,5.01)];q.disp(lambda p:fbm(p,12,2,3)*.006,'cl');W.append(q.mesh('claw',bone()))
    W.append(rope('bind',[[V(x+.075*math.cos(a),y+.075*math.sin(a),z+.006*a) for a in np.linspace(0,19,60)] for z in (1.9,1.32)],.02,ropem()));W.append(feathers('charm',[(V(x+s*.05,y-.07,1.9),V(s*.35,-.25,-1),V(0,-1,0),.4,.07,.08) for s in (-1,0,1)],fm,9,.018))
    fire=V(x,y,zt+.08);o+=tagname(W,n,'weapon')+tagname([hflame('fl',fire,.62,.15,31)],n,'fire');ps=hL+V(.02,-.1,.16);o+=tagname([hflame('pf',ps,.36,.1,33)],n,'palm')
    return place(o,pos,rt,sc,dict(joints(d),fire=fire+V(0,0,.2),ember=ps+V(0,0,.15)))
