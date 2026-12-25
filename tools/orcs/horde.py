from camp import *
"""the horde: every asset is a function (pos, rot in degrees or 3x3, pose, scale) -> (objects, info); see README.txt"""
def place(o,pos=(0,0,0),rt=0.,sc=1.,info={}):
    R=rt if hasattr(rt,'shape') else rot('z',rt);group(o,pos,R,sc);T=lambda p:V(pos)+R@(V(p)*sc);return o,{k:T(v) for k,v in info.items()}
def tagname(o,pre,part):
    for x in o: x.name=f'{pre}.{part}.{x.name}'
    return o
def joints(d): j=d['j'];return dict(neck=d['F'](0,.16,-.12),head=d['F'].o,**{f'{n}_{s.lower()}':j[k+s] for s in 'LR' for n,k in (('shoulder','sh'),('elbow','el'),('grip','ha'),('hip','hp'),('knee','kn'),('foot','ft'))})
REDP=('#c42a14','#5a1008')
def cleaver_big(name,c,ax,edge,k=1.22):
    o=cleaver_wpn(name,(0,0,0),(0,0,1),(0,-1,0),blade());ax=nrm(ax);e=nrm(V(edge)-ax*np.dot(V(edge),ax));R=np.stack([np.cross(-e,ax),-e,ax],1);group(o,c,R,k);return o
def raider(pos=(0,0,0),rt=0.,pose='rest',sc=1.):
    if pose=='rest':
        hR=V(-.9,-.32,.98);ax=nrm(V(-.42,-.3,.86));hL=V(.82,-.42,.98);Rd=eul(-4,0,14)
        J=dict(pel=(0,.08,.74),che=(0,-.04,1.2),hd=(0,-.36,1.5),hr=eul(-8),shL=(.48,-.02,1.42),shR=(-.48,-.02,1.42),elL=(.86,.02,1.12),haL=hL,elR=(-.88,.08,1.1),haR=hR,ftL=(.36,.0,.09),ftR=(-.36,.0,.09),knL=(.33,-.12,.42),knR=(-.33,-.12,.42))
        H={'R':('grip',ax,(-1,.1,.1),.045),'L':('grip',(0,0,1),(0,1,0),.035)}
    else:
        ax=nrm(V(-.42,.2,.9));hR=V(-.8,-.22,2.02);hL=V(.7,-.66,.98);Rd=eul(-10,3,16)
        J=dict(pel=(0,.1,.72),che=(.02,-.1,1.18),hd=(-.02,-.42,1.46),hr=eul(-7,3,-6),shL=(.48,-.14,1.36),shR=(-.46,-.02,1.44),elL=(.84,-.32,1.1),haL=hL,elR=(-.88,.02,1.56),haR=hR,knL=(.3,-.3,.42),ftL=(.36,-.36,.09),knR=(-.3,.12,.36),ftR=(-.36,.42,.12))
        H={'R':('grip',ax,(-.3,.6,-.4),.045),'L':('grip',(0,0,1),(0,1,0),.035)}
    o,d=orc('raider',J,face='grin' if pose=='rest' else 'roar',jaw=0 if pose=='rest' else .8,tusk='L',paint='band',hands=H,skinm=GREEN(0),maneL=1.35,hs=1.27,split=True)
    o+=tagname(cleaver_big('clv',hR,ax,(-1,-.1,-.4) if pose=='rest' else (.35,-1,.1)),'raider','weapon');dp=hL+Rd@V(.05,-.17,-.1);o+=tagname(door('door',dp,Rd,REDP),'raider','shield')
    return place(o,pos,rt,sc,dict(joints(d),blade=hR+ax*.9,shield=dp))

def tusker(pos=(0,0,0),rt=0.,pose='rest',sc=1.):
    o,i=beast(GREEN(1),RED,True,pose in('rest','fire'),'#b8240f')
    if pose=='fire':   # the arm has swung up over the driver, the burning load is on its way
        p=i['catapult'];R=rot('x',58);C=[x for x in o if x.name.split('.')[1]=='catapult'];group(C,p-R@p,R);i['fire']=p+R@(i['fire']-p)+V(0,-1.5,1.);group([x for x in C if 'potfire' in x.name],(0,-1.5,1.))
    return place(o,pos,rt,sc,i)
def runestones(R,col=(1,.09,.006),n=10,seed=0,pw=2.2):
    """ring of standing stones with glowing marks; stays on the ground when the building flies"""
    b=S(.022);rg=np.random.default_rng(seed);P=[];r=[]
    for i in range(n):
        a=(i+.5)/n*6.283;u=V(math.cos(a),math.sin(a),0);t=V(-u[1],u[0],0);hh=rg.uniform(.6,.85)*(1.25 if i%5==0 else 1);tl=rg.normal()*.1;c=u*R;B=np.stack([t,u,V(0,0,1)],1)@rot('y',math.degrees(tl))@rot('x',rg.normal()*5)
        b.box(c+B@V(0,0,hh*.42),(.27,.17,hh*.55),B,rd=.06,k=.05);b.box(c+B@V(.05,0,hh*.9),(.16,.13,hh*.18),B@rot('y',24),rd=.05,k=.08);b.box(c+t*.28+V(0,0,.05),(.12,.1,.12),B@rot('y',30),rd=.04,k=.03)
        for s_ in (1,-1):   # mark on both faces
            q=lambda x,z:c+B@V(x,s_*.182,z*hh);k=i%3
            L=[[q(z_*.12,.76),q(z_*.13,.6),q(z_*.08,.47),q(z_*.02,.42)] for z_ in (1,-1)] if k==0 else [[q(-.1,.4),q(0,.55),q(.1,.4)],[q(-.1,.58),q(0,.73),q(.1,.58)]] if k==1 else [[q(.09*math.cos(w),.55+.12*math.sin(w)) for w in np.linspace(0,6.28,10)],[q(-.02,.55),q(.02,.55)]]
            P+=L;r+=[.026]*len(L)
    b.disp(lambda p:fbm(p,4,4,3)*.03+ridge(p,(3,3,5),3,1)*.02,'rs');return [b.mesh('stones',rock('#7a7268','#38322c',.6)),tubemesh('marks',P,r,emit(col,pw),6)]
def camp_clod(R,depth,seed): 
    c=clod(R,depth,seed);c.name='clod';return c
def base(pre,R,seed,on_clod,runes,depth=1.1,n=10):
    o=[]
    if on_clod: o.append(camp_clod(R,depth,seed));o[-1].name=f'{pre}.clod.rock'
    if runes: o+=tagname(runestones(R+.5,seed=seed,n=n),pre,'runes')
    return o
def great_hall(pos=(0,0,0),rt=0.,pose='-',sc=1.,on_clod=True,runes=True):
    o,L=hall();n='great_hall'
    for x in o:
        k=x.name;x.name=f"{n}.{'flag' if k in('pen',) else 'fire' if k.startswith(('forgef','torch','chimf','coals')) else 'banner' if 'ban' in k else 'body'}.{k}"
    o+=base(n,4.35,1,on_clod,runes,1.3,14);I=dict(fire1=L['forge'],fire2=L['chim'],fire3=L['front'],smoke=L['chim'],door=L['front'])
    return place(o,pos,rt,sc,I)

# ------------------------------------------------------------------ goblin family
def gobhead(b,bn,mt,F,face='grin',jaw=0.):
    E=lambda c,r,R=None,k=.04,m='u':b.ell(F(*c),V(r)*F.s,F.R if R is None else F.R@R,k=k*F.s,m=m);T=lambda P,r,k=.02,m='u',n=14:b.tube(F.pts(P),np.array(r)*F.s,n,k=k*F.s,m=m);D=lambda P,w,a:b.dent(F.pts(P),w*F.s,a*F.s);M=lambda nm,P,r,w=.03:b.mtube(nm,F.pts(P),np.array(r)*F.s,w*F.s)
    E((0,.05,.07),(.22,.22,.17));E((0,-.07,-.05),(.2,.16,.13));E((0,-.1,-.17-jaw*.07),(.14,.13,.07),k=.05);T([(0,-.16,-.19-jaw*.07),(0,-.235,-.235-jaw*.08)],[.06,.035],k=.05)
    for s in (1,-1):
        r=.088 if s>0 else .07;E((s*.092,-.2,.05),(r,.06,r*.95),k=.02,m='s');T([(s*.02,-.225,.1+.02*(s>0)),(s*.09,-.235,.15),(s*.18,-.17,.13-.02*(s<0))],[.025,.032,.024],k=.03);T([(s*.02,-.21,-.01),(s*.09,-.225,-.035),(s*.17,-.17,.0)],[.018,.024,.018],k=.02)
        ear=[(s*.17,.02,.03),(s*.36,.05,.13),(s*.58,.1,.17),(s*.82,.17,.07)];R_=rot('z',s*14)@rot('y',s*-12);T(ear,[.06,.085,.075,.012],k=.05);E((s*.44,.075,.12),(.27,.04,.135),R_,k=.05);E((s*.44,.02,.12),(.21,.045,.085),R_,k=.03,m='s');M('warm',[(s*.36,.03,.13),(s*.6,.08,.15)],[.07,.05],.05);E((s*.6,.1,.0),(.045,.09,.05),k=.015,m='s')
        D([(s*.05,-.24,-.04),(s*.12,-.2,-.09),(s*.15,-.14,-.14)],.014,.014)
        if s>0: mt.tor(F(s*.5,.07,.0),F.R@V(1,.2,.4),.06*F.s,.013*F.s)
    T([(0,-.19,.05),(0,-.33,.055),(0,-.46,-.01),(0,-.5,-.11)],[.045,.06,.075,.055],k=.04);M('warm',[(0,-.42,.02),(0,-.5,-.1)],[.06,.08],.05)
    for s in (1,-1): E((s*.03,-.485,-.14),(.018,.02,.025),k=.01,m='s');E((s*.062,-.42,-.03),(.035,.045,.04),k=.025)
    D([(-.05,-.38,.115),(.05,-.38,.115)],.01,.01);D([(-.05,-.31,.115),(.05,-.31,.115)],.01,.01)
    L=[(-.18,-.1,-.05),(-.11,-.19,-.12),(0,-.235,-.14),(.11,-.19,-.12),(.18,-.1,-.05)];g=.022+.045*jaw
    T([V(p)*V(1,1.05,1)-V(0,0,jaw*.02) for p in L],[.012,g,g*1.2,g,.012],k=.014,m='s')
    if jaw>.3: E((0,-.16,-.15),(.1,.1,.05),k=.02,m='s')
    M('warm',L,[.03]*5,.02);u=F.R@V(0,0,1)
    for i,x in enumerate((-.12,-.07,-.018,.04,.1)):
        p=F(x,-.232+abs(x)*.42,-.115+abs(x)*.25);l=(.03,.045,.062,.03,.05)[i]*F.s;bn.tube([p,p-u*l],[.016*F.s,(.013 if i==2 else .005)*F.s],3,k=0)
    for i,x in enumerate((-.09,.075)): p=F(x,-.225+abs(x)*.42,-.165-jaw*.05);bn.tube([p,p+u*.05*F.s],[.015*F.s,.004*F.s],3,k=0)
    return [(F(s*.092,-.175,.05),(.079 if s>0 else .061)*F.s) for s in (1,-1)]
def gob(name,J,H,sk_,jaw=0.,look=(0,-1,0),hs=1.25,belly=1.,vest='#b8240f',vox=.007):
    b=S(vox);nl=S(.006);bn=S(.005);mt=S(.005);o=[]
    j=dict(pel=(0,.03,.42),che=(0,-.01,.68),hd=(0,-.14,.98),hr=eul(-10),shL=(.2,0,.76),shR=(-.2,0,.76),elL=(.38,.06,.58),elR=(-.38,.06,.58),haL=(.4,-.22,.5),haR=(-.4,-.22,.5),hpL=(.1,.03,.38),hpR=(-.1,.03,.38),knL=(.17,-.09,.23),knR=(-.17,-.09,.23),ftL=(.18,.03,.06),ftR=(-.18,.03,.06),toL=(.25,-1,0),toR=(-.25,-1,0));j.update(J);j={k:V(v) if k!='hr' else v for k,v in j.items()}
    P,C=j['pel'],j['che'];up=nrm(C-P);X=nrm(j['shL']-j['shR']);Y=nrm(np.cross(up,X));Z=np.cross(X,Y);B=np.stack([X,Y,Z],1);F=Fr(j['hd'],j['hr'],hs);b.tag='torso';b.ell(P,(.15,.14,.12),B,k=.05);b.ell(P*.6+C*.4-Y*.05*belly,V(.18,.17,.17)*belly,B,k=.07);b.ell(C,(.18,.14,.16),B,k=.08);b.cone(C+Z*.08,F(0,.1,-.08),.085,.085,k=.06)
    for s,k in ((1,'L'),(-1,'R')):
        a,e,hd=j['sh'+k],j['el'+k],j['ha'+k];fd=nrm(hd-e);b.tag='arm_'+k.lower();b.ell(a,.085,k=.04);b.cone(a,e,.068,.055,k=.03);b.ell(a*.5+e*.5,(.066,.066,.09),frame_to(e-a),k=.03);b.tag=nl.tag='hand_'+k.lower();b.ell(e,.062,k=.02);b.cone(e,hd-fd*.08,.058,.055,k=.03);b.ell(e+fd*.09,(.08,.075,.11),frame_to(fd),k=.03)
        hh=H.get(k,('open',(0,-.3,-1),(s*1.,0,0)))
        if hh[0]=='grip': grip(b,nl,hd,hh[1],hh[2],hh[3],side=hh[4] if len(hh)>4 else s,s=.66,wr=hd-fd*.08)
        else: openhand(b,nl,hd,hh[1],hh[2],side=s,s=.68)
        b.tag=nl.tag='leg_'+k.lower();h_,kn,ft=j['hp'+k],j['kn'+k],j['ft'+k];to=nrm(j['to'+k]);b.cone(h_,kn,.088,.062,k=.04);b.ell(kn,.065,k=.02);b.cone(kn,ft+V(0,0,.03),.058,.05,k=.03);RT=np.stack([np.cross(V(0,0,1),-to),-to,V(0,0,1)],1);b.ell(ft+to*.08-V(0,0,.01),(.08,.16,.05),RT,k=.03)
        for i in range(3): p=ft+to*(.21-.02*abs(i-1))+RT[:,0]*(i-1)*.055-V(0,0,.015);b.ell(p,(.036,.055,.035),RT,k=.012);nl.ell(p+to*.045+V(0,0,.014),(.02,.026,.011),RT@rot('x',15))
        b.mtube('dirt',[kn,ft,ft+to*.2],[.02,.09,.08],.08)
    b.tag='head';eyes=gobhead(b,bn,mt,F,jaw=jaw);b.disp(lambda p:fbm(p,9,3,3)*.005+ridge(p,22,2,9)*.0018,'gb')
    o+=parts(b,name,sk_,gap=.03)+parts(nl,name,bone('#6b5a40','#241509'),True,'nails');o.append(bn.mesh(f'{name}.head.teeth',bone('#e6d6a0')));o.append(mt.mesh(f'{name}.head.ring',brass()))
    for i,(c,r) in enumerate(eyes): o.append(eyeball(f'{name}.head.eye{i}',c,r,F.R@nrm(V(look)+V((-.22 if i==0 else .18),0,0)),eye('#ffd21f',.9)))
    # ragged red vest, rope belt, scarf
    v=S(.008);v.cone(C+Z*.07,P-Z*.02,.185,.2*belly,k=.05);v.ell(P*.6+C*.4-Y*.055*belly,V(.2,.195,.19)*belly,B,k=.06);v.cone(P,P-Z*.14,.2,.225,k=.03);v.op('s',f_ell(P-Z*.3,(.24,.24,.21),B),.01,sig='vb%s'%P.round(3));v.box(C-Y*.22+Z*.05,(.05,.12,.2),B@rot('y',8),rd=.03,k=.02,m='s')
    for i in range(9): a=i*.7+.2;v.cone(P-Z*.23+(X*math.cos(a)+Y*math.sin(a))*.2,P-Z*.1+(X*math.cos(a)+Y*math.sin(a))*.24,.05,.006,k=.01,m='s')
    v.disp(lambda p:fbm(p,8,4,3)*.012,'v');o.append(v.mesh(f'{name}.torso.vest',cloth(vest,'#5a120a',1.5)));t=np.linspace(0,6.283,50);q=np.array([P+Z*.07+(X*math.cos(a)+Y*math.sin(a))*.26 for a in t]);o.append(rope(f'{name}.torso.belt',[proj(v,q,.012)[0]],.017,ropem()))
    return o,dict(j=j,F=F,B=B)
def fork(name,c,ax,L=1.55):
    ax=nrm(ax);w=S(.008);w.tube([V(c)-ax*.42,V(c),V(c)+ax*(L-.72)],[.03,.027,.033],10);w.disp(lambda p:fbm(p,(9,9,9),3,2)*.008,'w');t=V(c)+ax*(L-.75);x=nrm(np.cross(ax,V(0,1,0)));m=S(.007);m.cone(t-ax*.06,t+ax*.1,.045,.035);m.tube([t+ax*.08-x*.2,t+ax*.06,t+ax*.08+x*.2],[.036,.045,.036],10,k=.01)
    for s,l in ((-1,.5),(0,.44),(1,.36)): m.tube([t+ax*.08+x*s*.2,t+ax*.25+x*s*.22,t+ax*(.08+l)+x*s*.2],[.036,.032,.006],10,k=.01)
    m.disp(lambda p:fbm(p,14,3,1)*.004,'m');return [w.mesh(name+'h',wood(2,'#8a5a30','#4a2a14')),m.mesh(name+'t',blade())]
def pan(name,F):
    b=S(.007);ax=F.R@nrm(V(.12,.18,1));c=F(0,.045,.115);s=F.s;rev(b,c,ax,[(.262*s,0),(.255*s,.1*s),(.235*s,.2*s),(.2*s,.225*s),(0,.23*s)],[.018,.013,.013,.015,.013],n=16);b.tube([V(c)+F.R@V(.05,.24,.05)*s,V(c)+F.R@V(.09,.42,.1)*s,V(c)+F.R@V(.13,.62,.22)*s],[.028,.022,.034],10,k=.02);b.ell(V(c)+F.R@V(.13,.61,.215)*s,.016*s,k=.01,m='s');b.dent([V(c)+F.R@V(-.1,-.2,.12)*s],.06,.03);b.disp(lambda p:fbm(p,9,3,1)*.007,'p');return b.mesh(name,iron('#6e6a66',.42,9))
def gj(d): return joints(d)
GOB=lambda i=0:skin(*[('#7fa02c','#a08a30','#4a6a1e'),('#8aa040','#a87c34','#56682a')][i],'#e6dcc0','#b0503a')
def goblin(pos=(0,0,0),rt=0.,pose='rest',sc=1.):
    if pose=='rest': J={};hR=V(-.42,-.2,.55);ax=nrm(V(-.16,-.1,1));J=dict(haR=hR,elR=(-.42,.08,.6),elL=(.4,.05,.56),haL=(.46,-.14,.4));H={'R':('grip',ax,(-1,.3,0),.03),'L':('open',(.2,-.3,-1),(1,.3,0))};jw=.2
    else: hR=V(-.5,-.24,.62);ax=nrm(V(-.22,-1,.1));J=dict(pel=(0,.1,.42),che=(0,-.04,.66),hd=(0,-.26,.92),hr=eul(-4,0,-6),shL=(.2,-.06,.73),shR=(-.2,0,.76),elR=(-.44,.1,.7),haR=hR,elL=(.42,.1,.6),haL=(.62,.2,.42),knL=(.14,-.2,.32),ftL=(.16,-.34,.2),knR=(-.14,.08,.22),ftR=(-.16,.34,.12));H={'R':('grip',ax,(-.4,0,1),.03),'L':('open',(.6,.5,-.6),(.3,.6,.7))};jw=1.
    o,d=gob('goblin',J,H,GOB(0),jaw=jw);o+=tagname(fork('fork',hR,ax),'goblin','weapon');o.append(pan('goblin.head.pan',d['F']));return place(o,pos,rt,sc,gj(d))
def coinmesh(name,PT,seed=0,r=(.05,.066)):
    rg=np.random.default_rng(seed);VS=[];QS=[];m=14;a=np.arange(m)/m*6.2832;prof=[(0.001,.55),(.74,.55),(.8,1),(1,.7),(1,-.7),(.8,-1),(.74,-.55),(.001,-.55)];C=np.concatenate([np.stack([np.cos(a)*q,np.sin(a)*q,np.full(m,z*.17)],1) for q,z in prof]);i,j=np.meshgrid(np.arange(7),np.arange(m),indexing='ij');q=np.stack([i*m+j,i*m+(j+1)%m,(i+1)*m+(j+1)%m,(i+1)*m+j],-1).reshape(-1,4)[:,::-1]
    for k,(x,y,z,t) in enumerate(PT): VS.append(V(x,y,z)+(C*rg.uniform(*r))@(eul(rg.normal()*t,rg.normal()*t,rg.random()*360).T));QS.append(q+k*len(C))
    n=NT('coin');mt=n.bsdf(n.mix(n.noise(9,4),h('#ffd650'),h('#dba024')),.27,metal=.85);return mkmesh(name,np.vstack(VS),np.vstack(QS),mt,smooth=False)
def runner(pos=(0,0,0),rt=0.,pose='rest',sc=1.):
    run=pose!='rest';hL=V(.24,-.16,.86);hR=V(-.24,-.16,.86);c=V(0,.82,1.02) if not run else V(.02,.8,1.12);r=.74
    J=dict(pel=(0,.06,.42),che=(0,-.08,.66),hd=(0,-.32,.9),hr=eul(-10,0,0),shL=(.2,-.06,.74),shR=(-.2,-.06,.74),elL=(.42,-.2,.66),elR=(-.42,-.2,.66),haL=hL,haR=hR)
    if run: J.update(hr=eul(-14,8,10),knL=(.15,-.24,.36),ftL=(.17,-.44,.24),knR=(-.13,.1,.24),ftR=(-.15,.4,.16))
    H={'L':('grip',(-.5,-.2,.8),(.2,-1,.1),.045),'R':('grip',(.5,-.2,.8),(-.2,-1,.1),.045)};n='runner';o,d=gob(n,J,H,GOB(1),jaw=.9 if run else .1,look=(.25 if run else 0,-1,.05),vest='#5a4a6a');F=d['F']
    q=[];sack(q,c,r);q[0].data.materials[0]=cloth('#c08a4a','#7a4a22',.8);bs=S(.02);bs.ell(c,(r,r*.9,r*1.05),k=.1);bs.ell(c-V(0,0,r*.45),(r*1.08,r*.95,r*.65),k=.15);pt=S(.012)
    for u,w_,sz in (((.75,-.2,.35),12,.17),((-.7,.3,-.1),-20,.2),((.3,.8,.2),5,.22)): p,N=proj(bs,np.array([c+V(u)*r]),.0);R=np.stack([nrm(np.cross(V(0,0,1),N[0])),nrm(np.cross(N[0],np.cross(V(0,0,1),N[0]))),N[0]],1)@rot('z',w_);pt.box(p[0],(sz,sz*.85,.02),R,rd=.012);[pt.cone(p[0]+R@V(a*sz*.8,b*sz*.95,.02),p[0]+R@V(a*sz*.8,b*sz*.6,.03),.012) for a in (-1,-.4,.3,.9) for b in (1,-1)]
    pt.op('i',f_ell(c-V(0,0,.12*r),(r*1.13,r*1.0,r*1.13)),.02,sig='pi');pt.disp(lambda p:fbm(p,8,3,1)*.01,'p');q.append(pt.mesh('patch',cloth('#b8240f','#5a120a',1.2)));rg=np.random.default_rng(5);tp=c+V(0,-.12*r-.02,r*1.72)
    q.append(coinmesh('coins',[(*(tp+rg.normal(size=3)*V(.17,.17,.0)*1.05+V(0,0,.1*rg.random()+.08)),40) for _ in range(110)],3,(.07,.085)));RP=[]
    for s,hd in ((1,hL),(-1,hR)): RP.append(spl([hd+V(0,-.05,-.12),hd,hd+V(s*.02,.2,.16),c+V(s*.24,-.35*r,r*.98),c+V(0,-.06,r*1.35)],26))
    from mathutils.bvhtree import BVHTree
    from mathutils import Vector
    me=q[0].data;tr_=BVHTree.FromPolygons([v.co[:] for v in me.vertices],[p.vertices[:] for p in me.polygons])
    def out_(P):   # lift strap points that sank into the bag onto its surface
        P=np.array(P)
        for i in range(6,len(P)):
            l_,n_,_,d_=tr_.find_nearest(Vector(P[i].tolist()));k_=(Vector(P[i].tolist())-l_).dot(n_)
            if k_<.03: P[i]=np.array(l_+n_*.03)
        P[1:-1]=(P[:-2]+2*P[1:-1]+P[2:])/4;return P
    q.append(rope('straps',[out_(spl(p,60)) for p in RP],.035,ropem()));o+=tagname(q,n,'bag');m=S(.007);t=np.linspace(0,6.283,40)   # red headscarf with knot
    m.ell(F(0,.055,.13),V(.24,.24,.15)*F.s,F.R,k=.02);m.op('s',f_box(F(0,0,-.02),V(.4,.4,.11)*F.s,F.R@rot('x',-10),.01),.01,sig='sc%s'%F.o.round(3));m.tube(F.pts([(0,.28,.1),(.08,.4,.08),(.12,.5,-.04)]),V(.04,.05,.01)*F.s,8,k=.02);m.tube(F.pts([(0,.28,.1),(-.06,.42,.12),(-.12,.55,.06)]),V(.04,.05,.01)*F.s,8,k=.02);m.disp(lambda p:fbm(p,9,3,2)*.01,'m');o.append(m.mesh(n+'.head.scarf',cloth('#c42a14','#6a130a',1.6)))
    return place(o,pos,rt,sc,dict(gj(d),bag=c))
# ------------------------------------------------------------------ potter and labourer
def jar(name,c,s=1.,ax=(0,0,1),lit=True,seed=0):
    b=S(.008*max(1,s));c=V(c);ax=nrm(ax);rev(b,c,ax,[(0,-.16*s),(.09*s,-.155*s),(.165*s,-.03*s),(.155*s,.07*s),(.085*s,.15*s),(.08*s,.19*s),(.115*s,.225*s)],[.02,.02,.018,.018,.018,.018,.022],n=20);b.disp(lambda p:fbm(p,9,3,seed)*.007,'j%d'%seed);b.mask('red',lambda P:np.abs((P-c)@ax-.03*s)-.045*s,.01);o=[b.mesh(name,potm())]
    if lit: o.append(flame(name+'f',c+ax*.17*s,.42*s,.085*s,40+seed))
    return o
@memo
def potm():
    n=NT('pot');g=n.noise(5,6,.65);col=n.mix(n.mr(g,.35,.68),h('#d8743a'),h('#a34a1e'));col=n.mix(n.mr(n.attr('red'),.3,.6),col,h('#f0dcb0'));col=n.mix(n.mr(n.noise(8,6,.7),.55,.72,0,.7),col,h('#2c150b'));return n.bsdf(col,.6,n.bump(g,.4,.02))
def potter(pos=(0,0,0),rt=0.,pose='rest',sc=1.):
    n='potter';act=pose!='rest';hR=V(-.88,-.34,1.12) if not act else V(-.82,.05,2.02);hL=V(.78,-.34,.9) if not act else V(.95,-.7,1.35)
    J=dict(pel=(0,.02,.8),che=(0,-.04,1.26),hd=(0,-.34,1.6),hr=eul(-8),shL=(.43,-.02,1.48),shR=(-.43,-.02,1.48),elL=(.8,.05,1.12),elR=(-.82,.08,1.1),haL=hL,haR=hR)
    if act: J.update(elR=(-.86,.16,1.58),elL=(.8,-.3,1.3),che=(-.03,.02,1.26),hr=eul(-12,4,-10),knL=(.32,-.3,.44),ftL=(.36,-.42,.09),knR=(-.32,.12,.4),ftR=(-.38,.36,.1))
    o,d=orc(n,J,face='grin' if not act else 'roar',jaw=.7*act,tusk='B',paint='none',mantle=False,braids=0,maneL=.55,belly=.82,hs=1.16,skinm=GREEN(3),split=True,hands={'R':('open',(-.1,-.25,1),(-1,.25,-.1)),'L':('open',(.3,-.9,-.3) if not act else (.2,-1,.2),(.5,0,1))});F=d['F']
    jc=hR+V(.0,-.1,.27);o+=tagname(jar('jar',jc,1.26,seed=1),n,'jar');w=S(.012);T=V(0,.5,1.35);q=[]
    for s in (1,-1): w.tube([T+V(s*.56,-.02,-.72),T+V(s*.58,0,0),T+V(s*.6,.02,.86)],[.05,.045,.04],8)
    for z in (-.55,.08,.72): w.tube([T+V(-.7,.0,z),T+V(.7,.0,z)],[.042,.042],4);w.tube([T+V(-.66,.34,z-.03),T+V(.66,.34,z-.03)],[.035,.035],4) if z<.5 else 0
    for z in (-.55,.08): [w.box(T+V(0,.05+.1*i,z+.01),(.66,.045,.022),rot('y',(i%2)*1.5),rd=.01) for i in range(4)];[w.tube([T+V(s*.6,0,z),T+V(s*.6,.36,z-.03)],[.035,.035],4) for s in (1,-1)]
    w.disp(lambda p:fbm(p,(6,6,6),4,2)*.012,'w');q.append(w.mesh('rack',wood(0,'#8a5a30','#4a2a14')))
    for i,(x,z) in enumerate(((-.42,-.32),(0,-.3),(.42,-.33),(-.42,.31),(0,.33),(.42,.3))): q+=jar('j%d'%i,T+V(x,.17,z),1.12,(0.05*(i%3-1),0,1),i!=1,10+i)
    q.append(rope('rrope',[spl([T+V(s*.58,0,.55),V(s*.34,-.26,1.6),V(s*.34,-.36,1.2),V(s*.5,-.05,.95),T+V(s*.57,0,-.4)],30) for s in (1,-1)]+[[T+V(s*.59+.06*math.cos(a),.06*math.sin(a),z+.004*a) for a in np.linspace(0,18,50)] for s in (1,-1) for z in (.04,.68)],.028,ropem()));o+=tagname(q,n,'rack')
    # red hood and scarf over soot
    m=S(.01);m.cone(F(0,.12,-.3),F(0,.08,-.17),.4*F.s,.3*F.s,k=.03);m.op('s',f_ell(F(0,-.15,-.05),V(.25,.3,.24)*F.s,F.R),.03,sig='h%s'%F.o.round(3));m.tube(F.pts([(0,.3,-.2),(.1,.45,-.35),(.14,.5,-.6)]),V(.08,.09,.03)*F.s,8,k=.04);m.disp(lambda p:ridge(p,(5,5,9),3,3)*.022,'m');o.append(m.mesh(n+'.torso.scarf',cloth('#c42a14','#6a130a',1.2)))
    return place(o,pos,rt,sc,dict(joints(d),jar=jc,ember=jc+V(0,0,.4),ember1=T+V(0,.2,1.0)))
def labourer_(pos=(0,0,0),rt=0.,pose='rest',sc=1.):
    n='labourer';act=pose!='rest';o=[]
    if act: hR=V(-.5,.02,2.02);ax=nrm(V(.1,.55,.83));hL=V(.12,-.02,1.95);H={'R':('grip',ax,(-1,.1,.1),.04),'L':('open',(-.3,-.2,1),(.7,-.5,.2))};J=dict(pel=(0,.04,.76),che=(0,.02,1.22),hd=(.0,-.32,1.46),hr=eul(-6,0,0),shL=(.45,-.04,1.42),shR=(-.45,-.04,1.42),elL=(.62,-.22,1.72),elR=(-.82,-.02,1.62),haR=hR,haL=(.62,-.62,1.55),knL=(.32,-.26,.44),ftL=(.38,-.3,.09),knR=(-.3,.06,.4),ftR=(-.38,.3,.1))
    else: hR=V(-.88,-.34,.9);ax=nrm(V(-.22,-.2,.95));hL=V(.46,-.36,1.5);sa=nrm(V(-.05,.5,.8));H={'R':('grip',ax,(-1,.2,.1),.04),'L':('grip',sa,(.7,-.6,.2),.055)};J=dict(pel=(0,.08,.72),che=(0,-.06,1.14),hd=(-.04,-.4,1.42),hr=eul(-8,-3,-4),shL=(.45,-.04,1.34),shR=(-.45,-.04,1.34),elL=(.8,-.28,1.2),haL=hL,elR=(-.84,.06,1.02),haR=hR)
    o,d=orc(n,J,face='grin',tusk='B',paint='none',mantle=False,braids=1,maneL=.7,belly=1.15,skinm=GREEN(3),hands=H,hs=1.26,fur_tip='#a07a48',look=(.05,-1,0),split=True)
    c=V(.34,.52,1.42) if not act else V(.2,.6,1.2);q=[];sack(q,c,.5);q[0].data.materials[0]=cloth('#c89a5a','#7a5228',1.);q.append(nuggets('sackn',[c+V(x*1.2,-.1+y,.99) for x,y in ((0,0),(.12,.04),(-.11,.05),(.03,-.1),(0,.12),(-.08,-.08))],.1,4,.011));s=S(.012)
    if not act: s.tube([c+V(0,-.02,.72),c+V(.05,-.3,.62),hL+sa*.3,hL,hL-sa*.26],[.1,.075,.066,.062,.066],16);s.ell(hL-sa*.3,(.115,.115,.1),frame_to(sa),k=.03);[s.tube([hL-sa*.36,hL-sa*.46+V(q_*.05,0,0),hL-sa*.6+V(q_*.11,-.02,0)],[.05,.05,.035],8) for q_ in (1,-1)]
    else: s.tube([c+V(-.2,-.1,.5),V(-.2,-.32,1.5),V(.1,-.4,1.1),V(.46,.1,.95)],[.05,.045,.045,.05],14)
    s.disp(lambda p:fbm(p,9,3,1)*.012,'q');q.append(s.mesh('strap',cloth('#c89a5a','#7a5228',1.)));o+=tagname(q,n,'sack')
    w=S(.009);w.tube([hR-ax*.55,hR,hR+ax*.8],[.045,.04,.05],10);w.disp(lambda p:fbm(p,9,3,2)*.01,'w');t=hR+ax*.77;y=nrm(np.cross(ax,V(0,1,0)) if not act else np.cross(ax,V(1,0,0)));m=S(.008);m.tube([t+y*.62-ax*.22,t+y*.32-ax*.02,t,t-y*.32-ax*.02,t-y*.6-ax*.22],[.008,.055,.075,.06,.014],20);m.box(t,(.065,.085,.1),frame_to(ax),rd=.015,k=.02);m.disp(lambda p:fbm(p,10,3,2)*.008,'p');o+=tagname([w.mesh('pickh',wood(2,'#8a5a30','#4a2a14')),m.mesh('pick',blade())],n,'pick')
    F=d['F'];k=S(.008);k.ell(F(0,.05,.16),V(.25,.27,.15)*F.s,F.R,k=.02);k.op('s',f_box(F(0,0,.0),V(.4,.5,.14)*F.s,F.R@rot('x',-12),.01),.01,sig='kc%s'%F.o.round(3));k.tor(F(0,.045,.16),F.R@V(0,.2,1),.245*F.s,.03*F.s,sq=1.3);k.disp(lambda p:fbm(p,9,3,2)*.01,'k');o.append(k.mesh(n+'.head.cap',cloth('#c42a14','#6a130a',1.3)));hairs=[x for x in o if 'mane' in x.name];o=[x for x in o if x not in hairs];[bpy.data.objects.remove(x) for x in hairs]
    return place(o,pos,rt,sc,dict(joints(d),pick=t,sack=c))
labourer=labourer_
# ------------------------------------------------------------------ buildings
def skinwrap(name,c,prof,a0,a1,n,mat,sag=.1,seed=0,nu=240,nv=70,k=3):
    """hide stretched round a tent: profile [(r,z)] turned from angle a0 to a1 (degrees), n panels, k colours"""
    U=np.radians(np.linspace(a0,a1,nu));v=np.linspace(0,1,nv);pr=spl([(a,b,0) for a,b in prof],100);A,B=np.meshgrid(U,v,indexing='ij');r=np.interp(B,np.linspace(0,1,100),pr[:,0]);z=np.interp(B,np.linspace(0,1,100),pr[:,1]);t=(np.arange(nu)/(nu-1)*n)[:,None];sg=np.abs(np.sin(np.pi*t))**.7;r=r*(1-sag*sg*np.sin(np.clip(B,0,1)*2.6+.25));P=np.stack([c[0]+r*np.cos(A),c[1]+r*np.sin(A),c[2]+z],-1)
    nz=ridge(np.stack([np.cos(A)*2.4,np.sin(A)*2.4,B*1.2],-1),1.3,3,seed)*.05+fbm(P,2.5,4,seed)*.05;P[...,0]+=nz*np.cos(A);P[...,1]+=nz*np.sin(A);P[...,2]-=np.where(B<.06,(.06-B)*6*np.maximum(0,fbm(np.stack([np.cos(A)*3,np.sin(A)*3,A*0],-1),1.7,3,seed)+.25),0)
    pat=np.broadcast_to(((np.floor(np.clip(t,0,n-.001))+seed)%k+.5)/k,A.shape);seam=np.minimum(np.abs((B*2.4+np.floor(t)*.37)%1),np.broadcast_to(np.minimum(t%1,1-t%1),A.shape)*1.3+.012);i,j=np.meshgrid(np.arange(nu-1),np.arange(nv-1),indexing='ij');i=i.ravel();j=j.ravel();o=mkmesh(name,P.reshape(-1,3),np.stack([i*nv+j,(i+1)*nv+j,(i+1)*nv+j+1,i*nv+j+1],1),mat,{'pat':pat.ravel(),'seam':seam.ravel()});m=o.modifiers.new('s','SOLIDIFY');m.thickness=.05;return o
def war_tent(pos=(0,0,0),rt=0.,pose='-',sc=1.,on_clod=True,runes=True):
    n='war_tent';o=[];M=stripes(('#c42a14','#ead9b0'));rg=np.random.default_rng(3);b=S(.02);w=S(.02);ir=S(.013)
    for i,(c,R,H_,np_,a) in enumerate((((0,.3,0),2.35,3.7,10,0),((-2.1,-.35,0),1.15,2.05,6,-20),((2.1,-.2,0),1.2,2.25,6,22))):
        g=30 if i==0 else 34;c=V(c);o.append(skinwrap(f'skin{i}',c,[(R,0),(R*.95,.5*R*.6),(R*.72,H_*.5),(R*.33,H_*.8),(.1,H_)],-90+g+a,270-g+a,np_,M,.09,i,240 if i==0 else 150,70,2))
        for k in range(np_+1):
            t=math.radians(-90+g+a+(360-2*g)*k/np_);u=V(math.cos(t),math.sin(t),0);e=1.12;q=[c+u*R*1.03+V(0,0,-.15),c+u*R*.97+V(0,0,.3*R),c+u*R*.75+V(0,0,H_*.5),c+u*R*.36+V(0,0,H_*.8),c-u*.02+V(0,0,H_*.99),c-u*R*.16+V(0,0,H_*e)];(b if k in(0,np_) else w).tube(q,V(.15,.13,.1,.08,.06,.015)*(1.25 if k in(0,np_) and i==0 else .8 if i==0 else .6),22)
        d=S(.04);d.ell(c+V(0,.1,.02),(R*.85,R*.85,.06));o.append(d.mesh(f'floor{i}',leather('#4a3020','#20120a')))
        for s in (1,-1): t=math.radians(-90+a+s*g);u=V(math.cos(t),math.sin(t),0);o.append(flap(f'door{i}{s}',[c+u*R*.97+V(0,0,.42*R),c+u*R*.7+V(0,0,H_*.53),c+u*R*.36+V(0,0,H_*.79)],(s*.10,-.06,-1),.42*R+.35 if i==0 else .42*R+.1,leather('#7a4a2a','#3a2010',.7),40,40,.06,2,.1,.03,i*3+s+20,(math.cos(t),math.sin(t),0),taper=-.1))
    F=Fr((0,-1.28,2.62),eul(16,0,0),1.05);skull(o,F)
    P=[(V(s*x,y,-.1),(s*.5,-1,.85)) for s in (1,-1) for x,y in ((1.0,-2.5),(1.45,-2.25),(3.35,-1.1),(3.5,-.6),(3.45,.1))];spikes(w,P,1.25,4)
    w.tube([(-1.35,1.3,0),(-1.35,1.35,3.),(-1.3,1.38,4.6)],[.08,.07,.05],8);w.tube([(-1.95,1.3,4.3),(-1.3,1.32,4.38),(-.65,1.3,4.3)],[.04,.05,.04],6)
    # weapon rack and cauldron
    for x in (1.2,2.5): w.tube([(x,-2.35,0),(x,-2.2,1.05)],.05,4)
    w.tube([(1.1,-2.24,.95),(2.6,-2.24,.98)],.045,4);w.disp(lambda p:fbm(p,(5,5,2.5),4,3)*.028,'w');b.disp(lambda p:fbm(p,4,4,3)*.03,'b')
    for i,x in enumerate((1.4,1.85,2.3)): ir.tube([(x,-2.62,.02),(x+.02,-2.26,1.0),(x+.02,-2.15,1.3)],.026,5);poly(ir,[(-.02,0),(-.22,.08),(-.26,.3),(-.02,.24),(.04,.36),(.08,.1)] if i%2 else [(-.07,0),(-.09,.2),(0,.5),(.09,.2),(.07,0)],(x+.02,-2.15,1.22),rot('x',72),.02,.004,.05)
    c=V(-1.35,-2.75,.55);rev(ir,c,(0,0,1),[(0,-.36),(.3,-.3),(.42,-.05),(.36,.18),(.42,.26)],.035,n=16);[ir.tube([c+V(math.cos(a)*.35,math.sin(a)*.35,-.2),c+V(math.cos(a)*.5,math.sin(a)*.5,-.55)],.035,3) for a in (.5,2.6,4.7)];ir.disp(lambda p:fbm(p,9,3,2)*.012,'i')
    st=S(.02);st.ell(c+V(0,0,.13),(.34,.34,.05));[st.ell(c+V(*(rg.normal(size=2)*.15),.18),rg.uniform(.04,.09)) for _ in range(9)];nn=NT('stew');o.append(st.mesh('stew',nn.bsdf(h('#7fae1e'),.12,em=h('#9ad020'),ems=.7)));lo=[flame('cfire',c+V(0,0,-.5),.42,.3,51),flame('inner',(0,.3,.05),1.,.36,52)]
    o+=[b.mesh('tusks',bone()),w.mesh('poles',wood(2,'#8a5a30','#432814')),ir.mesh('ironw',iron('#8a857e',.3))];o.append(rope('lash',[[V(x,y,z)+V(r*math.cos(a),r*math.sin(a),.013*a) for a in np.linspace(0,24,90)] for x,y,z,r in ((0,.3,3.55,.2),(-2.1,-.35,1.95,.13),(2.1,-.2,2.15,.13))],.04,ropem()))
    for x in o: x.name=f'{n}.body.{x.name}'
    for x in lo: x.name=f'{n}.fire.{x.name}'
    bn=banner(f'{n}.banner.big',(-1.3,1.24,4.28),(1.15,0,0),1.7,(0,-.05,-1),a=RED,b='#40100a',seed=15);o+=lo+[bn]+base(n,3.75,5,on_clod,runes,1.2,12);return place(o,pos,rt,sc,dict(fire=V(0,-.2,1.1),fire1=c+V(0,-.5,-.2),door=V(0,-2.3,0),smoke=V(0,.3,4.)))
def spike_tower(pos=(0,0,0),rt=0.,pose='-',sc=1.,on_clod=True,runes=True):
    n='spike_tower';w=S(.018);b=S(.016);o=[];rg=np.random.default_rng(2);Z=2.75
    for i in range(4): a=i*1.571+.785;u=V(math.cos(a),math.sin(a),0);w.tube([u*1.35+V(0,0,-.15),u*1.0+V(0,0,1.3),u*.72+V(0,0,Z+.05)],[.2,.17,.15],10)
    for i in range(4):
        a=i*1.571+.785;u=V(math.cos(a),math.sin(a),0);v=V(math.cos(a+1.571),math.sin(a+1.571),0);w.tube([u*1.22+V(0,0,.4),v*.92+V(0,0,1.65)],.07,4);w.tube([v*1.0+V(0,0,1.35),u*.78+V(0,0,2.45)],.06,4);w.tube([u*1.12+V(0,0,.85),v*1.12+V(0,0,.85)],.075,4)
    for i in range(9): x=-1.0+i*.25;L=math.sqrt(max(.1,1.22**2-x*x));w.box((x,0,Z+.12),(.115,L,.05),rot('z',rg.normal()*1.5),rd=.02)
    for y in (-.6,.6): w.tube([(-1.1,y,Z),(1.1,y,Z)],.09,4)
    spikes(w,[(V(math.cos(a)*1.0,math.sin(a)*1.0,Z+.05),(math.cos(a),math.sin(a),.55)) for a in np.arange(14)*.4488],1.05,3);spikes(w,[(V(math.cos(a)*1.55,math.sin(a)*1.55,-.1),(math.cos(a),math.sin(a),.9)) for a in np.arange(9)*.698+.35],1.1,6)
    for i in range(6): p=V(-1.9+.13*(i%3)+.06*(i//3),-.9,.12+.2*(i//3));w.cone(p,p+V(.1,1.2,.02),.085);w.cone(p+V(.1,1.2,.02),p+V(.12,1.55,.03),.085,.005)
    w.disp(lambda p:fbm(p,(5,5,2.5),4,3)*.028+ridge(p,(9,9,2),2,1)*.006,'w');o.append(w.mesh('tower',wood(2,'#8a5a30','#432814')))
    o.append(rope('lash',[[V(math.cos(a_)*r,math.sin(a_)*r,z)+(V(math.cos(q),math.sin(q),0)*.2+V(0,0,.013*q)) for q in np.linspace(0,22,80)] for a_ in np.arange(4)*1.571+.785 for r,z in ((1.12,.75),(.92,1.5),(.78,2.35))],.035,ropem()));sk_=Fr((0,-1.02,1.62),eul(8,0,0),.72);skull(o,sk_)
    for x in o: x.name=f'{n}.body.{x.name}'
    # turning head: bone crossbow with a sharpened log
    hd=S(.017);K=Z+.62;hd.cone((0,0,Z+.1),(0,0,K-.1),.2,.15);hd.box((0,.1,K),(.17,1.05,.1),rd=.04,k=.03);hd.box((0,.85,K-.05),(.28,.2,.14),rd=.04,k=.03);hd.tube([(.35,1.05,K-.02),(-.35,1.05,K-.02)],.05,4);hd.disp(lambda p:fbm(p,(6,2,6),4,2)*.022,'h');q=[hd.mesh('stock',wood(1,'#7a4a28','#3a2010'))]
    for s in (1,-1): b.tube([(s*.05,-.72,K+.04),(s*.6,-.85,K+.12),(s*1.15,-.6,K+.2),(s*1.55,-.05,K+.32)],[.17,.16,.11,.02],22,k=.03)
    b.disp(lambda p:fbm(p,6,4,3)*.02,'b');q.append(b.mesh('bow',bone()));q.append(rope('string',[[V(-1.5,-.12,K+.3),V(0,.72,K+.17),V(1.5,-.12,K+.3)]]+[[V(.2*math.cos(a),-.72+.012*a-.12,K+.03+.19*math.sin(a)) for a in np.linspace(0,25,90)]],.032,ropem()))
    st=S(.014);st.cone((0,.75,K+.2),(0,-1.0,K+.2),.115,.12);st.cone((0,-1.0,K+.2),(0,-1.62,K+.2),.12,.006,k=.01);st.mask('red',lambda P:P[...,1]+1.0,.03);st.disp(lambda p:fbm(p,(8,2,8),4,2)*.012,'s');bolt=st.mesh(f'{n}.bolt.log',skin('#c9955a','#a8733c','#7a4c22','#e6d8b4','#8c3f2a'))
    for s in (1,-1):
        for i in range(3): R=rot('z',s*18)@rot('y',s*(4-4*i));pl=S(.012);pl.box((s*(.34+.2*i),-.56+.075*i,K+.12+.03*(i%2)),(.105,.04,.56-.05*i),R,rd=.015);pl.disp(lambda p:fbm(p,(9,9,2),4,2)*.012,'p');q.append(pl.mesh(f'shield{s}{i}',wood(2,*REDP)))
    PV=V(0,0,Z+.1);group(q+[bolt],PV-1.3*PV,None,1.3)
    o+=tagname(q,n,'head')+[bolt,banner(f'{n}.banner.big',(0,-1.12,Z+.02) if 0 else (1.02,-.72,Z+.02),(.85,.35,0),1.35,(0,-.12,-1),a=RED,b='#40100a',seed=17)]+base(n,2.35,7,on_clod,runes,1.0,9);return place(o,pos,rt,sc,dict(head=V(0,0,Z+.2),tip=PV+1.3*(V(0,-1.6,K+.2)-PV)))
