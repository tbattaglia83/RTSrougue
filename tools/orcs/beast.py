from gear import *
def flame(name,c,h,r,seed=0,s=1.):
    """stylised fire: twisting SDF tongues with emission by height"""
    f=S(.014);rg=np.random.default_rng(seed)
    for i in range(9):
        a=rg.random()*6.28;d=r*rg.random()*.9;p=V(c)+V(math.cos(a)*d,math.sin(a)*d,0);H=h*(1-.55*d/r)*rg.uniform(.6,1.1);w=rg.normal(size=(4,3))*V(.12,.12,.03)*h
        f.tube([p,p+V(0,0,H*.3)+w[0]*.5,p+V(0,0,H*.65)+w[1],p+V(0,0,H)+w[2]*1.3],[r*.42,r*.38,r*.2,.012],14,k=.05)
    f.disp(lambda p:fbm(p-V(0,0,0),V(9,9,3.5)/max(h,.4)*.5,3,seed)*.05*min(h,1.),'f%d'%seed);return f.mesh(name,firemat(round(c[2],2),h))
@memo
def firemat(z0,h):
    n=NT('fire');t=n.new('ShaderNodeSeparateXYZ');n.put(t.inputs[0],n.obj());u=n.mr(t.outputs[2],z0-.05,z0+h);nz=n.noise(5,4,.6,n.scl(n.obj(),(1,1,.4)));lw=n.new('ShaderNodeLayerWeight');lw.inputs[0].default_value=.45
    q=n.ma('ADD',n.ma('ADD',n.ma('MULTIPLY',u,.65),n.ma('MULTIPLY',lw.outputs['Facing'],.55)),n.ma('MULTIPLY',nz,.25))
    c=n.ramp(q,[(.1,(1,.74,.1)),(.36,(1,.5,.012)),(.68,(1,.24,0)),(1,(.6,.06,0))]);e=n.new('ShaderNodeEmission');n.put(e.inputs[0],c);n.put(e.inputs[1],n.mr(q,.12,.9,1.9,.75));tr=n.new('ShaderNodeBsdfTransparent');m=n.new('ShaderNodeMixShader');n.put(m.inputs[0],n.mr(q,.62,.98,.92,0));n.t.links.new(tr.outputs[0],m.inputs[1]);n.t.links.new(e.outputs[0],m.inputs[2]);n.t.links.new(m.outputs[0],n.out.inputs[0]);return n.m
def banner(name,top,ex,L,down=(0,0,-1),a='#7a2413',b='#30100a',seed=1,out=(0,-1,0)):
    ob=flap(name,[V(top)+V(ex)*u for u in np.linspace(-.5,.5,6)],down,L,cloth(a,b,1.,1),60,70,.06,2,.16,.012,seed,out,taper=.25,curl=.1)
    me=ob.data;u=np.zeros(len(me.vertices),f32);t=u.copy();me.attributes['u'].data.foreach_get('value',u);me.attributes['t'].data.foreach_get('value',t);x=(u-.5)*2;y=t
    # emblem: tusked jaw + eyes hand painted
    y2=(y-.5)*1.5;d=np.maximum(np.hypot(x,y2)-.62,.56-np.hypot(x*1.02,y2+.2));d=np.minimum(d,np.abs(x)*1.6+np.abs(y2+.12)-.22)
    me.attributes.new('em','FLOAT','POINT').data.foreach_set('value',np.clip(.5-d/.08,0,1).astype(f32));return ob
def driver(skinm=None,grim=False):
    o,d=orc('driv',dict(pel=(0,.08,.32),che=(0,-.04,.82),hd=(0,-.36,1.1),hr=eul(-6,-3,-14),shL=(.45,-.05,1.0),shR=(-.45,0,1.02),elL=(.74,-.32,.72),haL=(.5,-.7,.7),elR=(-.82,-.1,1.2),haR=(-.98,-.5,1.5),
      hpL=(.2,.04,.3),hpR=(-.2,.04,.3),knL=(.62,-.3,.22),knR=(-.62,-.3,.22),ftL=(.7,-.22,-.2),ftR=(-.7,-.22,-.2),toL=(.3,-1,-.2),toR=(-.3,-1,-.2)),face='grim' if grim else 'roar',jaw=0 if grim else .75,tusk='R',paint='jaw',skinm=skinm or skin('#71603f','#7e3f22','#352c22'),
      hands={'L':('grip',(1,0,0),(0,.5,.6),.03),'R':('grip',(.25,-.62,.75),(-.6,.4,.1),.04)},fur_tip='#6b2d1a',braids=2,maneL=1.2,vox=.01)
    ax=nrm(V(.25,-.62,.75));w=S(.01);c=V(-.98,-.5,1.5);w.tube([c-ax*.5,c,c+ax*.55,c+ax*1.15],[.035,.034,.036,.03],12);w.disp(lambda p:fbm(p,9,3,1)*.01,'g');o.append(w.mesh('goad',wood(1)))
    m=S(.007);t=c+ax*1.12;m.cone(t-ax*.1,t+ax*.05,.05,.045);m.cone(t,t+ax*.4,.045,.006);m.tube([t,t+V(0,-.16,-.02),t+V(0,-.22,-.18)],[.035,.03,.008],10);o.append(m.mesh('goadt',iron()));return o,d
def beast(dskin=None,ban='#7a2413',split=False,rest=False,red=None):
    o=[];b=S(.021);bn=S(.014);ir=S(.012);nl=S(.012);b.tag='torso';bn.tag=ir.tag='head';hs_=1.55 if split else 1.32
    b.ell((0,-.75,2.0),(.98,.95,.9),k=.3);b.ell((0,.25,1.68),(.98,1.3,.82),k=.4);b.ell((0,1.3,1.6),(.86,.8,.8),k=.35)
    H=Fr((0,-2.3,1.5),eul(8,0 if rest else 4,0 if rest else -10),hs_);b.cone((0,-1.2,1.85),H(0,.2,.05),.8,.5,k=.35)
    E=lambda c,r,k=.12,m='u',R=None:b.ell(H(*c),V(r)*H.s,H.R if R is None else H.R@R,k=k,m=m);T=lambda P,r,k=.05,m='u':b.tube(H.pts(P),np.array(r,dtype=float)*H.s,12,k=k,m=m)
    b.tag='head';E((0,0,.05),(.42,.48,.4));E((0,-.42,-.12),(.32,.4,.27));E((0,-.76,-.13),(.27,.14,.21),k=.08);b.tag='jaw';E((0,-.35,-.38),(.27,.4,.14),k=.08);E((0,-.62,-.4),(.17,.14,.1),k=.07);b.tag='head'
    T([(-.2,-.5,-.27),(0,-.76,-.33),(.2,-.5,-.27)],[.03,.03,.03],k=.03,m='s');T([(-.38,.0,.2),(-.3,-.36,.2),(0,-.44,.16),(.3,-.36,.2),(.38,0,.2)],[.08,.12,.1,.12,.08],k=.07)
    for s in (1,-1):
        E((s*.34,-.12,-.14),(.13,.24,.22));E((s*.245,-.41,.06),(.09,.07,.065),k=.04,m='s');E((s*.12,-.88,-.12),(.065,.08,.055),k=.04,m='s');T([(s*.05,-.89,-.06),(s*.13,-.89,-.03),(s*.2,-.86,-.1)],[.03,.035,.025],k=.03)
        T([(s*.14,-.44,.03),(s*.25,-.46,.0),(s*.35,-.36,.05)],[.03,.035,.03],k=.03)
        for i in range(4): b.dent(H.pts([(s*(.06),-.52-i*.07,.17-i*.035),(s*.2,-.47-i*.07,.1-i*.02),(s*.29,-.42-i*.07,-.05)]),.024,.022)
        T([(s*.36,.05,.18),(s*.6,.1,.26),(s*.82,.16,.06),(s*.86,.18,-.12)],[.09,.14,.12,.04]);b.ell(H(s*.66,.03,.12),(.2,.05,.1),H.R@rot('y',s*30),k=.04,m='s')
        P=[(s*.24,-.5,-.3),(s*.5,-.8,-.42),(s*.72,-1.12,-.22),(s*.7,-1.28,.2),(s*.55,-1.22,.52)];E((s*.25,-.52,-.3),(.15,.15,.13));bn.tube(H.pts(P),V(.12,.13,.11,.07,.015)*H.s,26)
        q=spl(H.pts(P),40)
        for i in (12,16): ir.tor(q[i],q[i+1]-q[i],.125*H.s,.025)
        if s>0: ir.tube(q[30:40],np.linspace(.085,.02,10),raw=True)
        P=[(s*.16,-.72,-.2),(s*.3,-.95,-.12),(s*.36,-1.0,.12),(s*.28,-.92,.3)];bn.tube(H.pts(P),V(.07,.07,.05,.012)*H.s,16);E((s*.17,-.72,-.18),(.09,.09,.08),k=.05)
        # legs
        up=(s>0) and not rest;f=[(s*.6,-.8,1.55),(s*.72,-1.42,1.12),(s*.74,-1.3,.52)] if up else [(s*.6,-.8,1.55),(s*.74,-.98,.85),(s*.72,-.85,.14)]
        for A,r,bk in ((f,(.44,.3,.27),0),([(s*.5,1.3,1.5),(s*.68,1.05,.82),(s*.66,1.38,.14)],(.5,.3,.25),1)):
            b.tag=nl.tag='leg_'+('b' if bk else 'f')+('l' if s>0 else 'r');b.cone(A[0],A[1],r[0],r[1],k=.2);b.cone(A[1],A[2],r[1]*.95,r[2],k=.1);b.ell(A[1],r[1]*1.03,k=.08);a=V(A[2]);b.ell(a+V(0,-.05,-.02),(.34,.36,.17),k=.1)
            for i in range(3): an=(i-1)*.75;p=a+V(math.sin(an)*.28,-.08-math.cos(an)*.27,-.05);b.ell(p,(.13,.14,.12),k=.05);nl.ell(p+V(math.sin(an)*.09,-math.cos(an)*.09,-.01),(.1,.085,.1),k=0)
            for z in (.1,.2,.3): b.dent([a+V(-.3,-.1,z),a+V(0,-.33,z-.03),a+V(.3,-.1,z)],.022,.02)
            b.mtube('dirt',[a+V(0,0,-.1),a+V(0,0,.2)],[.5,.3],.2);b.tag='head'
    b.mtube('warm',H.pts([(0,-.8,-.12)]),.22,.12);b.mtube('warm',H.pts([(-.8,.16,.05),(-.7,.1,.1)]),.12,.05);b.mtube('warm',H.pts([(.8,.16,.05),(.7,.1,.1)]),.12,.05)
    b.mtube('paint',H.pts([(-.3,-.1,-.12),(-.33,-.3,-.18)]),.05,.02);b.mtube('paint',H.pts([(.3,-.1,-.12),(.33,-.3,-.18)]),.05,.02);b.mtube('paint',H.pts([(-.3,-.3,-.05),(-.24,-.5,-.12)]),.03,.015);b.mtube('paint',H.pts([(.3,-.3,-.05),(.24,-.5,-.12)]),.03,.015)
    b.tag='tail';b.tube([(0,1.95,1.9),(.05,2.3,1.8),(.15,2.45,1.4)],[.14,.09,.06],10,k=.1)
    b.disp(lambda p:fbm(p,3.5,4,3)*.03+ridge(p,8,2,5)*.01,'bb');sk_=skin('#5d5148','#6d3a2a','#2a231f','#c9bfa6');bo=b.mesh('beast',sk_,(.06,.25));o.append(bo);nl.disp(lambda p:fbm(p,12,3,2)*.012,'n');o.append(nl.mesh('beast_nail',bone('#3a2f26','#120b07')))
    bn.disp(lambda p:fbm(p,14,3,2)*.008,'n');o.append(bn.mesh('beast_tusk',bone()))
    for s in (1,-1):o.append(eyeball('beast_e%d'%s,H(s*.235,-.385,.045),.07*H.s,H.R@nrm(V(s*.55,-1,-.1)),eye('#ff7a1a',.9)))
    # forehead plate
    for i,(y,z,w,tl) in enumerate(((-.42,.235,.25,28),(-.2,.4,.32,45),(.06,.47,.32,75))): ir.box(H(0,y,z),(w*H.s,.165*H.s,.04),H.R@rot('x',90-tl-28),rd=.02);[ir.ell(H(s*w*.8,y-.03,z+.045),.034) for s in (1,-1)]
    ir.disp(lambda p:fbm(p,6,3,2)*.02,'i')
    def ln(p): h_=np.linalg.norm(p-H(0,-.36,-.05),axis=1);return ((p[:,2]>.62)&(h_>.74)&(np.linalg.norm(p-V(.74,-1.3,.6),axis=1)>.55)&~((np.abs(p[:,0])<.62)&(p[:,2]>2.1)&(p[:,1]>-.2)&(p[:,1]<1.4)))*1.
    r,n=scatter(bo,46000,3,ln);rg=np.random.default_rng(3);low=np.clip((1.75-r[:,2])/.8,0,1);nk=np.clip((-r[:,1]-.9)/.6,0,1);L=(.24+.34*low+.25*nk)*rg.uniform(.7,1.15,len(r));L*=np.where(r[:,2]<.95,.5,1);g_=V(0,.45,-1.);d=n*.55+(g_-n*(n@g_)[:,None])
    fm=fur('#120c0a','#7d4a28','#3b2f2a',.4);o.append(hair('beast_fur',r,d,L,.0075,fm,8,(0,.05,-1.2),.07,42,.8,3,curlamp=.02))
    r=np.array([H(x,.12+.25*u,.42-.5*x*x) for x,u in zip(rg.normal(size=2600)*.17,rg.random(2600))]);o.append(hair('beast_lock',proj(b,r,-.01)[0],H.R@V(0,-.6,1)+rg.normal(size=(2600,3))*.25,rg.uniform(.3,.55,2600),.0075,fur('#120c0a','#a0602c','#5b2a16'),9,(0,-.2,-1.6),.05,40,.8,4))
    q=np.array([V(.15,2.45,1.42)]*500)+rg.normal(size=(500,3))*.04;o.append(hair('beast_tail',q,V(0,0,-1)+rg.normal(size=(500,3))*.15,.55,.007,fm,8,(0,0,-.3),.05,40,.8,4))
    ir.tag='torso'
    for y in (-.02,1.15):
        t=np.linspace(0,2*np.pi,21)[:-1];s_,X_,N_=strap('bstrap%d'%(y*10),b,[(1.3*math.cos(a),y,1.65+1.2*math.sin(a)) for a in t],.17,.035,leather('#50301c','#1f1109'),off=.13);o.append(s_)
        for i in range(0,len(X_),8): ir.ell(X_[i]+N_[i]*.03,.035,k=0)
    # flank planks
    w=S(.014);w0=w
    if split: w=S(.014);w.tag='flank'
    for s in (1,-1):
        Y=np.linspace(-.05,1.2,6);P=np.stack([np.full(6,s*1.4),Y,np.full(6,1.85)],1);X_,N_=proj(b,P,.25 if split else .2)
        for i in range(6):
            n_=nrm(N_[i]*V(1,.3,.4));up_=nrm(V(0,0,1)-n_*n_[2]);R=np.stack([n_,np.cross(up_,n_),up_],1);R=R@rot('x',rg.normal()*5);w.box(X_[i]-up_*.14,(.035,.105,.42+.07*rg.normal()),R,rd=.02)
            for z in (.12,-.3): ir.ell(X_[i]+up_*z+n_*.045,.035)
        w.mtube('paint',[X_[1]+V(s*.05,0,-.3),X_[2]+V(s*.05,.1,-.5),X_[4]+V(s*.05,-.1,-.5),X_[4]+V(s*.05,0,-.25)],.06,.015)
        for z in (.12,-.3): ir.tube([X_[i]+N_[i]*V(1,.3,.3)*.035+V(0,0,z) for i in range(6)],[.03]*6,16)
    if split: w.disp(lambda p:fbm(p,(5,5,5),4,7)*.022,'w');o.append(w.mesh('flankw',wood(2,red or '#b02412','#4a0f08','#e6d8b4')));w=w0
    ir.tag='torso'
    if split:   # red caparison with a painted fringe
        for sd in (1,-1):
            nu,nv=70,60;U,W=np.meshgrid(np.linspace(-.42,1.62,nu),np.linspace(0,1,nv),indexing='ij');hem=.12*np.abs(((U*2.6)%1)*2-1)+.05*fbm(np.stack([U,U*0,U*0],-1),4,3);Zz=2.62-W*(1.5+hem*1.2);P=np.stack([sd*(1.0+.55*np.sin(W*2.2)),U,Zz],-1).reshape(-1,3);X_,N_=proj(b,P,.17);X_[:,2]=X_[:,2]*.4+P[:,2]*.6;
            G=X_.reshape(nu,nv,3)
            for _ in range(60): H_=np.pad(G,((1,1),(1,1),(0,0)),'reflect',reflect_type='odd');G=.5*G+.125*(H_[2:,1:-1]+H_[:-2,1:-1]+H_[1:-1,2:]+H_[1:-1,:-2])
            X_=G.reshape(-1,3);X_[:,0]+=sd*(.13+.035*np.sin(U.ravel()*9)*W.ravel()+fbm(X_,(2,5,1.2),3,4)*.04)
            i,j=np.meshgrid(np.arange(nu-1),np.arange(nv-1),indexing='ij');i=i.ravel();j=j.ravel();w_=W.ravel();u_=U.ravel();em=np.clip(.5+(.10-np.abs(w_-.80-.09*(np.abs(((u_*2.6)%1)*2-1)-.5)))/.05,0,1)*(w_>.6)
            ob=mkmesh('cap%d'%sd,X_,np.stack([i*nv+j,(i+1)*nv+j,(i+1)*nv+j+1,i*nv+j+1],1),cloth(red or '#b8240f','#6a130a',1.,1),{'t':w_*.7,'u':u_,'em':em});m=ob.modifiers.new('s','SOLIDIFY');m.thickness=.03;o.append(ob)
    # howdah
    Z=2.72;cy=.55
    for y in (-.25,1.3): w.tube([(-.85,y,2.45),(-.45,y,2.62),(.45,y,2.62),(.85,y,2.45)],[.09,.1,.1,.09],10)
    for i in range(9): w.box((rg.normal()*.02,cy-.84+i*.21,Z+rg.normal()*.008),(.92+rg.normal()*.05,.098,.04),rot('z',rg.normal()*1.2),rd=.018)
    for x in (-.86,.86):
        for y in (cy-.8,cy+.05,cy+.85): w.tube([(x,y,Z-.15),(x*1.03,y,Z+.35),(x*1.06,y+rg.normal()*.03,Z+.72+rg.random()*.15)],[.055,.05,.04],8)
        for j,z in enumerate((.18,.36,.54)): w.box((x*1.09,cy+rg.normal()*.03,Z+z),(.025,.95+rg.normal()*.06,.075),rot('x',rg.normal()*2),rd=.015)
    for x in (-.42,.42):
        w.tube([(x,.0,Z),(x*.95,.42,Z+.92)],[.075,.06],8);w.tube([(x,.95,Z),(x*.95,.47,Z+.92)],[.075,.06],8);w.tube([(x*1.05,-.1,Z+.07),(x*1.05,1.1,Z+.07)],[.075]*2,6)
    w.tube([(-.55,.45,Z+.8),(.55,.45,Z+.8)],.075,6)
    a0=V(0,-.35,Z+.42);a1=V(0,1.5,Z+1.75);wa=S(.014) if split else w;wa.tube([a0,(a0+a1)/2+V(0,0,-.03),a1],[.11,.085,.065],14)
    w.disp(lambda p:fbm(p,(5,5,5),4,7)*.022+ridge(p,(14,3,3),2,3)*.006,'w');o.append(w.mesh('howdah',wood(1,'#7a5230','#3b2412','#c8b48a')));
    if split: wa.disp(lambda p:fbm(p,(5,5,5),4,7)*.02,'w');o.append(wa.mesh('catarm',wood(1,'#7a5230','#3b2412')))
    # pot, counterweight net of rocks
    pc=a1+V(0,.03,.02);ir2=S(.013);rev(ir2,pc,(0,.0,1),[(0,-.02),(.2,.03),(.29,.17),(.28,.32),(.32,.38)],[.03,.03,.03,.03,.04]);ir2.tor(pc+V(0,0,.2),(0,0,1),.3,.022);ir2.disp(lambda p:fbm(p,8,3,2)*.015,'p');o.append(ir2.mesh('pot',iron('#3a3634',.5,10)))
    o.append(flame('potfire',pc+V(0,0,.3),.95,.27,3));rk=S(.018)
    for p in rg.normal(size=(7,3))*.12: rk.ell(a0+V(0,-.05,-.22)+p,rg.uniform(.1,.15,3),k=.02)
    rk.disp(lambda p:fbm(p,7,4,2)*.04,'r');o.append(rk.mesh('cwt',rock()))
    o+=parts(ir,'tusker',iron(),True,'iron') if split else [ir.mesh('beast_iron',iron())]
    RP=[[a0+V(.17*math.cos(a),-.05+.17*math.sin(a),.1-.45*u) for u,a in zip(np.linspace(0,1,40),np.linspace(k,k+2.5,40))] for k in np.arange(6)*1.05]
    RP+=[[V(0,.45,Z+.8)+V(.0+x,.1*math.cos(a),.1*math.sin(a)) for a,x in zip(np.linspace(0,28,90),np.linspace(-.13,.13,90))]]
    for s in (1,-1): 
        q=spl(H.pts([(s*.72,-1.12,-.16)]) +[(s*.95,-1.7,1.9),(s*.35,-1.62,2.98)],30);RP.append(q)
        for y in (-.25,.6,1.35): RP.append(spl([(s*.86,y,Z),(s*1.12,y,2.2),(s*1.16,y+.03,1.8)],14))
    if split: rn=[p for p in RP if len(p)==30];o.append(rope('catrope',RP[:7],.022,ropem()));o.append(rope('reins',rn,.022,ropem()));RP=[p for p in RP[7:] if len(p)!=30]
    o.append(rope('bropes',RP,.022,ropem()))
    w=S(.012);w.tube([(-.8,1.35,Z-.1),(-.86,1.42,Z+1.2),(-.84,1.46,Z+2.5)],[.05,.045,.035],10);w.tube([(-1.5,1.38,Z+2.28),(-.84,1.4,Z+2.36),(-.12,1.38,Z+2.3)],[.03,.035,.03],10);o.append(w.mesh('bpole',wood(2)))
    o.append(banner('bbanner',(-.8,1.3,Z+2.26),(1.25,0,.02),1.45,(.1,-.12,-1),a=ban,seed=3))
    d,_=driver(dskin,rest);group(d,(0,-1.02,2.72),None,1.05 if split else .92)
    if not split: o+=d;return o,dict(pot=pc+V(0,0,.6),H=H)
    # ---- named parts
    n='tusker';sk2=bo.data.materials[0];keep=[];N={x.name:x for x in o};FT=['torso','head','jaw','tail','leg_fl','leg_fr','leg_bl','leg_br']
    out=parts(b,n,sk2,gap=.09)+parts(nl,n,bone('#3a2f26','#120b07'),True,'nails')
    pm=dict(beast_tusk='head',beast_e1='head',beast_lock='head',beast_tail='tail',cap1='flank',**{'cap-1':'flank','beast_e-1':'head'},flankw='flank',howdah='howdah',catarm='catapult',pot='catapult',potfire='catapult',cwt='catapult',catrope='catapult',reins='reins',bropes='howdah',bpole='banner',bbanner='banner')
    for x in o:
        k=x.name
        if k in('beast','beast_nail','beast_fur'): continue
        if k.startswith('bstrap'): x.name=f'{n}.torso.{k}'
        elif k in pm: x.name=f'{n}.{pm[k]}.{k}'
        out.append(x)
    P=np.zeros(len(N['beast_fur'].data.points)*3,f32);N['beast_fur'].data.position_data.foreach_get('vector',P);P=P.reshape(-1,8,3);q0=P[:,0];P=P[~((np.abs(q0[:,0])>.45)&(q0[:,1]>-.5)&(q0[:,1]<1.66)&(q0[:,2]>1.35)&(q0[:,2]<2.75))];tg=tagof(b,P[:,0]);tg=np.where((tg!='head')&(tg!='jaw')&(tg!='tail')&(P[:,0,2]>1.25),'torso',tg)
    for t in np.unique(tg): out.append(curves(f'{n}.{t}.fur',P[tg==t],.0085,fm))
    for k in('beast','beast_nail','beast_fur'): bpy.data.objects.remove(N[k])
    for x in d: x.name=f'{n}.rider.{x.name}'
    J=dict(fire=pc+V(0,0,.6),neck=H(0,.35,.1),jaw=H(0,-.05,-.3),head=H.o,catapult=V(0,.45,Z+.8),tail=V(0,1.95,1.9),rider=V(0,-1.02,2.75),**{'leg_'+a:V(x,y,1.45) for a,x,y in (('fl',.6,-.8),('fr',-.6,-.8),('bl',.5,1.3),('br',-.5,1.3))})
    return out+d,J
def ghoul(name,J,seed=0,claw=1.,hs=1.):
    b=S(.0085);bn=S(.006);fl=S(.008);o=[];rg=np.random.default_rng(seed)
    j=dict(pel=(0,.3,.85),che=(0,-.05,1.2),nk=(0,-.35,1.4),hd=(0,-.62,1.42),hr=eul(-5),shL=(.3,-.12,1.32),shR=(-.3,-.12,1.32),elL=(.75,-.1,1.3),elR=(-.75,-.1,1.3),haL=(.85,-.65,.95),haR=(-.85,-.65,.95),hfL=(.1,-1,-.3),hfR=(-.1,-1,-.3),hnL=(0,-.3,1),hnR=(0,-.3,1),
      knL=(.32,-.05,.62),knR=(-.32,-.05,.62),anL=(.34,.42,.3),anR=(-.34,.42,.3),ftL=(.36,.2,.04),ftR=(-.36,.2,.04),legs=True);j.update(J);j={k:V(v) if k not in('hr','legs') else v for k,v in j.items()}
    P,C,N=j['pel'],j['che'],j['nk'];up=nrm(C-P);X=nrm(j['shL']-j['shR']);Y=nrm(np.cross(up,X));Z=np.cross(X,Y);B=np.stack([X,Y,Z],1);q=lambda x,y,z:C+B@V(x,y,z);H=Fr(j['hd'],j['hr'],1.12*hs)
    b.ell(P,(.17,.14,.15),B,k=.06);b.ell(C,(.25,.22,.33),B,k=.08);b.cone(P,q(0,.03,-.2),.1,.13,k=.1);b.ell(q(0,-.1,-.33),(.14,.12,.12),B,k=.06,m='s')
    for s in (1,-1):
        for i in range(6): z=.2-i*.085;b.dent([q(s*.03,.23,z+.05),q(s*.22,.12,z+.03),q(s*.26,-.06,z),q(s*.12,-.21,z-.04)],.016,.013)
    sp=spl([P+B@V(0,.13,0),q(0,.19,-.15),q(0,.205,.15),N+B@V(0,.1,.02),H(0,.3,.12)],13)
    for i,p in enumerate(sp): b.ell(p,(.035,.05,.04),B,k=.03);bn.cone(p,p+B@V(0,.09+.03*math.sin(i),.05),.018,.003,k=0) if 1<i<11 else 0
    b.tube([q(0,0,.2),N,H(0,.15,-.02)],[.14,.105,.12],12,k=.09)
    for s in (1,-1): b.tube([q(s*.12,-.12,.25),N+B@V(s*.08,-.07,0),H(s*.1,.05,-.1)],[.03,.028,.03],10,k=.03)
    for i in range(4): 
        for s in (1,-1):p=N*(1-i*.2)+q(0,0,.2)*(i*.2);b.dent([p+B@V(s*.1,-.05,.03),p+B@V(s*.115,.02,-.02)],.012,.025)
    E=lambda c,r,k=.06,m='u':b.ell(H(*c),V(r)*H.s,H.R,k=k,m=m);T=lambda P,r,k=.025,m='u':b.tube(H.pts(P),np.array(r)*H.s,16,k=k,m=m)
    E((0,.13,.07),(.175,.32,.16));E((0,-.14,.06),(.17,.2,.115));E((0,-.05,-.1),(.13,.2,.1))
    lo=[(-.165,-.0,-.14),(-.14,-.2,-.3),(0,-.33,-.37),(.14,-.2,-.3),(.165,-.0,-.14)];upp=[(-.17,-.02,-.02),(-.145,-.24,.015),(0,-.34,.04),(.145,-.24,.015),(.17,-.02,-.02)]
    T(lo,[.05,.055,.05,.055,.05],k=.05);E((0,-.14,-.33),(.12,.17,.045),k=.05);E((0,-.2,-.13),(.125,.2,.11),k=.025,m='s');E((0,-.02,-.12),(.09,.14,.07),k=.03,m='s');T(upp,[.03,.035,.035,.035,.03]);T([V(p)+V(0,-.005,.035) for p in lo],[.028]*5)
    for s in (1,-1):
        T([(s*.17,-.02,-.02),(s*.185,.03,-.08),(s*.165,0,-.14)],[.03,.028,.03]);b.dent(H.pts([(s*.05,-.26,.1),(s*.12,-.2,.12),(s*.165,-.08,.08)]),.03,.03);b.dent(H.pts([(s*.06,-.27,.125),(s*.13,-.2,.15),(s*.17,-.08,.11)]),.012,-.012)
        b.dent(H.pts([(s*.03,-.33,.07),(s*.05,-.33,.09)]),.014,.03);b.dent(H.pts([(s*.02,-.22,.17),(s*.06,.05,.23),(s*.05,.3,.2)]),.014,-.012);b.dent(H.pts([(s*.1,-.1,.17),(s*.14,.1,.17),(s*.12,.3,.12)]),.01,-.009)
    b.mtube('warm',H.pts(upp),.05,.03);b.mtube('warm',H.pts(lo),.05,.03);b.mtube('warm',H.pts([(0,-.15,-.15)]),.16,.03)
    U=spl(H.pts(upp),19);D=spl(H.pts([V(p)+V(0,-.0,.04) for p in lo]),17);z=H.R@V(0,0,1);bk=H.R@V(0,1,0)
    for i,p in enumerate(U[1:-1]): L=(.075+.07*(i%3==1)+rg.random()*.03)*H.s;bn.tube([p+bk*.012,p-z*L*.6-bk*.01,p-z*L+bk*.022],[.0135,.011,.002],6)
    for i,p in enumerate(D[1:-1]): L=(.07+.06*(i%3==0)+rg.random()*.03)*H.s;bn.tube([p+bk*.012,p+z*L*.6-bk*.012,p+z*L+bk*.02],[.0135,.011,.002],6)
    fl.tube(H.pts([(0,.02,-.17),(0,-.2,-.24),(.03,-.36,-.2),(.06,-.47,-.29)]),V(.05,.045,.03,.01)*H.s,14);o.append(fl.mesh(name+'_tg',flesh('#7d1f2c')))
    for k,s in (('L',1),('R',-1)):
        a,e,hd=j['sh'+k],j['el'+k],j['ha'+k];b.ell(a,.105,k=.07);b.cone(a,e,.075,.055,k=.05);b.ell(a*.6+e*.4,(.07,.07,.15),frame_to(e-a),k=.04);b.ell(e,.068,k=.03);b.cone(e,hd,.062,.042,k=.03);fd=nrm(hd-e);b.ell(e+fd*.17,(.07,.066,.15),frame_to(fd),k=.04)
        for t in (0,2.,4.): Rf=frame_to(fd);u=Rf@V(math.cos(t),math.sin(t),0);b.dent([e+u*.05,hd+u*.04],.01,-.008)
        f=nrm(j['hf'+k]);n=nrm(j['hn'+k]-f*np.dot(j['hn'+k],f));t=np.cross(f,n);b.ell(hd+f*.05,(.075,.1,.04),np.stack([t,f,n],1),k=.03)
        for i in range(4):
            u=(i-1.5)/1.5;d=nrm(f+t*u*.55);p=hd+f*.09+t*u*.055;L=.17*claw;p1=p+nrm(d+n*.55)*L;p2=p1+nrm(d-n*.45)*L*.9;p3=p2+nrm(d-n*1.4)*L*.55;b.tube([p,p1,p2,p3],[.028,.026,.022,.018],12,k=.014);b.ell(p1,.03,k=.01);b.ell(p2,.026,k=.01);bn.tube([p2*.3+p3*.7+n*.008,p3+nrm(d-n)*.06,p3+nrm(d*.6-n*1.5)*.15*claw],[.02,.015,.002],8);b.mtube('warm',[p2,p3],.03,.02)
        d=nrm(t*-s*1.+f*.3);p=hd+d*.05;p1=p+d*.12+n*.02;b.tube([p,p1,p1+nrm(f-n*.6)*.1],[.028,.024,.018],8,k=.014);bn.tube([p1+nrm(f-n*.6)*.08,p1+nrm(f-n*.7)*.2],[.018,.002],5)
        if j['legs']:
            kn,an,ft=j['kn'+k],j['an'+k],j['ft'+k];h=P+X*s*.1;b.cone(h,kn,.11,.065,k=.06);b.ell(kn,.068,k=.03);b.cone(kn,an,.065,.036,k=.03);b.ell(kn*.65+an*.35,(.06,.06,.13),frame_to(an-kn),k=.04);b.cone(an,ft,.038,.045,k=.03)
            for i in range(3): d=nrm(V((i-1)*.5+s*.1,-1,-.03));b.tube([ft,ft+d*.12+V(0,0,.04),ft+d*.21],[.035,.03,.02],8,k=.02);bn.tube([ft+d*.19+V(0,0,.01),ft+d*.3-V(0,0,.02)],[.02,.003],5)
            b.mtube('dirt',[ft],.12,.12)
        b.mtube('dirt',[hd+f*.1],.05,.14)
    b.disp(lambda p:fbm(p,9,3,seed)*.008+ridge(p,18,2,3)*.003,'g%d'%seed);o.append(b.mesh(name,pale()));bn.disp(lambda p:fbm(p,30,2,1)*.0015,'t');o.append(bn.mesh(name+'_tee',bone('#d9cfae','#5a3a20')));return o
