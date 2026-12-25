from units import *
def tg(obs,part):
    for x in flat(obs):
        if 'part' not in x: x['part']=part
    return obs
def rstones(n,rx,ry,k=12,em=2.2,seed=1,path=True):
    """ring of runestones lying around a building (part 'runes')"""
    rg=np.random.default_rng(seed);it=[];PS=[];an=np.linspace(0,6.2832,11);ci=lambda x,y,q:[(x+q*math.cos(t),y+q*math.sin(t)) for t in an]
    G=[[ci(0,0,.75),ci(0,0,.2)],[[(0,-.9),(0,.9)],[(-.7,.55),(0,-.1),(.7,.55)],[(-.7,.05),(0,-.6),(.7,.05)]],[[(0,-.9),(.75,0),(0,.9),(-.75,0),(0,-.9)],ci(0,0,.2)],[ci(-.55,-.4,.2),ci(.55,-.4,.2),ci(0,.55,.2),[(-.3,-.4),(.3,-.4)]],[[(.085*t*math.cos(t),.085*t*math.sin(t)) for t in np.linspace(0,9.4,22)]],[[(x,y0+.22*math.sin(x*5)) for x in np.linspace(-.85,.85,18)] for y0 in (-.35,.35)]]
    for i in range(k):
        a=(i+.5)*6.2832/k;x,y=rx*math.cos(a),ry*math.sin(a);R=rot('z',math.degrees(math.atan2(y/ry,x/rx))+90)@rot('x',24+rg.normal()*3)@rot('z',rg.normal()*4);h_=V(.26,.2,.1)*rg.uniform(.92,1.15);c=V(x,y,.11);it.append((c,h_,R))
        for g in G[(i*5+i//6)%6]: PS.append(np.array([c+R@V(u*.155,v*.125,h_[2]+.012) for u,v in g]))
    ln=[np.array([(rx*1.0*math.cos(a),ry*1.0*math.sin(a),.05) for a in np.linspace(0,6.2832,120)])]
    return tg([bricks(n+'_rst',it,blockm(moss=.2),.05,.012,seed=seed+4),tubemesh(n+'_glyph',PS+ln,[.024]*len(PS)+[.018],emit((.04,.36,1),em),5)],'runes')
def ringwall(B,c,r0,r1,z0,z1,ch=.26,wd=.42,th=.11,hole=None):
    z=z0;q=0
    while z<z1-.04:
        c_=min(ch*B.rg.uniform(.9,1.1),z1-z);c_=z1-z if z1-z-c_<.1 else c_;r=r0+(r1-r0)*(z-z0)/(z1-z0);n=max(6,int(6.283*r/wd))
        for i in range(n):
            a=(i+.5*(q%2)+B.rg.normal()*.05)*6.2832/n
            if hole and hole(a,z+c_/2): continue
            B.st.append((V(c)+V(r*math.cos(a),r*math.sin(a),z+c_/2),V(6.283*r/n/2*.97,th,c_/2-.012),rot('z',math.degrees(a)+90)@eul(B.rg.normal()*1.5,0,B.rg.normal()*1.5)))
        z+=c_;q+=1
def flag(n,p,h_,L=.95,ang=20,s=.42):
    """pole with a swallow-tailed flag (part 'flag')"""
    p=V(p);d=V(math.cos(math.radians(ang)),math.sin(math.radians(ang)),0);w=S(.012);w.cone(p,p+V(0,0,h_),.045,.035);w.disp(lambda q:fbm(q,8,2,1)*.004,'fp');b=S(.01);b.ell(p+V(0,0,h_+.05),.075,k=0)
    f=flap(n+'_flag',[p+V(0,0,h_-.03-s*1.7*x) for x in np.linspace(0,1,6)],d,L,hcloth(dev='#f0b83c'),40,60,.05,1.2,.0,.016,3,out=(-d[1],d[0],0));me=f.data;N=len(me.vertices);u=np.zeros(N,f32);v=u.copy();me.attributes['u'].data.foreach_get('value',u);me.attributes['t'].data.foreach_get('value',v);co=np.zeros(N*3,f32);me.vertices.foreach_get('co',co);co=co.reshape(-1,3)
    co-=(d*((.5-np.abs(u-.5))*2*np.clip(v-.55,0,1)*L*.75)[:,None]).astype(f32);co[:,2]-=.1*v*v;me.vertices.foreach_set('co',co.ravel());de=beld((v-.33)*L,-(u-.5)*s*1.7,s*1.35);me.attributes.new('em','FLOAT','POINT').data.foreach_set('value',np.clip(.5-de/.015,0,1).astype(f32));me.attributes.new('em2','FLOAT','POINT').data.foreach_set('value',((np.abs(u-.5)>.43)*1.).astype(f32))
    f['part']='flag';return [w.mesh(n+'_pole',wood(2)),b.mesh(n+'_knob',hbrass()),f]
def base(o,n,rx,ry,on_clod,runes,excl,path=(0,-2.)):
    if runes: o+=rstones(n,rx+.35,ry+.35)
    if on_clod: o+=tg(clod(n,rx+.75,ry+.75,2.3,5,path,False,excl),'clod')
def fin(o,pos,rt,sc,info):
    o=flat(o);tg(o,'body');T=place(o,pos,rt,sc);return o,{k:T(v) for k,v in info.items()}
def keep(pos=(0,0,0),rt=0.,pose='rest',sc=1.,on_clod=False,runes=True,glow=1.5):
    """main hall in rest form. parts body, bell, flag, runes, clod. door -Y"""
    o,i=hall((0,0,0),0,1.,on_clod,False,glow)
    for x in o:
        for k,p in (('_bell','bell'),('_pen','flag'),('_clod','clod'),('_gr','clod')):
            if k in x.name: x['part']=p
    if runes: o+=rstones('hall',4.45,3.7,16)
    return fin(o,pos,rt,sc,i)
def pane_door(B,F,w,h_,boards=5,blue=False):
    (B.bl if blue else B.bm).extend([(F(-w/2+(i+.5)*w/boards,0,h_/2),V(w/boards/2-.008,.045,h_/2),F.R) for i in range(boards)])
    for z in (.25,.75): B.ir.tube([F(-w*.45,-.06,h_*z),F(w*.3,-.06,h_*z)],[.035,.025],5,k=0)
    B.br.tor(F(w*.3,-.08,h_*.5),F.R@V(0,1,.2),.05,.016);o=F.R@V(0,-1,0)
    for s in (1,-1): B.bm.append(beam(F(s*(w/2+.07),-.03,0),F(s*(w/2+.07),-.03,h_+.05),.15,.17,o))
    B.bm.append(beam(F(-w/2-.2,-.04,h_+.1),F(w/2+.2,-.04,h_+.1),.18,.2,o))
@memo
def thatchm():
    n=NT('thatch');lp=n.new('ShaderNodeAttribute',attribute_name='lp').outputs['Vector'];g=n.noise(4,5,.7,n.scl(lp,(26,26,1.2)));c=n.mix(n.mr(g,.35,.65),h('#a87a30'),h('#ecc870'));c=n.mix(n.mr(n.attr('rnd'),.3,1,0,.45),c,h('#b98a3c'));c=n.mix(n.mr(n.noise(1.3,5),.5,.7,0,.45),c,h('#8a7038'));c=n.mix(n.ma('MULTIPLY',ao(n,.12),.75),c,h('#4a3010'));return n.bsdf(c,.75,n.bump(g,.9,.03),spec=.25)
def cottage(pos=(0,0,0),rt=0.,pose='rest',sc=1.,on_clod=False,runes=True,glow=1.5,tight=False):
    """low thatched cottage, wind wheel and a small field. parts body, wheel, runes, clod. door -Y"""
    n='cot';B=Build(n,5);o=B.o;rg=B.rg;cx=-.62 if tight else -1.0;W,D=1.15,.95;I=np.eye(3)
    F0=Fr((cx,.35,0));o.append(solid(n+'_co',[(F0(0,0,.25),(W,D,.25),I)],darkm()));o.append(solid(n+'_pl',[(F0(0,0,1.05),(W+.02,D+.02,.58),I)],plaster()))
    fr=[(0,D,W),(90,W,D),(180,D,W),(-90,W,D)]
    for i,(a,dd,w) in enumerate(fr):
        R=rot('z',a);F=Fr(F0.o+R@V(0,-dd,0),R);B.wall(F,-w-.04,w+.04,0,.5,.25,.42,.1,0,(lambda x,z:abs(x+.35)<.4,) if i==0 else ());G=Fr(F(0,-.05,0),R);out=R@V(0,-1,0);bb=lambda a_,c_,ww=.13:B.bm.append(beam(G(*a_),G(*c_),ww,.12,out))
        bb((-w-.08,0,.56),(w+.08,0,.56),.13) if i else (bb((.1,0,.56),(w+.08,0,.56)),bb((-w-.08,0,.56),(-.8,0,.56)));bb((-w-.08,0,1.6),(w+.08,0,1.6));[bb((x,0,.5),(x,0,1.6)) for x in (-w,w)]
        if i==0: pane_door(B,Fr(F(-.35,-.06,0),R),.66,1.25,4,True);B.window(Fr(F(.6,-.1,.98),R),.44,.46)
        elif i<3: B.window(Fr(F(0,-.1,.98),R),.4,.44,shut=False);bb((-w+.1,0,.6),(-w*.45,0,1.35),.1);bb((w-.1,0,.6),(w*.45,0,1.35),.1)
    # thatch: fat overlapping bundles, hipped and sagging
    R_=Fr(F0(0,0,1.5));hw,ln,rise=1.5,1.36,1.75
    def Ps(q):
        def P(u,t): y=-1+2*u;L=ln*(1-.42*t);b=math.sin(math.pi*u);return R_(q*(hw*(1-t)**.85+.05)*(1-.12*(1-b)),y*L*(1 if q>0 else -1),rise*(t**1.12)+.12*(1-b)*t-.12*b*(1-t)+.1*(1-t)**4)
        return P
    def Pe(q):
        def P(u,t):
            if tight and q<0: t=.56+.44*t                                # game: half-hipped front, the gable and the door show
            y=-1+2*u;w=(hw*(1-t)**.85+.05);return R_(-q*y*w*.86,q*(ln*(1-.42*t)+.05*math.cos(y*1.5)),rise*(t**1.12)+.1*(1-t)**4)
        return P
    th=[]
    Hf=Pe(-1)
    for P in (Ps(1),Ps(-1),Hf,Pe(1)):
        for c,h_,R in slope(P,.95 if tight and P is Hf else 2.2,.3,.3,rg): th.append((c+R@V(0,0,.05),V(h_[0]*1.05,.34,.085),R))
        o.append(under(n+'_u%d'%len(th),P))
    for i in range(9): u=i/8;th.append((R_(0,(-1+2*u)*ln*.62,rise+.1+.09*(2*u-1)**2),V(.3,.17,.12),rot('x',(2*u-1)*8)))
    o.append(bricks(n+'_thatch',th,thatchm(),.05,.03,(-1,-.8,-.3,.3,.8,1),6))
    for s in (1,-1): B.bm.append(beam(R_(s*.3,-ln*.66,rise+.2),R_(-s*.3,-ln*.66,rise+.62),.1,.08));B.bm.append(beam(R_(s*.3,ln*.66,rise+.2),R_(-s*.3,ln*.66,rise+.62),.1,.08))
    if tight:
        gx=lambda z:hw*.93*(1-min(1,max(0,(z-1.5)/rise))**.9)**.85-.1;ps=[(V(cx,.35-D+.02,1.62+k*.12),V(gx(1.62+k*.12),.05,.065),I) for k in range(9)];o.append(solid(n+'_gab',ps,plaster()));gf=Fr((cx,.35-D-.06,0))
        for s in (1,-1): B.bm.append(beam(gf(s*(gx(1.62)+.06),0,1.6),gf(s*(gx(2.55)+.04),0,2.6),.13,.12,(0,-1,0)));B.bm.append(beam(gf(s*.42,0,1.62),gf(s*.42,0,2.3),.09,.1,(0,-1,0)))
        B.window(Fr(gf(0,-.04,2.02),I),.46,.5,shut=False)
    # stumpy chimney
    for r in range(8): z=1.85+r*.2;c=F0(.62+.03*math.sin(r),.45,z+.25);[B.st.append((c+rot('z',r*5)@(V(q*.13,0,0) if r%2 else V(0,q*.13,0)),V(.13 if r%2 else .27,.27 if r%2 else .13,.1),rot('z',r*5))) for q in (1,-1)]
    # field with fence
    fx,fy=(1.34,-.35) if tight else (1.62,-.35);fw,fd=(.62,1.45) if tight else (1.05,1.55);sl=S(.018)
    for i in ((1.05,1.95) if tight else range(4)): x=fx-.78+i*.52;sl.tube([(x,fy-fd+.15,.03),(x,fy,.07),(x,fy+fd-.15,.03)],.17,8,k=.05)
    sl.disp(lambda p:fbm(p,6,4,3)*.05,'soil');nn=NT('soil');o.append(sl.mesh(n+'_soil',nn.bsdf(nn.mix(nn.noise(6,5),h('#7a4c2a'),h('#3e2412')),.95,nn.bump(nn.noise(16,5),.7,.03))));rt_=[];dr=[]
    for i in ((1.05,) if tight else (0,1)):
        for k in range(620 if tight else 420): rt_.append((fx-.78+i*.52+rg.normal()*.09,fy+rg.uniform(-fd+.2,fd-.2),.14));dr.append((rg.normal()*.16,rg.normal()*.16-.05,1))
    m=NT('wheat');t=m.attr('ht');m.bsdf(m.mix(m.mr(t,.1,.6),h('#8a8a30'),h('#f2c048')),.6);wh=hair(n+'_wheat',rt_,dr,rg.uniform(.5,.72,len(rt_)),.014,m.m,9,(0,-.1,-.35),.04,0,seed=2,taper=False);tt=np.tile(np.linspace(0,1,9),len(rt_));wh.data.attributes['radius'].data.foreach_set('value',np.where(tt>.68,.026,.008).astype(f32));o.append(wh)
    pk=S(.012);gr=S(.012)
    for i in range(5):
        x,y=fx+.26,fy-fd+.35+i*.6;q=rg.uniform(.15,.21);[pk.ell((x+.5*q*math.cos(a),y+.5*q*math.sin(a),.12+q*.75),(q*.6,q*.6,q*.75),k=.015) for a in np.arange(8)*.785]
        gr.cone((x,y,.12+q*1.3),(x+.03,y+.03,.24+q*1.4),.03,.02);x=fx+(.26 if tight else .78);y+=.3 if tight else 0;[gr.ell((x+.09*math.cos(a),y+.09*math.sin(a),.2),(.11,.05,.13),rot('z',math.degrees(a)+90)@rot('x',-25),k=.02) for a in np.arange(6)*1.047];gr.ell((x,y,.21),.1,k=.03)
    np1=NT('pumpkin');o.append(pk.mesh(n+'_pump',np1.bsdf(np1.mix(np1.noise(4,4),h('#f08a20'),h('#c8560c')),.45,coat=.2)));np2=NT('cabb');o.append(gr.mesh(n+'_cabb',np2.bsdf(np2.mix(np2.noise(7,4),h('#8fc048'),h('#4a8a28')),.6)))
    cn=[(fx-fw,fy-fd),(fx+fw,fy-fd),(fx+fw,fy+fd),(fx-fw+.0,fy+fd)]
    for a,b in zip(cn[:3],cn[1:]):
        k=int(np.linalg.norm(V(*b)-V(*a))/.72)
        for i in range(k+1): x,y=V(*a)+(V(*b)-V(*a))*i/k;B.bm.append(beam((x,y,-.1),(x+rg.normal()*.03,y+rg.normal()*.03,.62),.11,.11))
        for z in (.25,.48): B.bm.append(beam((*a,z),(*b,z+rg.normal()*.03),.09,.05,(b[1]-a[1],a[0]-b[0],0)))
    # wind wheel on a post
    hp=V(.75 if tight else .42,1.45,0);B.bm.append(beam(hp,hp+V(0,0,3.25),.17,.17));[B.bm.append(beam(hp+V(s*.45,0,0),hp+V(0,0,1.0),.1,.1)) for s in (1,-1)]
    W_=Build(n+'w',2);hc=hp+V(0,-.28,3.2);W_.br.cone(hc+V(0,.35,0),hc-V(0,.1,0),.07);W_.br.ell(hc-V(0,.1,0),(.13,.08,.13),k=0)
    for i in range(6):
        R=rot('y',i*60);W_.bm.append(beam(hc,hc+R@V(0,0,1.3),.06,.055));q=[hc+R@V(x,y_,z) for x,y_,z in ((.03,-.02,.3),(.44,.17,.45),(.5,.2,1.24),(.03,-.02,1.27))];sm=mkmesh(n+'_sail%d'%i,q,[(0,1,2,3)],hcloth() if i%2==0 else shirt(),smooth=False);md=sm.modifiers.new('s','SOLIDIFY');md.thickness=.025;W_.o.append(sm)
    o+=tg(W_.done(),'wheel');B.lantern(F0(.12,-D-.3,1.12));B.done(glow)
    base(o,n,2.75,2.1,on_clod,runes,lambda p:(np.abs(p[:,0]-cx)<1.3)&(np.abs(p[:,1]-.35)<1.1)|((np.abs(p[:,0]-fx)<1.1)&(np.abs(p[:,1]-fy)<1.6)));return fin(o,pos,rt,sc,dict(smoke=F0(.62,.45,3.7),door=F0(-.35,-D-.5,0),wheel=hc))
def dummy(n,p):
    p=V(p);o=[];B=Build(n,3);B.bm+=[beam(p,p+V(0,0,1.0),.13,.13),beam(p+V(-.4,0,.05),p+V(.4,0,.05),.12,.1),beam(p+V(0,-.4,.05),p+V(0,.4,.05),.12,.1)];s=S(.011);s.ell(p+V(0,0,1.15),(.27,.2,.34),k=.05);s.ell(p+V(0,0,1.68),(.18,.17,.19),k=.05);s.cone(p+V(-.68,0,1.32),p+V(.68,0,1.32),.09,.09,k=.05);s.disp(lambda q:fbm(q,7,4,3)*.03,'dm');o+=[s.mesh(n+'_bag',burlap()),rope(n+'_rp',[np.array([p+V(.25*math.cos(a),.19*math.sin(a),1.0+.006*a) for a in np.linspace(0,19,70)]),np.array([p+V(.13*math.cos(a),.13*math.sin(a),1.48+.005*a) for a in np.linspace(0,13,50)])],.02,ropem())]
    k=S(.009);k.ell(p+V(0,0,1.8),(.22,.22,.17));k.op('s',f_ell(p+V(0,0,1.72),(.18,.18,.17)),.01,sig='kk');k.tor(p+V(0,0,1.79),(0,0,1),.22,.025);o.append(k.mesh(n+'_pot',steel()));o+=shield(n+'_sh',p+V(.52,-.13,1.15),np.stack([V(1,0,0),V(0,0,1),V(0,-1,0)],1),True,1)[:3];return tg(o,'dummy')+B.done()
def barracks(pos=(0,0,0),rt=0.,pose='rest',sc=1.,on_clod=False,runes=True,glow=1.5):
    """long hall with a square gatehouse, crossed swords, training yard. parts body, flag, dummy, runes, clod. door -Y (gatehouse)"""
    n='bar';B=Build(n,9);o=B.o;rg=B.rg;I=np.eye(3)
    # long hall, ridge along X
    H=Fr((.75,1.0,0));L,D=2.05,1.05;o.append(solid(n+'_c',[(H(0,0,.4),(L,D,.4),I)],darkm()));o.append(solid(n+'_p',[(H(0,0,1.25),(L+.03,D+.03,.5),I)],plaster()))
    for a,dd,w in ((0,D,L),(90,L,D),(180,D,L)):
        R=rot('z',a);F=Fr(H.o+R@V(0,-dd,0),R);B.wall(F,-w-.04,w+.04,0,.8,.26,.46,.1);out=R@V(0,-1,0);bb=lambda x0,z0,x1,z1,ww=.15:B.bm.append(beam(F(x0,-.07,z0),F(x1,-.07,z1),ww,.14,out));bb(-w-.1,.86,w+.1,.86,.17);bb(-w-.1,1.75,w+.1,1.75,.17);k=5 if w>1.5 else 3
        for i in range(k): x=-w+2*w*i/(k-1);bb(x,.86,x,1.75,.16)
        for i in range(k-1): x0=-w+2*w*i/(k-1);x1=x0+2*w/(k-1);bb(x0+.1,.95,x1-.1,1.68,.11) if (i%2) else (B.window(Fr(F((x0+x1)/2,-.08,1.32),R),.42,.5,shut=False) if a<180 else None)
    B.gable(Fr(H(0,0,1.72),rot('z',90)),D+.5,L+.3,1.45,.29,.22,.1,.15)
    G=Fr(H(L+.02,0,1.75),rot('z',90));pt=[G(-D,0,0),G(D,0,0),G(0,0,1.15)];o.append(mkmesh(n+'_g',pt,[(0,1,2)],plaster(),smooth=False));B.bm+=[beam(G(0,-.05,0),G(0,-.05,1.1),.14,.12,G.R@V(0,-1,0)),beam(G(-.6,-.05,.45),G(.6,-.05,.45),.13,.12,G.R@V(0,-1,0))]
    # gatehouse with battlements
    T=Fr((-1.75,.35,0));tw=1.02;th=3.35;o.append(solid(n+'_tc',[(T(0,0,th/2),(tw-.03,tw-.03,th/2),I)],darkm()));dr_=lambda x,z:abs(x)<.62 and z<1.15 or (x*x+(z-1.1)**2<.4)
    for i in range(4): R=rot('z',i*90);B.wall(Fr(T.o+R@V(0,-tw,0),R),-tw-.05,tw+.05,0,th,.29,.48,.11,.0,(dr_,) if i==0 else ())
    for i in range(5): x=-.48+i*.24;B.bm.append((T(x,-tw-.03,(1.1+math.sqrt(max(0,.36-x*x)))/2),V(.115,.05,(1.1+math.sqrt(max(0,.36-x*x)))/2),I))
    for z in (.35,1.05): B.ir.tube([T(-.55,-tw-.1,z),T(.55,-tw-.1,z)],.035,4,k=0)
    for i in range(8): a=math.pi*(i+.5)/8;B.st.append((T(.74*math.cos(a),-tw-.13,1.1+.74*math.sin(a)),V(.15,.15,.14),rot('y',-math.degrees(a))))
    for q in (1,-1): [B.st.append((T(q*.74,-tw-.13,.14+k*.27),V(.15+.03*(k%2),.15,.13),I)) for k in range(4)]
    for i in range(4):
        R=rot('z',i*90);F=Fr(T.o+R@V(0,0,th),R);[B.st.append((F(x,-tw-.13,-.1),V(.1,.2,.14),R)) for x in np.linspace(-1.,1.,5)];B.st+=[(F(x,-tw-.2,.12),V(.29,.15,.12),R) for x in (-.9,-.3,.3,.9)];B.st+=[(F(x,-tw-.2,.42),V(.21,.15,.2),R) for x in (-1.02,-.34,.34,1.02)]
    o.append(solid(n+'_fl',[(T(0,0,th+.05),(1.1,1.1,.05),I)],beamm()))
    # crossed swords and big shield over the gate
    Rs=np.stack([V(1,0,0),V(0,0,1),V(0,-1,0)],1)
    for s in (1,-1): d=nrm(V(s*.8,0,.62));q=sword(n+'_sg%d'%(s>0),T(-s*.8,-tw-.3+.06*s,2.02),d,np.cross(d,V(0,1,0)),1.5,1.6);o+=q
    B.lantern(T(.98,-tw-.4,1.35));B.lantern(T(-.98,-tw-.4,1.35))
    o+=flag(n,T(-.6,.55,th),1.9,1.25,12,.5)
    # yard: fence, dummy, target, rack
    cy=[(-.35,-1.0),(-.35,-2.35),(3.05,-2.35),(3.05,-.35)]
    for a,b in zip(cy[:3],cy[1:]):
        k=max(1,int(np.linalg.norm(V(*b)-V(*a))/.78))
        for i in range(k+1): x,y=V(*a)+(V(*b)-V(*a))*i/k;B.bm.append(beam((x,y,-.1),(x,y,.72),.13,.13))
        for z in (.3,.56): B.bm.append(beam((*a,z),(*b,z+rg.normal()*.02),.11,.06,(b[1]-a[1],a[0]-b[0],0)))
    dq=dummy(n+'_dm',(0,0,0));place(dq,(.5,-1.5,0),0,1.42);o+=dq;B0=B;B=Build(n+'tg',4);o0=o;o=[];tc=V(0,0,.95);tr=S(.012);tr.cyl(tc,tc+V(0,.16,0),.52,.04);tr.disp(lambda p:fbm(p,(20,4,20),2,3)*.012,'tg');o.append(tr.mesh(n+'_tgt',straw()));rr=[]
    for r,c,y in ((.46,BLUE,-.012),(.33,'#f0e8d4',-.02),(.2,BLUE,-.028),(.09,'#f0b030',-.036)): a_=np.linspace(0,6.2832,33)[:-1];q=mkmesh(n+'_tr%d'%int(r*100),[tc+V(0,y,0)]+[tc+V(r*math.cos(t),y,r*math.sin(t)) for t in a_],[(0,1+i,1+(i+1)%32) for i in range(32)],hcloth(c,c,1.,None,.2),smooth=False);o.append(q)
    B.bm+=[beam(tc+V(-.4,.12,-.95),tc+V(-.12,.1,.7),.1,.1),beam(tc+V(.4,.12,-.95),tc+V(.12,.1,.7),.1,.1),beam(tc+V(0,.75,-.95),tc+V(0,.15,.55),.1,.1)]
    u_=V(0,0,1)
    for i,(x,z) in enumerate(((.12,.1),(-.18,-.12))): o+=tg(bolt(n+'_bo%d'%i,tc+V(x,-.55,z),V(0,1,0),u_,.6),'body');[y.__setitem__('part','body') for y in o[-3:]]
    tq=flat(o+B.done());place(tq,(2.25,-1.0,0),0,1.42);B=B0;o=o0;o+=tq
    base(o,n,3.05,2.5,on_clod,runes,lambda p:((p[:,1]>-.2)&(p[:,1]<2.1)&(p[:,0]>-1.4)&(p[:,0]<2.9))|((np.abs(p[:,0]+1.75)<1.1)&(np.abs(p[:,1]-.35)<1.1)),(-1.75,-2.));B.done(glow);return fin(o,pos,rt,sc,dict(door=T(0,-tw-.5,0),dummy=V(.5,-1.5,0),flag=T(-.6,.55,th+1.9)))
def watchtower(pos=(0,0,0),rt=0.,pose='rest',sc=1.,on_clod=False,runes=True,glow=1.5):
    """tall thin tower, giant crossbow on a turntable. parts body, head (turns about z), bolt, string, flag, runes, clod"""
    n='wt';B=Build(n,12);o=B.o;rg=B.rg;hl=lambda a,z:abs(((a+math.pi/2+math.pi)%6.2832)-math.pi)<.42 and z<1.15
    co=S(.03);co.cone((0,0,.95),(0,0,2.1),.9,.72);o.append(co.mesh(n+'_core',darkm()));ringwall(B,(0,0,0),1.12,.84,0,2.1,.27,.42,.12,hl);pane_door(B,Fr((0,-1.1,0)),.62,1.08,4,True)
    for i in range(12): a=i*.5236;B.st.append((V(.98*math.cos(a),.98*math.sin(a),2.12),V(.25,.2,.1),rot('z',math.degrees(a)+90)))
    # timber shaft, leaning braces, brackets
    q=8
    for i in range(q):
        a=(i+.5)*6.2832/q;u=V(math.cos(a),math.sin(a),0);B.bm.append(beam(u*.78+V(0,0,2.1),u*.66+V(0,0,3.95),.17,.17,u));a2=a+6.2832/q;v=V(math.cos(a2),math.sin(a2),0);m_=nrm(u+v);B.bm.append(beam((u*.76+V(0,0,2.25)),(v*.66+V(0,0,3.8)) if i%2 else (u*.7+V(0,0,2.9))*.5+(v*.7+V(0,0,3.6))*.5,.1,.09,m_)) if i%2 else 0;B.bm.append(beam(u*.7+V(0,0,3.2),u*1.25+V(0,0,3.95),.14,.14,np.cross(u,V(0,0,1))))
    ps=S(.025);ps.cone((0,0,1.7),(0,0,3.3),.76,.62);o.append(ps.mesh(n+'_pl',plaster()));B.window(Fr((.72,0,3.0),rot('z',90)),.4,.55,shut=False)
    pl=S(.02);pl.cyl((0,0,3.95),(0,0,4.12),1.45,.03);pl.disp(lambda p:.012*np.cos(p[...,0]*28)+fbm(p,(12,3,4),3,2)*.012,'pl');o.append(pl.mesh(n+'_deck',wood(1)))
    for i in range(14):
        a=(i+.5)*6.2832/14;u=V(math.cos(a),math.sin(a),0);R=rot('z',math.degrees(a)+90);B.sh.append((u*1.46+V(0,0,4.35),V(.29,.05,.3 if i%2 else .2),R));B.ir.box(u*1.51+V(0,0,4.25),(.31,.015,.035),R,rd=.008)
    # skirt roof of blue shingles under the deck
    for r in range(3):
        k=24-2*r
        for i in range(k): a=(i+.5*(r%2))*6.2832/k;u=V(math.cos(a),math.sin(a),0);rr=1.62-.2*r;B.sh.append((u*rr+V(0,0,3.72+.13*r),V(6.283*rr/k/2*.95,.17,.024),frame_to(nrm(u*.55+V(0,0,.83)),np.cross(V(0,0,1),u))))
    # turning head
    b_=S(.012);b_.cyl((0,0,4.1),(0,0,4.24),.55,.03);b_.cone((0,0,4.2),(0,0,5.6),.19,.13);b_.disp(lambda p:fbm(p,8,3,3)*.01,'hd');hd=[b_.mesh(n+'_hpost',wood(2))];ib=S(.011);ib.tor((0,0,4.24),(0,0,1),.5,.035);[ib.box((s*.15,0,5.66),(.035,.16,.18),rd=.01) for s in (1,-1)];ib.ell((0,0,5.52),(.19,.19,.09));[ib.cone((q_*.5,.35,4.25),(0,.05,5.3),.05,.045) for q_ in (1,-1)];hd.append(ib.mesh(n+'_hir',steel()))
    d=nrm(V(0,-1,-.06));xb=bigbow(n+'_x',V(0,.3,5.78),d,s=1.8)
    for x in xb:
        if x['part']=='weapon': x['part']='head'
    o+=tg(hd,'head')+xb;sp=[shield(n+'_shh%d'%(s>0),(s*.44,-.35,4.72),np.stack([nrm(V(1,-.25*s,0)),V(0,0,1),nrm(V(-.25*s,-1,0))],1),False,1) for s in (1,-1)];[tg(x,'head') for x in sp];o+=sp
    B.banner((0,-1.62,4.05),(.8,0,0),1.35,1);o+=flag(n,(0.0,1.3,4.1),2.7,.95,25,.4);[B.lantern((s*.62,-1.42,1.25)) for s in (1,-1)]
    base(o,n,1.45,1.45,on_clod,runes,lambda p:np.hypot(p[:,0],p[:,1])<1.25);B.done(glow);return fin(o,pos,rt,sc,dict(door=V(0,-1.6,0),head=V(0,0,4.24),muzzle=V(0,-2.,5.7),top=V(0,1.3,6.8)))
def thrower(n,F,th,s=1.,side=.45,rock=True,L=2.2,lay=-28):
    """stone thrower on frame F (origin = axle, throws to -Y). th: 0 = arm laid back, 1 = thrown. parts arm, rock; frame is untagged"""
    B=Build(n,4);o=[];A=Build(n+'a',5);R=F.R@rot('x',(1-th)*lay+th*106);G=Fr(F.o,R,F.s*s);f=lambda *p:F.o+F.R@(V(*p)*s*F.s);k=s*F.s   # arm local: +y long end, laid back when th=0
    for q in (1,-1): B.bm+=[beam(f(q*side,-.75,-1.25),f(q*side,0,.12),.17*k,.17*k,F.R@V(1,0,0)),beam(f(q*side,.75,-1.25),f(q*side,0,.12),.17*k,.17*k,F.R@V(1,0,0)),beam(f(q*side,-.45,-.75),f(q*side,.45,-.75),.12*k,.12*k,F.R@V(1,0,0))];B.br.cyl(f(q*(side+.1),0,0),f(q*(side+.19),0,0),.13*k,.02);B.ir.box(f(q*(side+.09),0,0),V(.02,.13,.13)*k,F.R,rd=.01)
    A.ir.cyl(f(-side-.12,0,0),f(side+.12,0,0),.065*k,.01);A.bm.append(beam(G(0,-.8,0),G(0,L,0),.2*k,.22*k,R@V(0,0,1)));[A.ir.tube([G(.12*math.cos(a),y,.13*math.sin(a)) for a in np.linspace(0,6.2832,14)],.025*k,raw=True) for y in (.25,.7,1.2,1.65)]
    cw=S(.014);cw.box(G(0,-.95,-.05),V(.3,.27,.3)*k,R,rd=.06*k);cw.disp(lambda p:fbm(p,5,4,2)*.02,'cw');A.o.append(cw.mesh(n+'_cw',steel('#5f6672',.35)));[A.br.ell(G(x*.3,-.95+y*.18,-.05+z*.2),.035*k,k=0) for x in (1,-1) for y in (1,-1) for z in (1,-1)]
    bk=S(.013);c=G(0,L+.22,.12);bk.ell(c,V(.42,.42,.28)*k,R,k=0);bk.ell(c+R@V(0,0,.14)*k,V(.36,.36,.3)*k,R,k=.01,m='s');bk.disp(lambda p:fbm(p,7,3,2)*.01,'bk');A.o.append(bk.mesh(n+'_cup',iron('#5c5a58',.3)));A.br.tor(c+R@V(0,0,.05)*k,R[:,2],.41*k,.035*k)
    o+=tg(A.done(),'arm')
    if rock: rk=S(.016);p=c+R@V(0,0,.2)*k;rk.box(p,V(.3,.28,.27)*k,eul(20,30,10),rd=.13*k);rk.disp(lambda q:fbm(q,3,4,3)*.09,'rk');o+=tg([rk.mesh(n+'_rock',blockm(moss=.1))],'rock')
    return o+B.done(),c
def catapult(pos=(0,0,0),rt=0.,pose='rest',sc=1.,on_clod=False,runes=True,glow=1.5,tight=False):
    """low round stone post with a stone thrower on a turntable. pose 'rest' | 'throw'. parts body, head (turns), arm (swings about head axle), rock, runes, clod"""
    n='cp';B=Build(n,6);o=B.o;rg=B.rg;gap=lambda a,z:abs(((a-math.pi/2+math.pi)%6.2832)-math.pi)<.35
    ringwall(B,(0,0,0),1.75,1.65,0,.8,.28,.5,.15,gap)
    for i in range(10):
        a=(i+.5)*.6283
        if gap(a,0): continue
        u=V(math.cos(a),math.sin(a),0);B.st.append((u*1.66+V(0,0,.98),V(.24,.18,.14),rot('z',math.degrees(a)+90)))
    for i in range(16):
        a=(i+.5)*6.2832/16
        if gap(a,0): continue
        u=V(math.cos(a),math.sin(a),0);e=B.bm.append(beam(u*1.75+V(0,0,.0),u*(2.05 if tight else 2.32)+V(0,0,.75+.1*(i%2)),.13,.13,V(0,0,1)))
    fl=S(.025);fl.cyl((0,0,.0),(0,0,.22),1.62,.03);fl.disp(lambda p:fbm(p,4,4,2)*.05,'fl');nn=NT('dirt');o.append(fl.mesh(n+'_flo',nn.bsdf(nn.mix(nn.noise(4,6),h('#8a6238'),h('#5a3a20')),.95,nn.bump(nn.noise(12,6),.6,.04))))
    tt=S(.018);tt.cyl((0,0,.2),(0,0,.4),1.05,.03);tt.disp(lambda p:.012*np.cos(p[...,0]*26),'tt');hd=[tt.mesh(n+'_tt',wood(1))];it=S(.016);it.tor((0,0,.32),(0,0,1),1.05,.05);hd.append(it.mesh(n+'_tti',iron()))
    q,c=thrower(n+'t',Fr((0,-.05,2.2)),1. if pose=='throw' else 0.,1.36,.42,True,1.75,-13);o+=tg(hd+q,'head')
    for s in (1,-1): sh_=shield(n+'_shp%d'%(s>0),(s*.78,-.72,1.12),np.stack([V(1,0,0),V(0,0,1),V(0,-1,0)],1),False,1);tg(sh_,'head');o+=sh_
    rk=S(.02);[rk.box((x,y,z),V(.24,.22,.21),eul(*rg.uniform(0,90,3)),rd=.1,k=.01) for x,y,z in (((1.55,1.35,.2),(1.9,.95,.2),(1.7,1.1,.55)) if tight else ((2.0,1.25,.2),(2.4,.95,.2),(2.35,1.45,.2),(2.2,1.2,.55),(1.75,1.65,.2)))];rk.disp(lambda q:fbm(q,3,4,3)*.07,'rk2');o.append(rk.mesh(n+'_pile',blockm(moss=.2)));o+=flag(n,(-1.55,.75,.6),2.3,.95,160,.38);None if tight else B.lantern((-.55,1.95,.75))
    base(o,n,2.15,2.15,on_clod,runes,lambda p:np.hypot(p[:,0],p[:,1])<1.9,(0,9));B.done(glow);return fin(o,pos,rt,sc,dict(axle=V(0,-.05,2.2),cup=c,door=V(0,2.,0)))
def ramhead(n,F):
    """forged ram's head with great curled horns"""
    s=F.s;o=[];b=S(.0125);E=lambda c,r,k=.06,m='u',R=None:b.ell(F(*c),V(r)*s,F.R if R is None else F.R@R,k=k*s,m=m);T=lambda P,r,k=.03,m='u',n_=14:b.tube(F.pts(P),np.array(r)*s,n_,k=k*s,m=m)
    b.cyl(F(0,.34,0),F(0,.12,0),.74*s,.04);E((0,.02,.08),(.5,.45,.5));E((0,-.42,-.08),(.3,.42,.33),.12);E((0,-.7,-.27),(.26,.24,.25),.1);T([(0,.0,.55),(0,-.4,.34),(0,-.7,.04),(0,-.86,-.16)],[.12,.15,.14,.12],.06);E((0,-.66,-.5),(.16,.24,.1),.06)
    for q in (1,-1):
        T([(q*.1,-.42,.3),(q*.28,-.36,.3),(q*.44,-.1,.2)],[.08,.09,.07],.05);E((q*.29,-.4,.1),(.075,.09,.045),.03,'s',rot('y',q*22));b.cone(F(q*.11,-1.05,-.24),F(q*.09,-.75,-.2),.055*s,.05*s,k=.02,m='s');b.dent(F.pts([(q*.03,-1.04,-.4),(q*.14,-.94,-.43),(q*.22,-.72,-.38)]),.025*s,.05*s);b.dent(F.pts([(q*.24,-.2,-.35),(q*.3,-.45,-.15),(q*.2,-.75,-.02)]),.018*s,.03*s);T([(q*.44,.12,.02),(q*.62,.1,-.08),(q*.78,.12,-.2)],[.09,.1,.03],.04)
    for z in (.42,.3): b.dent(F.pts([(-.25,-.2,z+.12),(0,-.4,z),(.25,-.2,z+.12)]),.02*s,.03*s)
    b.disp(lambda p:fbm(p,5,4,2)*.016,'ram');o.append(b.mesh(n+'_ram',steel('#8a919c',.25)));hn=S(.0125);rn=S(.0115)
    for q in (1,-1):
        P=[F(q*x,y,z) for x,y,z in ((.12,.0,.3),(.2,-.02,.42),(.29,-.01,.53))];rr=[.2,.225,.235]
        for t in np.linspace(0,1,40): a=math.radians(92-440*t);r=.58*(1-.5*t);P.append(F(q*(.4+.6*t**.8),.16+r*math.cos(a)*1.0,.06+r*math.sin(a)*1.0));rr.append(.235*(1-t)**.7+.025)
        hn.tube(P,np.array(rr)*s,raw=True,k=.0)
        for i in range(2,34,2): d=nrm(V(P[i+1])-V(P[i-1]));hn.tor(P[i],d,rr[i]*s*.98,.026*s,k=.015)
        rn.cone(P[-4],P[-1],.075*s,.02*s,k=0);rn.tor(P[-5],nrm(V(P[-4])-V(P[-6])),.085*s,.025*s);[rn.ell(F(.7*math.cos(t)*1.,.1,.7*math.sin(t)),.035*s,k=0) for t in np.arange(16)*.3927] if q>0 else 0
    hn.disp(lambda p:fbm(p,6,3,2)*.01,'hn');o.append(hn.mesh(n+'_horn',hbrass()));o.append(rn.mesh(n+'_hbr',steel()));g=NT('ember_eye');o.append(solid(n+'_eyeg',[(F(q*.27,-.34,.1),V(.07,.03,.05)*s,F.R) for q in (1,-1)],g.bsdf((.1,.02,0),.5,em=(1,.28,.02),ems=5.)));return o
def wagon(pos=(0,0,0),rt=0.,pose='rest',sc=1.,glow=1.):
    """steam siege wagon with a forged ram's head. pose 'rest' (rolling) | 'siege' (legs planted, arm thrown). parts body, wheel_fl/fr/bl/br, leg_fl/fr/bl/br, arm, rock"""
    n='wag';sg=pose=='siege';B=Build(n,7);o=B.o;rg=B.rg;ir=B.ir;br=S(.0105);bl=S(.0125);ir.vox=.0125;pv={}
    for k,c,r,s,sp in (('fl',(1.22,-1.25,.7),.64,1,8),('fr',(-1.22,-1.25,.7),.64,-1,8),('bl',(1.32,1.45,.98),.92,1,10),('br',(-1.32,1.45,.98),.92,-1,10)):
        w_=S(.0125);i_=S(.0125);b_=S(.0105);wheel(w_,i_,b_,c,r,s,sp);w_.disp(lambda p:fbm(p,(7,7,7),4,3)*.014,'wh');i_.disp(lambda p:fbm(p,12,3,3)*.006,'l');o+=tg([w_.mesh(n+'_w'+k,wood(2,'#8a5830','#472812')),i_.mesh(n+'_wi'+k,iron('#57504a',.35)),b_.mesh(n+'_wb'+k,hbrass())],'wheel_'+k);pv['wheel_'+k]=V(c)
    ir.cyl((-1.2,-1.25,.7),(1.2,-1.25,.7),.07);ir.cyl((-1.3,1.45,.98),(1.3,1.45,.98),.08)
    for s in (1,-1): B.bm.append(beam((s*.8,-2.0,1.05),(s*.8,3.0,1.2),.19,.26,(s,0,0)))
    for y in (-1.9,-.6,.6,1.5,2.4,2.95): B.bm.append(beam((-1.0,y,1.1+.03*y),(1.0,y,1.1+.03*y),.2,.17,(0,-1,0)))
    for i in range(15): B.bm.append(beam((-.95,.3+i*.18,1.33+.03*(.3+i*.18)),(.95,.3+i*.18,1.33+.03*(.3+i*.18)),.17,.06,(0,0,1)))
    a,b=V(0,-1.75,1.92),V(0,.05,1.95);R_=.72;bl.cyl(a,b,R_,.05);bl.ell(b,(.68,.28,.68),k=.03);bl.disp(lambda p:fbm(p,3.2,4,2)*.022,'bo');bl.dent([(-.4,-1.0,2.45)],.13,.05);bl.mask('paint',lambda P:P[...,0]*0-9.,.005);bl.sig.append('bp2');o.append(bl.mesh(n+'_boil',steel('#7f858f',.3)))
    for y in (-1.55,-.95,-.4,.02): c=a+(b-a)*(y+1.75)/1.8;br.cyl(c-V(0,.05,0),c+V(0,.05,0),R_+.045,.012,R_-.03);[br.ell(c+V((R_+.05)*math.cos(t),0,(R_+.05)*math.sin(t)),.027,k=0) for t in np.arange(16)*.3927]
    o+=ramhead(n,Fr((0,-2.0,1.88),rot('x',4),1.08))
    # furnace door and stack
    c=V(0,-1.0,2.55);P=[c,c+V(0,.02,.5),c+V(.1,.05,.95),c+V(.03,.05,1.4)];st=S(.0125);st.tube(P,[.21,.2,.19,.2],16,k=0);st.cone(P[3]-V(0,0,.05),P[3]+V(0,0,.32),.2,.34,k=.02);st.cone(P[3]+V(0,0,.1),P[3]+V(0,0,.42),.12,.27,k=.02,m='s');st.op('i',(lambda z_:lambda Q_:Q_[...,2]-f32(z_))(P[3][2]+.36),.02,sig='cmtop');st.cone(c-V(0,0,.05),c+V(0,0,.13),.33,.23,k=.04);st.disp(lambda p:fbm(p,5,4,2)*.014,'cm');o.append(st.mesh(n+'_chim',iron('#4a4a4c',.4)))
    br.tor(P[1]+V(0,0,.02),(0,0,1),.215,.035);br.tor(P[2],(-.05,0,1),.205,.035);br.tor(P[3]+V(0,0,.3),(0,0,1),.335,.035);rev(br,(0,-.42,2.6),(0,0,1),[(.25,.0),(.24,.16),(.17,.28),(.06,.33),(.05,.42),(.09,.46),(0,.5)],.03,n=20)
    for s in (1,-1): br.tube([(s*.5,-1.4,2.48),(s*.78,-1.1,2.36),(s*.86,-.4,1.96),(s*.86,.2,1.8),(s*.8,.5,1.55)],.05,24,k=0)
    br.disp(lambda p:fbm(p,8,3,3)*.006,'cb');o.append(br.mesh(n+'_br',hbrass()))
    # sides with shields
    for s in (1,-1):
        for i in range(3): B.sh.append(((s*.98,1.35,1.55+i*.2),V(.035,1.35,.095),rot('z',s*.6*(i-1))))
        for y in (.1,.95,1.8,2.65): B.bm.append(beam((s*1.03,y,1.2),(s*1.03,y,2.12),.12,.1,(s,0,0)))
        B.bm.append(beam((s*1.03,.0,2.1),(s*1.03,2.75,2.12),.12,.14,(s,0,0)))
        o+=tg(shield(n+'_shs%d'%(s>0),(s*1.12,.55,1.85),np.stack([V(0,s,0),V(0,0,1),V(s,0,0)],1),False,2),'body')
    q,cup=thrower(n+'t',Fr((0,1.45,2.62)),1. if sg else 0.,1.0,.5,True,1.95);o+=q;pv['arm']=V(0,1.45,2.62)
    rk=S(.018);[rk.box(p,V(.2,.19,.18),eul(*rg.uniform(0,90,3)),rd=.09,k=.01) for p in ((.68,2.3,1.62),(.7,1.9,1.62),(-.7,2.2,1.62),(-.68,2.6,1.62),(-.7,1.8,1.62),(.69,2.1,1.92))];rk.disp(lambda q:fbm(q,3,4,3)*.06,'rk3');o.append(rk.mesh(n+'_pile',blockm(moss=.1)))
    # crewman at the lever, on the left side of the boiler end
    ax=nrm(V(.0,-.25,1));hL=V(.34,-.42,1.02);d_,dd=footman_lite(n+'_crew');place(d_,(0,.42,1.62),0,.86);o+=tg(d_,'body') if 0 else [x for x in d_ if x.__setitem__('part','crew') is None]
    # planted legs
    for k,x,y in (('fl',1,-.35),('fr',-1,-.35),('bl',1,2.75),('br',-1,2.75)):
        L_=Build(n+'l'+k,3);p=V(x*1.0,y,1.22);e=V(x*2.05,y+(.35 if y>0 else -.35),.08) if sg else V(x*1.14,y+(-1.05 if y>0 else 1.0),1.42);L_.bm.append(beam(p,e,.17,.17,(0,0,1)));L_.br.cyl(p-V(0,.13,0),p+V(0,.13,0),.1,.02);d=nrm(e-p);L_.ir.cone(e-d*.25,e+d*.02,.12,.13,k=0);zf=V(0,0,1) if sg else d;L_.ir.cyl(e-zf*.03+(V(0,0,-.03) if sg else 0),e+zf*.04,.25,.02);o+=tg(L_.done(),'leg_'+k);pv['leg_'+k]=p
    B.lantern((1.0,-1.85,1.45));B.lantern((-1.0,-1.85,1.45));o+=[x for x in flag(n,(.9,2.95,1.3),2.6,1.05,100,.42)];B.done();o=flat(o)
    return (lambda r:(r[0],dict({k:v for k,v in r[1].items()})))(fin(o,pos,rt,sc,dict(smoke=P[3]+V(0,0,.45),cup=cup,**pv)))
def footman_lite(n):
    return split(soldier)(n,dict(che=(0,-.03,1.06),hd=(0,-.18,1.47),hr=eul(2,3,0),elL=(.62,-.1,.96),haL=(.34,-.42,1.02),elR=(-.62,-.1,.96),haR=(-.34,-.42,1.02)),'grin',{'L':('grip',(0,0,1),(.6,.3,0),.035),'R':('grip',(0,0,1),(-.6,.3,0),.035)},'ginger','curl',look=(0,-1,-.05),visor=True,seed=4)
