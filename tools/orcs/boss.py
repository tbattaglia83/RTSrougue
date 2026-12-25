from horde2 import *
"""The Walking Stronghold: a warlord's fortress on the back of an enormous six-legged beast. About 17 long, 15 high with flag."""
@memo
def bosshide():
    n=NT('bosshide');g=n.noise(.55,7,.62);col=n.mix(n.mr(g,.36,.66),h('#4e443c'),h('#8a6a50'));col=n.mix(n.mr(n.noise(2.2,6,.7),.5,.72,0,.6),col,h('#6d3a2a'));dn=n.new('ShaderNodeVectorMath',operation='ADD');n.put(dn.inputs[0],n.obj());nx=n.new('ShaderNodeTexNoise');nx.inputs['Scale'].default_value=1.7;n.put(nx.inputs['Vector'],n.obj());n.put(dn.inputs[1],n.scl(nx.outputs[1],(.7,.7,.7)));v=n.vor(2.6,'DISTANCE_TO_EDGE',dn.outputs[0]);col=n.mix(n.ma('MULTIPLY',n.mr(v.outputs[0],.09,.0,0,.7),n.mr(n.noise(.8,3),.42,.6,.12,1)),col,h('#1f1712'))
    geo=n.new('ShaderNodeNewGeometry');sx=n.new('ShaderNodeSeparateXYZ');n.put(sx.inputs[0],geo.outputs['Normal']);mm=n.ma('MULTIPLY',n.mr(sx.outputs[2],.35,.8),n.mr(n.noise(.9,7,.7),.42,.56));col=n.mix(mm,col,n.mix(n.noise(5,4),h('#3f5a1e'),h('#7f9038')))
    col=n.mix(n.ma('MULTIPLY',n.attr('warm'),.7),col,h('#a8584a'));col=n.mix(n.ma('MULTIPLY',n.mr(n.attr('paint'),.3,.6),n.mr(n.noise(4,6,.7),.66,.46)),col,h('#e6d8b4'));col=n.mix(n.ma('MULTIPLY',n.mr(n.attr('red'),.3,.6),n.mr(n.noise(4,6,.7),.66,.46)),col,h('#c4200c'))
    col=n.mix(n.mr(n.attr('cav'),.35,.92,.9,0),col,h('#120c08'));col=n.mix(n.mr(geo.outputs['Pointiness'],.51,.6,0,.5),col,h('#c8b090'));col=n.mix(n.mr(n.attr('dirt'),.2,.8,0,.7),col,h('#2a1c12'))
    hh=n.ma('ADD',n.ma('MULTIPLY',n.mr(v.outputs[0],0,.16),1.),n.ma('MULTIPLY',n.noise(9,6,.65),.8));return n.bsdf(col,n.mr(n.noise(3,4),.3,.7,.45,.75),n.bump(hh,.75,.06),spec=.4,sss=.06,ssss=.1)
@memo
def glowm(s=1.35): n=NT('window');g=n.noise(3,3);c=n.mix(g,(1,.62,.07),(1,.4,.02));return n.bsdf(c,.5,em=c,ems=s)
def ballista(n,seed=0):
    """bone crossbow that turns about the origin; the loaded stake is its own object '<n>.stake'"""
    K=.55;hd=S(.022);b=S(.02);hd.cone((0,0,-.05),(0,0,K-.1),.24,.17);hd.box((0,.1,K),(.18,1.05,.11),rd=.04,k=.03);hd.box((0,.85,K-.05),(.3,.2,.15),rd=.04,k=.03);hd.disp(lambda p:fbm(p,(6,2,6),4,2)*.022,'h');q=[hd.mesh(n+'.stock',wood(1,'#7a4a28','#3a2010'))]
    for s in (1,-1): b.tube([(s*.05,-.72,K+.04),(s*.6,-.85,K+.12),(s*1.15,-.6,K+.2),(s*1.55,-.05,K+.32)],[.18,.17,.12,.02],22,k=.03)
    b.disp(lambda p:fbm(p,6,4,3)*.02,'b');q.append(b.mesh(n+'.bow',bone()));q.append(rope(n+'.string',[[V(-1.5,-.12,K+.3),V(0,.72,K+.17),V(1.5,-.12,K+.3)],[V(.21*math.cos(a),-.84+.012*a,K+.03+.2*math.sin(a)) for a in np.linspace(0,25,70)]],.036,ropem()))
    st=S(.018);st.cone((0,.75,K+.22),(0,-1.,K+.22),.125,.13);st.cone((0,-1.,K+.22),(0,-1.66,K+.22),.13,.006,k=.01);st.mask('red',lambda P:P[...,1]+1.,.03);q.append(st.mesh(n+'.stake',skin('#c9955a','#a8733c','#7a4c22','#e6d8b4','#8c3f2a')))
    pl=S(.018)
    for s in (1,-1):
        for i in range(3): pl.box((s*(.36+.21*i),-.56+.08*i,K+.14+.03*(i%2)),(.1,.045,.6-.05*i),rot('z',s*18)@rot('y',s*(4-4*i)),rd=.02)
    pl.disp(lambda p:fbm(p,(9,9,2),4,2)*.014,'p');q.append(pl.mesh(n+'.shield',wood(2,*REDP)));return q
def boss(pos=(0,0,0),rt=0.,pose='rest',sc=1.):
    """rest = standing; act = rearing up a front leg, roaring, turrets swung out, the warlord pointing"""
    n='boss';act=pose!='rest';o=[];rg=np.random.default_rng(12);b=S(.052);nl=S(.036);bn=S(.034);ir=S(.032);I={}
    # ---------------- the beast
    b.tag='torso';b.ell((0,-2.6,4.7),(2.45,2.3,2.0),k=.6);b.ell((0,.2,4.2),(2.6,3.2,2.0),k=.8);b.ell((0,3.0,4.4),(2.2,2.2,1.95),k=.7);b.cone((0,-3.6,4.7),(0,-5.3,4.2),1.7,1.25,k=.5)
    for i in range(9):   # rocky plates along the flanks and spine
        y=-3.2+i*.95
        for s in (1,-1): b.ell((s*(2.05+.35*math.sin(i*2.1)*.5),y,5.35+.2*math.sin(i*1.7)),(.75,.62,.42),rot('y',s*38)@rot('z',rg.normal()*14),k=.12)
    H=Fr((0,-6.35,3.75),eul(4),2.75);h_=H.s;E=lambda c,r,k=.25,m='u',R=None:b.ell(H(*c),V(r)*h_,H.R if R is None else H.R@R,k=k,m=m);T=lambda P,r,k=.12,m='u',nn=14:b.tube(H.pts(P),np.array(r,dtype=float)*h_,nn,k=k,m=m)
    b.tag='head';E((0,.05,.08),(.5,.5,.42));E((0,-.45,.02),(.42,.52,.27));E((0,-.82,.03),(.33,.17,.2));T([(-.46,.02,.24),(-.34,-.36,.27),(0,-.46,.2),(.34,-.36,.27),(.46,.02,.24)],[.09,.13,.1,.13,.09])
    bn.tag=ir.tag='head';bn.tube(H.pts([(0,-.72,.18),(0,-.86,.42),(0,-.8,.62)]),V(.13,.11,.07)*h_,12);bn.ell(H(0,-.78,.66),V(.09,.08,.03)*h_,k=.02)   # broken nose horn
    for s in (1,-1):
        E((s*.3,-.42,.09),(.12,.08,.085),.08,'s');E((s*.42,-.2,.04),(.09,.09,.07),.06,'s');T([(s*.17,-.47,.02),(s*.31,-.5,-.03),(s*.43,-.36,.0)],[.035,.045,.035],.06);T([(s*.33,-.32,.14),(s*.43,-.24,.13),(s*.46,-.08,.1)],[.04,.055,.04],.06);E((s*.13,-.97,.06),(.07,.08,.055),.08,'s');T([(s*.05,-.98,.13),(s*.14,-.98,.16),(s*.22,-.94,.07)],[.03,.04,.03],.06)
        for i in range(4): b.dent(H.pts([(s*.07,-.55-i*.08,.27-i*.02),(s*.22,-.52-i*.08,.2-i*.02),(s*.34,-.46-i*.08,.02)]),.06,.06)
        T([(s*.44,.22,.12),(s*.62,.34,.06),(s*.74,.4,-.2)],[.09,.13,.03]);E((s*.6,.29,.02),(.07,.05,.12),.06,'s')
        P=[(s*.36,.12,.28),(s*.8,.3,.44),(s*1.2,.05,.3),(s*1.3,-.5,.12),(s*1.12,-1.0,.22),(s*.98,-1.16,.52)];q=spl(H.pts(P),60);bn.tube(H.pts(P),V(.17,.17,.15,.12,.075,.012)*h_,40)
        E((s*.38,.13,.27),(.2,.2,.2));[ir.tor(q[i],q[i+1]-q[i],r*h_,.075,sq=1.5) for i,r in ((14,.172),(24,.158),(34,.13))];ir.tube(q[50:60],np.linspace(.055,.012,10)*h_+.02,raw=True);bn.mtube('paint',q[16:23],.6,.03)
    lip=[(s*(.40-.05*i),-.12-.17*i+.0,-.13) for s in (1,) for i in range(5)]
    for i,(x,y,l) in enumerate(((.41,-.18,.12),(.4,-.36,.17),(.36,-.54,.12),(.3,-.72,.2),(.17,-.88,.13))): [bn.cone(H(s*x,y,-.1),H(s*(x+.02),y-.02,-.12-l),.05*h_,.008*h_) for s in (1,-1)]
    b.tag=bn.tag=ir.tag='jaw';E((0,-.32,-.36),(.45,.66,.15));E((0,-.86,-.33),(.34,.2,.17));E((0,-.1,-.3),(.42,.3,.2))
    T([(-.3,-.3,-.25),(0,-.95,-.24),(.3,-.3,-.25)],[.03]*3,.05,'s')
    for s in (1,-1):
        P=[(s*.33,-.82,-.3),(s*.47,-1.02,-.18),(s*.5,-1.08,.12),(s*.42,-1.0,.38)];bn.tube(H.pts(P),V(.1,.1,.075,.012)*h_,18);E((s*.32,-.8,-.3),(.13,.13,.12))
        for i,(x,y,l) in enumerate(((.42,-.28,.13),(.41,-.46,.1),(.38,-.63,.15),(.2,-1.0,.12),(.07,-1.03,.09))): bn.cone(H(s*x,y,-.3),H(s*(x+.01),y-.01,-.24+l),.05*h_,.008*h_)
        ir.box(H(s*.46,-.42,-.38),V(.03,.28,.09)*h_,H.R,rd=.04);[ir.ell(H(s*.49,-.42+z,-.38),.08,k=.01) for z in (-.2,0,.2)]
    # legs: thigh and shin are separate pieces
    LG={}
    for y,nm in ((-2.9,'f'),(.15,'m'),(3.1,'b')):
        for s in (1,-1):
            k=nm+('l' if s>0 else 'r');hp,kn,an=V(s*1.75,y,3.9),V(s*2.35,y-.42,2.2),V(s*2.3,y+.02,.75);LG[k]=(hp,kn,an);b.tag='leg_'+k;b.cone(hp,kn,1.12,.86,k=.4);b.tag=nl.tag='shin_'+k;b.ell(kn,.86,k=.1);b.cone(kn,an,.82,.72,k=.15);b.ell(an+V(0,-.14,-.33),(1.0,1.05,.44),k=.25)
            for i in range(4): a=(i-1.5)*.55;p=an+V(math.sin(a)*.8,-.2-math.cos(a)*.75,-.46);b.ell(p,(.33,.36,.29),k=.12);nl.ell(p+V(math.sin(a)*.22,-math.cos(a)*.24,-.0),(.23,.2,.24),rot('z',-math.degrees(a)),k=0)
            for z in (.0,.28,.56,.84): b.dent([an+V(-s*.8,-.2,z),an+V(0,-.86,z-.08),an+V(s*.8,-.2,z)],.06,.06)
            for z in (0,.25): b.dent([kn+V(-.7,-.5,z),kn+V(0,-.95,z-.1),kn+V(.7,-.5,z)],.07,.07)
            b.mtube('dirt',[an+V(0,0,-.5),an+V(0,0,.4)],[1.3,.8],.5)
    b.tag='tail';b.tube([(0,4.7,4.6),(.1,5.8,4.3),(.3,6.6,3.3),(.5,7.0,2.3)],[.8,.5,.32,.3],18,k=.4);bn.tag='tail';[bn.cone(V(.5,7.0,2.3)+d*.2,V(.5,7.0,2.3)+d*.85,.17,.01) for d in (nrm(V(*v)) for v in ((1,0,.1),(-1,.1,.1),(0,1,.1),(.1,-.7,-.6),(.1,.5,-1),(0,.3,1)))];b.tag='tail';b.ell((.5,7.0,2.3),.42,k=.15)
    b.mtube('warm',H.pts([(0,-.95,.05)]),.5,.4);b.mtube('warm',H.pts([(0,-.35,-.22),(0,-.8,-.22)]),.75,.2);[b.mtube('red',H.pts(P),.16,.04) for s in (1,-1) for P in ([(s*.1,-.62,.27),(s*.3,-.6,.12),(s*.42,-.55,-.06)],[(s*.1,-.76,.24),(s*.28,-.74,.1),(s*.38,-.7,-.06)])];[b.mtube('paint',H.pts([(s*.3,-.43,.1)]),.42,.05) for s in (1,-1)]
    b.disp(lambda p:fbm(p,.9,4,3)*.14+ridge(p,(1.1,1.1,1.6),3,5)*.07+ridge(p,3.2,2,6)*.025,'bb');hd=bosshide();out=parts(b,n,hd,gap=.2);nl.disp(lambda p:fbm(p,4,3,2)*.04,'n');out+=parts(nl,n,bone('#5a4a38','#1c120b'),True,'nails')
    bn.disp(lambda p:fbm(p,4,4,2)*.025,'n');out+=parts(bn,n,hornm(),True,'horns')
    for s in (1,-1):
        out.append(eyeball(f'{n}.head.eye{s}',H(s*.285,-.385,.08),.085*h_,H.R@nrm(V(s*.35,-1,-.15)),beasteye()));out.append(eyeball(f'{n}.head.eyb{s}',H(s*.375,-.195,.04),.06*h_,H.R@nrm(V(s*.9,-.6,-.1)),beasteye()))
    # iron brow, collar
    ir.tag='head'
    for y,z,w,tl in ((-.36,.36,.2,20),(-.12,.47,.27,8),(.14,.5,.3,-8)): ir.box(H(0,y,z),(w*h_,.15*h_,.09),H.R@rot('x',tl),rd=.05);[ir.ell(H(s*w*.8,y,z+.03),.09) for s in (1,-1)]
    ir.cone(H(0,-.12,.5),H(0,-.16,.82),.13*h_*.6,.01);ir.disp(lambda p:fbm(p,3,3,2)*.04,'i')
    im=iron('#7a7670',.4,6)
    bt=S(.052);bt.ops=[q for q,t in zip(b.ops,b.tags) if t=='torso'];bt.disps=b.disps;bt.lo,bt.hi=b.tbb['torso'];bt.sig=['torso only']
    for i,(y,cz,r) in enumerate(((-4.35,4.45,2.2),(-1.35,4.3,3.2),(1.7,4.2,3.2))):
        s_,X_,N_=strap(f'{n}.torso.belt{i}',bt,[(r*math.cos(a),y,cz+r*math.sin(a)) for a in np.linspace(0,2*np.pi,33)[:-1]],.5 if i else .42,.1,leather('#7a3a20','#2a120a'),off=.1,n=180);out.append(s_)
        ir.tag='torso';[ir.ell(X_[k]+N_[k]*.1,.11,k=0) for k in range(0,180,7)]
    out+=parts(ir,n,im,True,'iron')
    # shaggy mane and belly fringe
    bo=[x for x in out if x.name==n+'.torso.body'][0];fm=fur('#1c110b','#7d4a28','#4a382c',.4)
    P,N=scatter(bo,52000,3,lambda p:np.clip((3.75-p[:,2])*1.6,0,1)+1.5*np.exp(-((p[:,1]+4.9)/.42)**2)+.0);L=np.where(P[:,1]<-4.2,1.5,1.15)*rg.uniform(.6,1.15,len(P));g_=V(0,.25,-1.);out.append(hair(n+'.torso.fur',P,N*.6+(g_-N*(N@g_)[:,None]),L,.017,fm,8,(0,.05,-1.4),.07,60,.82,3,curlamp=.05))
    r=np.array([H(x,.28+.2*u,.47-.5*x*x) for x,u in zip(rg.normal(size=5000)*.2,rg.random(5000))]);out.append(hair(n+'.head.mane',r,V(0,.5,1)+rg.normal(size=(5000,3))*.35,rg.uniform(.9,1.6,5000),.017,fur('#1c110b','#c4401c','#6a1f10'),9,(0,.5,-1.),.06,50,.8,4))
    for s in (1,-1): r=np.array([H(s*.02+rg.normal()*.12,-.95+rg.normal()*.05,-.47) for _ in range(1400)]);out.append(hair(f'{n}.jaw.beard{s}',r,V(s*.15,-.3,-1)+rg.normal(size=(1400,3))*.2,rg.uniform(.6,1.3,1400),.016,fm,8,(0,.1,-.5),.05,60,.85,6))
    ar=S(.03);fl=S(.03)   # human arrows and a broken lance that never got through
    for i,(p,d) in enumerate((((2.3,-3.6,5.3),(1,-.4,.7)),((2.45,-2.7,4.4),(1,-.5,.35)),((-2.35,-3.3,5.1),(-1,-.5,.6)),((-2.5,-2.2,4.6),(-1,-.3,.4)),((2.3,3.4,5.1),(1,.2,.6)),((-2.2,3.8,4.9),(-1,.3,.6)),((1.2,-5.0,5.4),(.6,-.5,1)),((-1.0,-4.9,5.5),(-.5,-.4,1)))):
        p=proj(bt,np.array([p]))[0][0];d=nrm(d);R=frame_to(d);ar.tube([p-d*.3,p+d*1.0],[.045,.045],4);[fl.box(p+d*.85+R@V(.1*math.cos(a),.1*math.sin(a),0),(.1,.015,.2),R@rot('z',math.degrees(a)),rd=.01) for a in (0,2.09,4.19)]
    out+=[ar.mesh(n+'.torso.arrows',wood(2,'#c09a62','#7a5a34')),fl.mesh(n+'.torso.fletch',cloth('#2a62e0','#16348a',1.))]
    # ---------------- the fortress
    Z=6.75;w=S(.038);bb=S(.036);wi=S(.03);gl=S(.03);ro=[];fx=[]
    for y in (-2.6,-.7,1.2,3.1): w.tube([(-3.35,y,5.7),(-2.6,y,6.4),(0,y,6.52),(2.6,y,6.4),(3.35,y,5.7)],[.2,.24,.25,.24,.2],16)
    for s in (1,-1): w.tube([(s*2.95,-3.0,6.5),(s*2.98,.6,6.48),(s*2.95,4.5,6.5)],.22,8)
    for i in range(23): w.box((rg.normal()*.04,-2.95+i*.34,Z+rg.normal()*.012),(3.08+rg.normal()*.1,.16,.07),rot('z',rg.normal()*.8),rd=.03)
    PL=[(s*2.98,y) for s in (1,-1) for y in np.arange(-2.55,4.5,.36)]+[(x,4.5) for x in np.arange(-2.6,2.7,.36)]+[(s*x,-2.95) for s in (1,-1) for x in np.arange(1.35,2.9,.36)]
    for x,y in PL: L=1.35*rg.uniform(.86,1.2);q=V(x,y,Z-.35);u=V(x*.045,(y-.6)*.03,1);w.cone(q,q+u*(L+.1),.185,.17,k=.01);w.cone(q+u*(L+.08),q+u*(L+.62),.175,.01,k=.01)
    for s in (1,-1): w.tube([(s*3.16,-2.7,Z+.55),(s*3.18,.8,Z+.6),(s*3.16,4.6,Z+.55)],.09,8)
    # balcony over the neck on two great tusks
    for i in range(6): w.box((rg.normal()*.03,-4.6+i*.33,Z+.02),(1.32,.155,.07),rot('z',rg.normal()),rd=.03)
    for s in (1,-1): bb.tube([(s*1.2,-2.7,6.0),(s*1.45,-3.9,6.15),(s*1.5,-4.95,6.9),(s*1.25,-5.2,7.9)],[.27,.25,.19,.02],24);w.tube([(s*1.25,-4.7,Z),(s*1.28,-4.7,Z+.95)],.08,4);w.tube([(s*1.25,-3.2,Z),(s*1.28,-3.2,Z+.95)],.08,4);ro.append(spl([(s*1.28,-4.7,Z+.85),(s*1.32,-3.95,Z+.66),(s*1.28,-3.2,Z+.85)],20))
    # keep: log drum, gallery, striped roof
    C=V(0,1.15,0)
    for i in range(24): a=i*.2618;u=V(math.cos(a),math.sin(a),0);w.cone(C+u*1.8+V(0,0,Z),C+u*1.55+V(0,0,Z+2.7),.27,.25,k=.02)
    for z,r in ((Z+.35,2.02),(Z+1.9,1.88)): w.tor(C+V(0,0,z),(0,0,1),r,.11)
    for i in range(16): a=i*.3927+.1;u=V(math.cos(a),math.sin(a),0);w.tube([C+u*1.5+V(0,0,Z+2.0),C+u*2.35+V(0,0,Z+2.75)],.09,4)
    w.cyl(C+V(0,0,Z+2.68),C+V(0,0,Z+2.84),2.5,.05)
    for i in range(30): a=i*.20944;u=V(math.cos(a),math.sin(a),0);R=rot('z',math.degrees(a)+90);w.box(C+u*2.42+V(0,0,Z+3.15+.06*rg.normal()),(.22,.05,.42),R,rd=.03) if i%5 else w.box(C+u*2.42+V(0,0,Z+2.98),(.22,.05,.2),R,rd=.03)
    w.cyl(C+V(0,0,Z+2.8),C+V(0,0,Z+4.4),1.6,.05);M=stripes(('#c02410','#6a1a0e'));RP=[(2.95,0),(2.35,.42),(1.35,1.45),(.55,2.75),(.12,3.55)];zr=Z+4.1;o.append(skinwrap('roof',C+V(0,0,zr),RP,0,360,14,M,.07,4,360,90,2))
    for i in range(7): a=i*.8976+.45;u=V(math.cos(a),math.sin(a),0);bb.tube([C+u*3.2+V(0,0,zr+.55),C+u*2.98+V(0,0,zr+.02),C+u*2.36+V(0,0,zr+.5),C+u*1.38+V(0,0,zr+1.52),C+u*.58+V(0,0,zr+2.82),C+u*.14+V(0,0,zr+3.66)],[.02,.14,.14,.12,.1,.07],36)
    w.tube([C+V(0,0,zr+3.),C+V(0,0,zr+5.6)],[.1,.05],6);ro.append([C+V(.2*math.cos(a),.2*math.sin(a),zr+3.4+.012*a) for a in np.linspace(0,30,110)])
    for a in (-90,-35,-145,20,160,90): u=V(math.cos(math.radians(a)),math.sin(math.radians(a)),0);R=rot('z',a+90);p=C+u*1.62+V(0,0,Z+3.35);gl.box(p,(.24,.06,.3),R,rd=.04);[wi.box(p+u*.06+R@V(x,0,z),h_2,R,rd=.02) for x,z,h_2 in ((-.28,0,(.05,.06,.38)),(.28,0,(.05,.06,.38)),(0,.36,(.34,.06,.05)),(0,-.36,(.34,.06,.05)),(0,0,(.03,.05,.3)))]
    for a in (-35,-145,10,170,60,120): u=V(math.cos(math.radians(a)),math.sin(math.radians(a)),0);R=rot('z',a+90);p=C+u*1.95+V(0,0,Z+1.2);gl.box(p,(.17,.06,.24),R,rd=.04);[wi.box(p+u*.05+R@V(x,0,z),h_2,R,rd=.02) for x,z,h_2 in ((-.21,0,(.05,.07,.3)),(.21,0,(.05,.07,.3)),(0,.28,(.27,.07,.05)),(0,-.28,(.27,.07,.05)))]
    # gate in the keep, skull above
    w.op('s',f_box(C+V(0,-1.9,Z+.8),(.62,.7,.8),None,.3),.03,sig='gate');gl.box(C+V(0,-1.35,Z+.75),(.6,.05,.75),rd=.02);[bb.tube([C+V(s*.78,-1.95,Z-.05),C+V(s*.9,-2.1,Z+.8),C+V(s*.5,-2.2,Z+1.6),C+V(-s*.12,-2.25,Z+2.0)],[.2,.18,.13,.02],22) for s in (1,-1)];q=[];skull(q,Fr(C+V(0,-2.75,Z+2.45),eul(12),1.35));o+=q
    # two turret towers at the front corners
    TW=[]
    for s in (1,-1):
        t=V(s*2.45,-2.35,0);TW.append(t+V(0,0,Z+2.05))
        for i in range(10): a=i*.6283;u=V(math.cos(a),math.sin(a),0);w.cone(t+u*.72+V(0,0,Z-.9),t+u*.62+V(0,0,Z+1.8),.2,.18,k=.02)
        w.cyl(t+V(0,0,Z+1.8),t+V(0,0,Z+1.95),1.05,.04);w.tor(t+V(0,0,Z+.9),(0,0,1),.87,.08)
        for i in range(12): a=i*.5236;u=V(math.cos(a),math.sin(a),0);w.cone(t+u*.92+V(0,0,Z+1.85),t+u*1.12+V(0,0,Z+2.2),.1,.09);w.cone(t+u*1.12+V(0,0,Z+2.2),t+u*1.26+V(0,0,Z+2.45),.09,.005)
        ro.append([t+V(.86*math.cos(a),.86*math.sin(a),Z+1.45+.014*a) for a in np.linspace(0,19,120)])
    # lookout at the back, forge chimney
    t=V(1.95,3.6,0)
    for i in range(9): a=i*.698;u=V(math.cos(a),math.sin(a),0);w.cone(t+u*.6+V(0,0,Z),t+u*.55+V(0,0,Z+3.1),.17,.15,k=.02)
    w.cyl(t+V(0,0,Z+3.0),t+V(0,0,Z+3.12),.95,.04);[w.cone(t+V(math.cos(a),math.sin(a),0)*.75+V(0,0,Z+3.1),t+V(math.cos(a),math.sin(a),0)*.75+V(0,0,Z+4.1),.07) for a in np.arange(5)*1.257];o.append(skinwrap('roof2',t+V(0,0,Z+3.95),[(1.25,0),(.95,.25),(.45,.95),(.08,1.7)],0,360,8,M,.08,7,200,50,2));gl.box(t+V(.62,.2,Z+1.9),(.06,.16,.22),rd=.03);gl.box(t+V(-.1,.66,Z+1.4),(.16,.06,.22),rd=.03)
    sn=S(.036);t=V(-1.85,3.55,0)
    for lay in range(15):
        r=.78-.022*lay
        for i in range(8): a=(i+.5*(lay%2))*.7854+rg.normal()*.06;sn.ell(t+V(math.cos(a)*r,math.sin(a)*r,Z+.15+lay*.29),(.33,.3,.19)*rg.uniform(.9,1.1,3),rot('z',math.degrees(a)+90),k=.03)
    sn.cyl(t+V(0,0,Z),t+V(0,0,Z+3.9),.6);sn.disp(lambda p:fbm(p,3,4,2)*.05,'s');o.append(sn.mesh('chimney',rock('#8a8074','#443c34',.5)));fx.append(flame('f0',t+V(0,0,Z+4.1),1.5,.45,91));ct=t+V(0,0,Z+4.6)
    # huts hanging from the flanks
    for s in (1,-1):
        t=V(s*3.55,1.0,4.75);[w.cone(t+V(math.cos(a)*.72,math.sin(a)*.9,-.75),t+V(math.cos(a)*.76,math.sin(a)*.95,.75),.17,.16,k=.02) for a in np.arange(16)*.3927];w.cyl(t+V(0,0,-.85),t+V(0,0,-.72),1.0,.04);w.cone(t+V(0,0,-.8),t+V(-s*.2,0,-1.6),.5,.08,k=.1);o.append(skinwrap('hutroof%d'%s,t+V(0,0,.66),[(1.3,0),(1.0,.22),(.5,.8),(.07,1.3)],0,360,8,M,.08,9,200,40,2));gl.box(t+V(s*.86,-.3,.05),(.07,.17,.24),rd=.03);gl.box(t+V(s*.86,.35,.05),(.07,.17,.24),rd=.03);gl.box(t+V(s*.1,-1.06,.05),(.17,.07,.24),rd=.03)
        for y in (.25,1.75): w.tube([(s*2.9,y,6.45),(s*4.3,y,6.6)],.13,5);ro.append([(s*4.2,y,6.55),t+V(s*.62,(y-1.)*.8,.8)])
        ladder=[(s*3.2,3.55,6.7),(s*3.45,3.6,5.4),(s*3.25,3.6,3.6),(s*3.3,3.6,2.4)];A_=spl(ladder,40);ro+=[A_+V(0,-.28,0),A_+V(0,.28,0)];[w.tube([A_[i]+V(0,-.34,0),A_[i]+V(0,.34,0)],.05,3) for i in range(3,40,4)]
    w.disp(lambda p:fbm(p,(3.2,3.2,1.4),4,7)*.045+ridge(p,(7,7,1.6),2,3)*.012,'w');o.append(w.mesh('timber',wood(2,'#8a5a30','#432814')));bb.disp(lambda p:fbm(p,3.2,4,3)*.035,'b');o.append(bb.mesh('tusks',bone()));o.append(wi.mesh('frames',wood(2,'#6a4026','#2c170c')));o.append(gl.mesh('windows',glowm()));o.append(rope('ropes',ro,.05,ropem()))
    for i,(x,y) in enumerate(((3.27,-1.25),(3.27,.0),(3.27,2.35),(-3.27,-1.25),(-3.27,.0),(-3.27,2.35))): dq=door(f'door{i}',(0,0,0),np.eye(3),REDP);group(dq,(x,y,Z+.55),rot('z',90 if x>0 else -90)@rot('y',(-6,8,-3,5,-7,4)[i]),1.3);o+=dq
    # braziers on the balcony, lantern chains
    bz=S(.022)
    for s in (1,-1): p=V(s*1.5,-3.1,Z+1.05);rev(bz,p,(0,0,1),[(0,0),(.2,.05),(.3,.26)],.035,n=12);bz.cone(p,p-V(0,0,1.0),.05);fx.append(flame(f'f{s}',p+V(0,0,.14),.75,.2,95+s))
    o.append(bz.mesh('braziers',iron('#6e6a66',.4)));o.append(chain('chains',[spl([(s*2.2,-3.0,6.3),(s*2.05,-3.7,5.2),(s*1.75,-4.35,5.4)],30) for s in (1,-1)],.075,im))
    for x in o: x.name=f'{n}.fort.{x.name}'
    for x in fx: x.name=f'{n}.fire.{x.name}'
    # banners
    BN=[banner('flank%d'%s,(s*3.3,-1.75 if 0 else -1.0,6.25),(0,s*1.9,0),2.5,(s*.12,0,-1),a='#c42a14',b='#5a120a',seed=21+s,out=(s,0,0)) for s in (1,-1)];pw=S(.03)
    for s in (1,-1): pw.tube([(s*2.75,4.35,Z),(s*2.85,4.6,Z+3.),(s*2.8,4.7,Z+5.4)],[.12,.1,.07],10);pw.tube([(s*2.8-1.15,4.6,Z+5.0),(s*2.8,4.62,Z+5.12),(s*2.8+1.15,4.6,Z+5.0)],.06,8);BN.append(banner('back%d'%s,(s*2.8,4.5,Z+5.0),(2.0,0,0),2.9,(0,-.06,-1),a='#c42a14',b='#5a120a',seed=25+s))
    BN+=[pw.mesh('poles',wood(2,'#8a5a30','#432814')),banner('top',C+V(.12,0,zr+5.45),(0,0,1.1),2.3,(1,.1,-.12),a='#c42a14',b='#5a120a',seed=33)];out+=tagname(BN,n,'banner');out+=o+fx
    # turrets
    for s,k,p in ((1,'l',TW[0]),(-1,'r',TW[1])): q=ballista(k);group(q,p,rot('z',s*(8 if not act else 34)),1.05);[setattr(x,'name',f"{n}.{'stake_' if 'stake' in x.name else 'turret_'}{k}.{x.name.split('.')[1]}") for x in q];out+=q;I['turret_'+k]=p
    # ---------------- the warlord
    hR=V(-.92,-.3,1.1) if not act else V(-.95,-.62,1.72);ax=nrm(V(-.2,-.25,.95) if not act else V(-.35,-.4,.85));hL=V(.86,-.3,.86) if not act else V(.85,-.95,1.5)
    J=dict(pel=(0,.06,.78),che=(0,-.02,1.26),hd=(0,-.32,1.58),hr=eul(-6 if not act else -12),shL=(.52,-.02,1.48),shR=(-.52,-.02,1.48),elL=(.92,.04,1.16),haL=hL,elR=(-.92,.06,1.2),haR=hR)
    if act: J.update(elL=(.86,-.42,1.42),elR=(-.98,-.1,1.6))
    wq,d=orc('wl',J,face='grim' if not act else 'roar',jaw=0 if not act else 1.,tusk='B',paint='jaw',skinm=GREEN(2),maneL=1.6,hs=1.3,braids=3,belly=1.1,split=True,hands={'R':('grip',ax,(-1,.1,.1),.045),'L':('open',(.2,-.6,-1),(1,.1,0)) if not act else ('open',(.1,-1,.05),(.2,0,1))});F=d['F']
    wq+=tagname(cleaver_big('clv',hR,ax,(-1,-.1,-.4) if not act else (.3,-1,.1),1.7),'wl','weapon');wq+=tagname(crown('crown',F(0,.05,.2),.29*F.s,F.R@V(0,.12,1),7,im,False),'wl','head');wq.append(flap('wl.cape.cloth',[(-.62,.12,1.62),(-.3,.34,1.66),(.3,.34,1.66),(.62,.12,1.62)],(0,.28,-1),1.62,cloth('#c42a14','#6a130a',.9),70,70,.09,3,.1,.03,4,(0,1,0),taper=-.25));fp=S(.012);t=np.linspace(-.1,3.24,20)
    r_=np.array([V(.6*math.cos(a)+rg.normal()*.05,.08+.28*math.sin(a)+rg.normal()*.05,1.6+rg.normal()*.04) for a in rg.uniform(-.2,3.34,3600)]);wq.append(hair('wl.torso.collar',r_,(r_-V(0,.0,1.55))*V(1,1,.6)+V(0,0,.12),.34,.0075,fur('#8a7a60','#f2e8d0','#c8b48a'),7,(0,0,-1.),.08,40,.8,5))
    O_=V(0,-3.95,Z+.08);group(wq,O_,None,1.5);out+=rename_(wq,n,'warlord',dict(head='warlord_head',arm_l='warlord_arm_l',arm_r='warlord_arm_r',hand_l='warlord_hand_l',hand_r='warlord_hand_r',weapon='warlord_weapon',cape='warlord_cape'))
    I.update({'warlord_'+k:O_+v*1.5 for k,v in joints(d).items()});I.update(neck=V(0,-4.4,4.5),head=H(0,.25,.05),jaw=H(0,.12,-.2),mouth=H(0,-.9,-.15),tail=V(0,4.8,4.6),door=C+V(0,-2.,Z+.6),smoke=ct+V(0,0,1.),fire=C+V(0,-2.6,Z+.9),fire1=ct+V(0,0,.2),fire2=V(1.5,-3.2,Z+1.8),fire3=V(-1.5,-3.2,Z+1.8),flag=C+V(0,0,zr+5.));[I.update({'leg_'+k:a,'shin_'+k:b_}) for k,(a,b_,_) in LG.items()]
    if act:   # everything below is plain turning of the named parts about the points in info
        G=lambda *p:[x for x in out if x.name.split('.')[1] in p];rigid(G('jaw'),I['jaw'],rot('x',26));rigid(G('jaw','head'),I['head'],rot('x',-17)@rot('z',-8));k='fl';rigid(G('shin_'+k),I['shin_'+k],rot('x',52));rigid(G('shin_'+k,'leg_'+k),I['leg_'+k],rot('x',-64));rigid(G('leg_mr','shin_mr'),I['leg_mr'],rot('x',-12));rigid(G('leg_bl','shin_bl'),I['leg_bl'],rot('x',10));rigid(G('tail'),I['tail'],rot('z',24)@rot('x',8))
    return place(out,pos,rt,sc,I)
@memo
def beasteye():
    n=NT('beye');r=n.attr('r');c=n.ramp(r,[(0,(0,0,0)),(.2,(0,0,0)),(.27,(1,.75,.1)),(.55,(1,.3,.01)),(.8,(.5,.05,0)),(1,(.12,.02,0))]);return n.bsdf(c,.08,spec=.8,coat=1,coatr=.03,em=c,ems=1.8)
@memo
def hornm():
    n=NT('horn');col=n.mix(n.mr(n.noise(2.4,5,.65),.4,.7),h('#d8c494'),h('#9a7c48'));g=n.noise(4,5,.6);col=n.mix(n.mr(g,.52,.7,0,.6),col,h('#5a3a1e'));col=n.mix(n.ma('MULTIPLY',n.mr(n.attr('paint'),.3,.6),n.mr(n.noise(5,6,.7),.68,.46)),col,h('#c4200c'));col=n.mix(n.mr(n.attr('cav'),.35,.95,.9,0),col,h('#2a170c'));return n.bsdf(col,.42,n.bump(g,.5,.03),sss=.08,ssss=.05,coat=.2)
