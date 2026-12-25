from hmats import *
from orc import eyeball,grip,openhand
from gear import poly,rev,f_poly
def place(obs,pos=(0,0,0),rt=0.,sc=1.):
    """rt: degrees about z, or a 3x3 matrix"""
    R=rot('z',rt) if np.isscalar(rt) else np.array(rt);bpy.context.view_layer.update();group(obs,pos,R,sc);bpy.context.view_layer.update();return lambda p:V(pos)+R@(V(p)*sc)
# ---------- split into moving parts for rigging
HANDS=1.   # hand size, set by the caller
SPLIT=[False];PART=['body']
class PS:
    """a sculpt that keeps one S per moving part (only when SPLIT is on, otherwise it is one plain sculpt)"""
    _m=('cone','ell','box','cyl','tube','tor','dent','op','mtube','mask','_p')
    def __init__(s,vox): s.v=vox;s.d={}
    def _g(s): p=PART[0] if SPLIT[0] else 'all';return s.d.setdefault(p,S(s.v))
    def __getattr__(s,n):
        if n in PS._m: return getattr(s._g(),n)
        raise AttributeError(n)
    @property
    def ops(s): return sum((x.ops for x in s.d.values()),[])
    @property
    def sig(s): return s._g().sig
    def ev(s,P,dsp=True): return (s.d.get('body') or s.d.get('all') or next(iter(s.d.values()))).ev(P,dsp)
    def disp(s,fn,sig): [x.disp(fn,sig) for x in s.d.values()]
    def mesh(s,name,mat=None,cavh=(.03,.12)):
        o=[]
        for p,x in s.d.items():
            if not any(q[0]=='u' for q in x.ops): continue
            m=x.mesh(name+('' if p=='all' else '__'+p),mat,cavh)
            if p!='all': m['part']=p
            o.append(m)
        return o[0] if len(o)==1 else o
def flat(o):
    r=[]
    for x in o: r+=flat(x) if isinstance(x,(list,tuple)) else [x]
    return r
_PT=(('paulL','arm_l'),('paulR','arm_r'),('_sh','shield'),('_arr','shield'),('_fl','shield'),('w_bl','weapon'),('w_hl','weapon'),('w_gr','weapon'),('_pick','weapon'),('_wpn','weapon'),('_eye','head'),('_fh','head'),('_teeth','head'),('_hel','head'),('_plume','head'),('_hat','head'),('_hband','head'),('_hfr','head'),('_hood','head'),('_load','load'),('_str','load'),('_bask','load'),('_brim','load'),('_gold','load'))
def tagparts(obs,default='body'):
    for x in obs:
        if 'part' not in x: x['part']=next((p for k,p in _PT if k in x.name),default)
    return obs
def strands(P,R,n,seed=0,spread=.06,m=22,wave=.0):
    """bundle of hairs along a path; R = radius profile"""
    rg=np.random.default_rng(seed+1000);P=spl(P,m);T=np.gradient(P,axis=0);T/=np.linalg.norm(T,axis=1)[:,None];u=np.cross(T,V(.21,.13,1.));u/=np.linalg.norm(u,axis=1)[:,None];w=np.cross(T,u);e=rs(R,m);t=np.linspace(0,1,m)
    a=rg.random(n)*6.28;q=np.sqrt(rg.random(n));ph=rg.random(n)*6.28;L=rg.uniform(.75,1.0,n);out=[]
    for i in range(n):
        tt=t*L[i];Pi=np.stack([np.interp(tt,t,P[:,k]) for k in range(3)],1);ei=np.interp(tt,t,e)*q[i];ai=a[i]+spread*8*np.sin(tt*5+ph[i])*.3
        out.append(Pi+u*(np.cos(ai)*ei)[:,None]+w*(np.sin(ai)*ei)[:,None]+rg.normal(size=3)*wave*t[:,None])
    return np.array(out)
def hairm(c): return {'ginger':fur('#5a230c','#c8662a','#a04818'),'blond':fur('#7a5420','#e8c070','#c89848'),'brown':fur('#22140a','#6e4526','#4a2c18'),'grey':fur('#4a4a4c','#c8c8c6','#8c8c8e'),'blue':fur('#0a1c5c','#2f6cf0','#1b48b4')}[c]
def pd(x,y,pts):
    Pp=np.array(pts,dtype=f32);d=np.full(x.shape,1e9,f32);s=np.ones(x.shape,f32)
    for i in range(len(Pp)):
        a=Pp[i];b=Pp[i-1];e=b-a;wx=x-a[0];wy=y-a[1];t=np.clip((wx*e[0]+wy*e[1])/max(e@e,1e-9),0,1);bx=wx-e[0]*t;by=wy-e[1]*t;d=np.minimum(d,bx*bx+by*by)
        c1=y>=a[1];c2=y<b[1];c3=e[0]*wy>e[1]*wx;s=np.where((c1&c2&c3)|(~c1&~c2&~c3),-s,s)
    return s*np.sqrt(d)
_bh=[(.0,.2),(.05,.19),(.085,.14),(.1,.04),(.115,-.05),(.15,-.115),(.175,-.145),(.17,-.175),(0,-.18)]
BELL=_bh+[(-x,y) for x,y in _bh[::-1][1:-1]]
def beld(x,y,s=1.):
    """2D distance of the heraldic bell"""
    x=x/s;y=y/s;d=pd(x,y,BELL);d=np.minimum(d,np.hypot(x,y+.205)-.042);d=np.minimum(d,np.abs(np.hypot(x,y-.225)-.035)-.014);return d*s
_sh=[(0,.5),(.16,.53),(.3,.6),(.37,.56),(.385,.3),(.375,0),(.33,-.28),(.22,-.5),(0,-.68)]
SHP=_sh+[(-x,y) for x,y in _sh[::-1][1:-1]]
def shield(name,O,R,arrow=True,seed=0):
    """tall bell shield. R columns: x=right, y=up, z=outward"""
    O=V(O);Rf=R.astype(f32);Of=O.astype(f32)
    def loc(P): p=(P-Of)@Rf;return p[...,0],p[...,1],p[...,2]+.42*p[...,0]**2+.06*p[...,1]**2
    def slab(fd,z0,hz,rd=.008):
        def f(P):
            x,y,z=loc(P);d=fd(x,y)+rd;dz=np.abs(z-z0)-hz+rd;return np.sqrt(np.maximum(d,0)**2+np.maximum(dz,0)**2)+np.minimum(np.maximum(d,dz),0)-rd
        return f
    cr=[O+R@V(x,y,0) for x in(-.4,.4) for y in(-.7,.63)];sg=tuple(np.r_[O,R.ravel()].round(4));o=[]
    b=S(.0072);b._p('u',slab(lambda x,y:pd(x,y,SHP)+.012,0,.03),0,cr,.12,('shb',sg))
    b.disp(lambda P:(lambda x,y,z:.006*np.exp(-((np.abs((x+.4)%.155-.0775)-.0775)/.006)**2)+fbm(P,9,3,2)*.004)(*loc(P)),('plk',sg));b.mask('pale',slab(lambda x,y:np.abs(x)-.15-.0*y,0,.2),.004);b.sig.append(('pale',sg));A=lambda x,y,z=0:O+R@V(x,y,z-.42*x*x-.06*y*y)
    b.dent([A(.3,.32,.03),A(.2,.18,.03),A(.17,-.02,.03)],.01,.02);b.dent([A(-.32,-.05,.03),A(-.18,-.3,.03)],.009,.016);o.append(b.mesh(name+'_shw',shieldm()))
    r=S(.0068);r._p('u',slab(lambda x,y:np.abs(pd(x,y,SHP)+.018)-.026,.002,.05,.012),0,cr,.12,('shr',sg));rg=np.random.default_rng(seed)
    for x,y in SHP[1:]: r.ell(A(x*.945,y*.95-.0,.055),.021,k=.006)
    r.disp(lambda P:fbm(P,9,3,4)*.008,'rim');o.append(r.mesh(name+'_shr',steel()))
    g=S(.0062);g._p('u',slab(lambda x,y:beld(x,y-.07,1.25),.045,.022,.012),0,cr,.12,('shd',sg));g.disp(lambda P:(lambda x,y,z:-.010*np.exp(-((y-.07+.06)/.011)**2)*(np.abs(x)<.14)-.008*np.exp(-((y-.07+.10)/.009)**2)*(np.abs(x)<.16)+fbm(P,12,3,1)*.004)(*loc(P)),('bel',sg));o.append(g.mesh(name+'_shd',hbrass()))
    if arrow:
        for x,y,dx in ((.24,.36,.15),(-.25,.05,-.2))[:1+seed%2]:
            p=A(x,y,.0);d=nrm(R@V(dx,.25,1));w=S(.0055);w.cone(p,p+d*.36,.011,k=0);o.append(w.mesh(name+'_arr%d'%int(x>0),wood(2)));Z=frame_to(d)
            o.append(mkmesh(name+'_fl',[p+d*(.3+a)+(Z@V(math.cos(g_),math.sin(g_),0))*r_ for g_ in (0,2.1,4.2) for a,r_ in ((-.05,.008),(-.02,.05),(.09,.05),(.07,.008))],[(i*4,i*4+1,i*4+2,i*4+3) for i in range(3)],hcloth('#b8432c','#5c1c10'),smooth=False))
    return o
@memo
def blade():
    n=NT('blade');c=n.mix(n.mr(n.noise(6,5),.4,.7),h('#c9d4e2'),h('#8594aa'));c=n.mix(n.mr(n.new('ShaderNodeNewGeometry').outputs['Pointiness'],.52,.6,0,.8),c,h('#f4f8ff'));return n.bsdf(c,.36,n.bump(n.noise(20,4),.3,.01),metal=.45,spec=.7)
def sword(name,c,ax,edge,L=.74,w=1.):
    ax=nrm(ax);e=nrm(V(edge)-ax*np.dot(V(edge),ax));R=np.stack([e,ax,np.cross(e,ax)],1);A=lambda x,y,z=0:V(c)+R@V(x,y,z);o=[]
    b=S(.0045);poly(b,[(x_*w,y_) for x_,y_ in [(-.062,.14),(-.072,.3),(-.1,.14+L*.7),(-.068,.14+L*.88),(0,.14+L),(.068,.14+L*.88),(.1,.14+L*.7),(.072,.3),(.062,.14)]],c,R,.028,.005,.05);poly(b,[(x_*w,y_) for x_,y_ in [(-.055,.14),(-.066,.3),(-.092,.14+L*.7),(-.06,.14+L*.88),(0,.12+L),(.06,.14+L*.88),(.092,.14+L*.7),(.066,.3),(.055,.14)]],c,R,.011,.006);b.dent([A(0,.16,.02),A(0,.14+L*.65,.02)],.012*w,.014);b.dent([A(0,.16,-.02),A(0,.14+L*.65,-.02)],.012*w,.014)
    for y in (.42,.6): b.ell(A(.103*w,y),(.014,.022,.05),R,k=.006,m='s')
    b.disp(lambda p:fbm(p,14,3,2)*.003,'bl');o.append(b.mesh(name+'_bl',blade()))
    g=S(.0055);gw=max(1,w*.62);g.tube([A(-.19*gw,.17),A(-.1*gw,.125),A(0,.115),A(.1*gw,.125),A(.19*gw,.17)],[.034,.026,.034,.026,.034],14);rev(g,A(0,-.21),ax,[(.0,.07),(.035,.06),(.045,.02),(.062,-.02),(0,-.025)],.012);o.append(g.mesh(name+'_hl',hbrass()))
    l=S(.006);l.cyl(A(0,-.16),A(0,.12),.03,.008);[l.tor(A(0,y),ax,.03,.007) for y in np.arange(-.13,.1,.03)];o.append(l.mesh(name+'_gr',leather()));return o
def face(b,tee,F,mood='gruff',s_=1.,look=(0,-1,0),nose=1.,scar=False,ears=True,brow=0.):
    E=lambda c,r,R=None,k=.045,m='u':b.ell(F(*c),V(r)*F.s,F.R if R is None else F.R@R,k=k*F.s,m=m)
    T=lambda P,r,k=.02,m='u',n=14:b.tube(F.pts(P),np.atleast_1d(np.array(r,dtype=float))*F.s,n,k=k*F.s,m=m)
    D=lambda P,w,a:b.dent(F.pts(P),w*F.s,a*F.s);M=lambda nm,P,r,w=.02:b.mtube(nm,F.pts(P),np.atleast_1d(np.array(r,dtype=float))*F.s,w*F.s)
    j={'roar':1.,'grin':.45,'gruff':0.}[mood]
    E((0,.06,.08),(.205,.235,.2));E((0,-.07,-.03),(.18,.16,.17),k=.07);E((0,-.08,-.17-.05*j),(.175,.145,.1),k=.07);E((0,-.195,-.225-.07*j),(.085,.06,.055),k=.05);D([(0,-.26,-.235-.07*j),(0,-.255,-.21-.07*j)],.016,.014)
    for s in (1,-1):
        E((s*.115,-.165,-.065),(.07,.065,.058),k=.045);E((s*.155,-.08,-.2-.03*j),(.055,.08,.055),k=.05);M('warm',[(s*.12,-.2,-.07)],.055,.05)
        bi=.018 if mood=='grin' else (-.022 if mood!='grin' else 0);T([(s*.175,-.115,.062),(s*.105,-.205,.082),(s*.03,-.215,.058+bi)],[.028,.036,.034],k=.035)
        E((s*.088,-.225,.006),(.062,.045,.048),k=.02,m='s');T([(s*.03,-.21,.0),(s*.088,-.229,.046),(s*.15,-.176,.01)],[.012,.017,.012],k=.01);T([(s*.034,-.206,-.012),(s*.09,-.216,-.037),(s*.148,-.173,-.006)],[.011,.014,.011],k=.012)
        D([(s*.075,-.245,-.075),(s*.11,-.23,-.12),(s*.135,-.2,-.17)],.012,.012);D([(s*.15,-.16,.01),(s*.19,-.1,.02)],.006,.007);D([(s*.15,-.16,-.005),(s*.19,-.1,-.012)],.006,.007)
        E((s*.042*nose,-.268,-.075),(.03*nose,.036,.026*nose),k=.02);E((s*.02,-.295,-.095),(.012,.02,.012),k=.008,m='s')
        if ears: E((s*.205,.02,-.01),(.032,.062,.088),rot('z',s*28),k=.03);E((s*.23,.0,.0),(.02,.032,.05),rot('z',s*28),k=.015,m='s');M('warm',[(s*.23,.02,-.03)],.06,.03)
        if mood=='grin': D([(s*.13,-.21,-.1),(s*.165,-.165,-.16)],.014,.02)
    T([(0,-.205,.06),(0,-.245,.0),(0,-.28,-.05)],[.03,.034,.045],k=.025);E((0,-.305,-.06),V(.052,.052,.046)*nose,k=.02);M('warm',[(0,-.32,-.06)],.055*nose,.03)
    for z in (.115,.145): D([(-.11,-.16,z+.012),(0,-.2,z-.008),(.11,-.16,z+.012)],.009,.009)
    if mood=='gruff':
        T([(-.09,-.235,-.155),(0,-.262,-.142),(.09,-.235,-.155)],[.01,.012,.01],k=.012,m='s');T([(-.07,-.235,-.178),(0,-.255,-.172),(.07,-.235,-.178)],[.014,.022,.014],k=.018);M('warm',[(-.05,-.25,-.175),(.05,-.25,-.175)],.02,.015)
    else:
        z0=-.148;dp=.05+.055*(j>.9);sm=.03*(mood=='grin')
        E((0,-.22,z0-dp*.75),(.098+.012*(j<.9),.09,dp),k=.02,m='s')
        for s in (1,-1): T([(s*.115,-.185,z0-dp*.5+sm),(s*.07,-.238,z0+.004),(0,-.258,z0+.01)],[.014,.018,.02],k=.014)
        T([(-.112,-.18,z0-dp*.6+sm),(-.07,-.228,z0-dp*1.6),(0,-.245,z0-dp*1.85),(.07,-.228,z0-dp*1.6),(.112,-.18,z0-dp*.6+sm)],[.014,.02,.023,.02,.014],k=.016);M('warm',[(-.07,-.23,z0-dp*1.6),(0,-.25,z0-dp*1.85),(.07,-.23,z0-dp*1.6)],.025,.015)
        for i,x in enumerate(np.linspace(-.075,.075,6)):
            if mood=='grin' and i==1: continue
            tee.box(F(x,-.222+abs(x)*.45,z0-.018),V(.0135,.012,.021)*F.s,F.R@rot('z',x*200),rd=.005)
            if j>.9 and 0<i<5: tee.box(F(x,-.21+abs(x)*.45,z0-dp*1.62),V(.0135,.012,.018)*F.s,F.R@rot('z',x*200),rd=.005)
        b.tube(F.pts([(0,-.12,z0-dp*1.35),(0,-.19,z0-dp*1.3)]),V(.05,.035)*F.s,6,k=.01);M('warm',[(0,-.13,z0-dp*1.3),(0,-.19,z0-dp*1.3)],.06,.01)
    if scar: D([(.05,-.24,.12),(.1,-.235,.05)],.007,.014);D([(.1,-.235,-.04),(.135,-.215,-.13)],.008,.014);M('warm',[(.05,-.24,.12),(.095,-.235,.05)],.012,.012);M('warm',[(.1,-.235,-.04),(.135,-.215,-.13)],.013,.012)
    return [F(s*.088,-.176,.004) for s in (1,-1)]
def facehair(name,F,col,kind='stache',mood='gruff',seed=0,big=1.):
    o=[];P=[];r=[];dz=-.0 if mood=='gruff' else .012;H=lambda pts,R,n,sd:P.append(strands(F.pts(pts),V(R)*F.s,n,sd+seed))
    for s in (1,-1):
        if kind=='walrus': H([(s*.012,-.285,-.105+dz),(s*.07,-.3,-.115+dz),(s*.125,-.265,-.17),(s*.15,-.225,-.27)],[.02,.043*big,.045*big,.008],330,s)
        elif kind=='curl': H([(s*.01,-.285,-.108+dz),(s*.075,-.3,-.122+dz),(s*.16,-.265,-.12),(s*.225,-.24,-.05),(s*.215,-.25,.0)],[.02,.036*big,.028*big,.014,.004],300,s)
        elif kind in('stache','beard'): H([(s*.01,-.285,-.108+dz),(s*.07,-.295,-.12+dz),(s*.135,-.25,-.155),(s*.185,-.2,-.165)],[.018,.037*big,.028*big,.006],280,s)
        H([(s*.032,-.246,.066 if mood=='grin' else .048),(s*.09,-.246,.1 if mood=='grin' else .088),(s*.165,-.165,.078)],[.013,.021,.006],130,s+5)
        if kind=='beard':
            for k,(x,L) in enumerate(((.03,.2),(.085,.18),(.135,.13),(.17,.1))): H([(s*x,-.225+x*.55,-.2),(s*x*1.1,-.27+x*.5,-.27),(s*x*.75,-.26+x*.4,-.25-L)],[.045,.05,.006],210,s*7+k)
        if kind!='walrus' or 1: H([(s*.2,-.0,.06),(s*.215,-.035,-.03),(s*.2,-.06,-.12)],[.024,.026,.008],110,s+9)
    o.append(curves(name+'_fh',np.concatenate(P),.0042*F.s,hairm(col),taper=True));return o
def helm(name,F,plume=True,cheek=True,nasal=False,visor=False,seed=0):
    """prow-brimmed kettle helm with a brass comb and blue brush"""
    o=[];s=F.s;R=F.R.astype(f32);O=F.o.astype(f32);sg=tuple(np.r_[F.o,F.R.ravel(),s].round(4));b=S(.0068);L=lambda P:((P-O)@R)/s
    b.ell(F(0,.045,.12),V(.262,.292,.262)*s,F.R,k=0)
    def brim(P):
        p=L(P);x,y,z=p[...,0],p[...,1]-.045,p[...,2];fr=np.clip(-y/.4,0,1);z=z-.098-.06*fr**2*1.0+.55*x*x*(1-fr)-.05*np.clip(y/.4,0,1);r=np.hypot(x/.355,(y)/(.44+.03*(y<0)));d=(r-1)*.34;return (np.sqrt(np.maximum(d+.02,0)**2+np.maximum(np.abs(z)-.012,0)**2)-.017)*s*.85
    b._p('u',brim,.03*s,[F(0,.045,.1)],.5*s,('brim',sg));b.ell(F(0,.05,.03),V(.222,.25,.262)*s,F.R,k=.01,m='s');b.op('s',lambda P:(lambda p:np.maximum(np.abs(p[...,0])-.2,np.maximum(p[...,2]-.092,p[...,1]+.03))*s)(L(P)),.015,sig=('fc',sg))
    b.dent(F.pts([(-.2,-.08,.26)]),.06*s,.02*s);b.dent(F.pts([(.13,-.2,.24),(.2,-.08,.27),(.22,.05,.24)]),.01*s,.018*s)
    Ry=np.stack([-F.R[:,1],F.R[:,2],-F.R[:,0]],1);comb=[(-.28,.14),(-.33,.24),(-.25,.4),(-.05,.475),(.14,.44),(.26,.33),(.29,.2),(.2,.12)];poly(b,V(comb)*s,F(0,0,0),Ry,.026*s,.006,.0,k=.02*s)
    if cheek:
        for q in (1,-1): b.ell(F(q*.232,-.045,-.055),V(.024,.095,.14)*s,F.R@rot('z',q*-20)@rot('y',q*6),k=.012)
    if nasal: b.tube(F.pts([(0,-.27,.12),(0,-.3,.04),(0,-.345,-.035)]),V(.026,.028,.036)*s,8,k=.012)
    b.disp(lambda p:fbm(p,7,3,seed+1)*.01,'hl%d'%seed);b.mask('paint',lambda P:(lambda p:np.maximum(.17-p[...,2],np.abs(p[...,0])-.5)*s)(L(P)) if visor else (lambda p:np.maximum(np.abs(np.arctan2(p[...,0],p[...,2]-.05))-9,9)*0+1.)(L(P)),.004);b.sig.append(('hp',visor,sg));o.append(b.mesh(name+'_helm',steel()))
    g=S(.006);g.tube(F.pts([(0,-y*1.03,z+.012) for y,z in [(c[0]*-1*-1,c[1]) for c in comb[:7]]]),.021*s,30,k=0)
    el=lambda z,k_=1.02:[F(k_*.262*math.sqrt(1-((z-.12)/.262)**2)*math.cos(a),.045+k_*.292*math.sqrt(1-((z-.12)/.262)**2)*math.sin(a),z) for a in np.linspace(0,6.2832,60)]
    g.tube(el(.15),.017*s,raw=True);g.tube(el(.115),.013*s,raw=True)
    for a in np.arange(14)*.4488: g.ell(F(.272*math.cos(a),.045+.302*math.sin(a),.133),.02*s,k=.004)
    if cheek:
        for q in (1,-1): g.ell(F(q*.262,-.03,.03),.03*s,k=.004)
    g.disp(lambda p:fbm(p,14,2,1)*.004,'hb');o.append(g.mesh(name+'_helmb',hbrass()))
    if plume:
        PS=[]
        for i,(y,z) in enumerate(((-.2,.42),(-.08,.47),(.06,.46),(.18,.41),(.27,.31))): PS.append(strands(F.pts([(0,y,z-.02),(0,y+.04+.02*i,z+.12),(.02,y+.15+.03*i,z+.17-.02*i),(.03,y+.28+.03*i,z+.06-.05*i)]),V(.03,.055,.05,.012)*s,230,i+seed,wave=.01))
        o.append(curves(name+'_plume',np.concatenate(PS),.0048*s,hairm('blue')))
    return o
JD=dict(pel=(0,.05,.68),che=(0,.0,1.08),hd=(0,-.13,1.5),hr=eul(-4),shL=(.41,0,1.27),shR=(-.41,0,1.27),elL=(.62,.04,.98),elR=(-.62,.04,.98),haL=(.6,-.3,.86),haR=(-.6,-.3,.86),hpL=(.17,.05,.6),hpR=(-.17,.05,.6),knL=(.24,-.08,.37),knR=(-.24,-.08,.37),ftL=(.27,.02,.09),ftR=(-.27,.02,.09),toL=(.18,-1,0),toR=(-.18,-1,0))
def skel(J,hs):
    j=dict(JD);j.update(J);j={k:(V(v) if k!='hr' else v) for k,v in j.items()};P,C=j['pel'],j['che'];up=nrm(C-P);X=nrm(j['shL']-j['shR']);Y=nrm(np.cross(up,X));Z=np.cross(X,Y);B=np.stack([X,Y,Z],1);return j,P,C,up,X,Y,Z,B,Fr(j['hd'],j['hr'],hs)
def finish(name,o,b,tee,eyes,F,look,eyec,hs,sk_):
    b.disp(lambda p:fbm(p,9,3,3)*.004,'hsk');o.append(b.mesh(name+'_skin',sk_))
    if tee.ops:o.append(tee.mesh(name+'_teeth',bone('#efe6cc','#a08050')))
    for i,e in enumerate(eyes): o.append(eyeball(f'{name}_eye{i}',e,.053*hs,F.R@nrm(V(look)+V((-.1 if i==0 else .1),0,0)),heye(eyec)))
def soldier(name,J,mood='gruff',hands={},hairc='ginger',fh='walrus',hs=1.16,look=(0,-1,-.03),scar=False,nasal=False,visor=False,plume=True,skinc=None,eyec='#3f86c8',seed=0,nose=1.):
    j,P,C,up,X,Y,Z,B,F=skel(J,hs);f=-Y;q=lambda x,y,z:C+B@V(x,y,z);o=[];PART[0]='body';b=PS(.0062);tee=PS(.005);cl=PS(.0085);ml=PS(.009);pl=PS(.0078);le=PS(.0078);br=PS(.0065);nl=S(.02)
    # torso: mail, breastplate, faulds
    ml.ell(q(0,0,.0),(.36,.27,.33),B,k=.1);ml.ell(P,(.32,.28,.2),B,k=.1);ml.cone(q(0,.02,.2),F(0,.04,-.14),.24,.2,k=.08);ml.cone(P,P-up*.18,.34,.385,k=.06);ml.op('s',f_ell(P-up*.36,(.36,.36,.24),B),.02,sig='sk%s'%P.round(3))
    pl.ell(q(0,-.02,.0),(.4,.31,.31),B,k=.08);pl.ell(q(0,-.1,-.14),(.33,.28,.24),B,k=.1);pl.ell(q(0,0,.33),(.23,.24,.14),B,k=.03,m='s');pl.dent([q(0,-.4,.15),q(0,-.42,-.1),q(0,-.4,-.32)],.022,-.028)
    pl.dent([q(.18,-.4,.02)],.07,.035);pl.dent([q(-.3,-.3,-.12),q(-.12,-.42,-.03)],.009,.016);pl.dent([q(-.22,-.35,.12)],.05,.025)
    for i in range(2): pl.cone(P+up*(.1-.09*i),P+up*(.02-.09*i),.335+.025*i,.375+.025*i,k=.004)
    pl.op('s',f_ell(P-up*.33,(.38,.38,.27),B),.01,sig='f%s'%P.round(3));pl.op('s',f_box(P-up*.2+f*.4,(.13,.2,.27),B,.03),.01,sig=('g',tuple(P.round(3)),tuple(B.ravel().round(3))))
    br.tube([q(.24*math.cos(a),-.02+.25*math.sin(a)*1.02,.225+.045*math.sin(a)*-1*.6) for a in np.linspace(0,6.283,40)],.02,raw=True)
    # scarf
    sc_=[q(.23*math.cos(a),-.02+.225*math.sin(a),.27+.02*math.sin(a)) for a in np.linspace(0,6.283,30)];cl.tube(sc_,.06,raw=True,k=.02);cl.tube([p+V(0,0,.05)*1 for p in sc_],.045,raw=True,k=.02);cl.ell(F(0,-.12,-.22),V(.17,.2,.2)*hs,F.R,k=.01,m='s')
    for s,k in ((1,'L'),(-1,'R')):
        PART[0]='arm_'+k.lower();a,e,hd=j['sh'+k],j['el'+k],j['ha'+k];ud=nrm(e-a);fd=nrm(hd-e);w=hd-fd*.17
        cl.cone(a,e,.165,.15,k=.05);cl.ell(a*.4+e*.6,(.165,.165,.14),frame_to(ud),k=.05);cl.ell(e,.13,k=.04)
        for t in (.45,.62,.8): Rr=frame_to(ud);cl.dent([a*(1-t)+e*t+Rr@V(math.cos(x)*.17,math.sin(x)*.17,.03*math.sin(x*2+t*9)) for x in np.linspace(0,6.283,14)],.016,.02,40)
        pl.cone(e+fd*.06,w,.14,.115,k=.02);pl.ell(e-nrm(ud-fd+1e-6)*-.03,(.135,.135,.12),frame_to(ud),k=.02);pl.cone(w-fd*.07,w+fd*.02,.155,.125,k=.012);br.tor(w-fd*.1,fd,.155,.016);br.ell(e+nrm(ud-fd+1e-6)*.13,.035,k=0)
        hh=hands.get(k,('fist',))
        if hh[0]=='grip': sd=hh[4] if len(hh)>4 else s;grip(le,nl,hd,hh[1],hh[2],hh[3],side=sd,s=1.12*HANDS,wr=w);aa=nrm(hh[1]);nn=nrm(V(hh[2])-aa*np.dot(V(hh[2]),aa));pl.ell(hd+nn*(hh[3]+.13*HANDS)+np.cross(aa,nn)*sd*.02,(.16,.05,.12),np.stack([aa,nn,np.cross(aa,nn)],1),k=.01)
        elif hh[0]=='open': openhand(le,nl,hd,hh[1],hh[2],side=hh[3] if len(hh)>3 else s,s=1.12*HANDS);le.cone(w,hd-fd*.05,.12,.11,k=.05)
        PART[0]='leg_'+k.lower();h_,kn,ft=j['hp'+k],j['kn'+k],j['ft'+k];to=nrm(j['to'+k]);RT=np.stack([np.cross(V(0,0,1),-to),-to,V(0,0,1)],1)
        cl.cone(h_,kn,.185,.15,k=.06);cl.ell(kn+V(0,0,.04),(.165,.165,.12),k=.05);pl.cone(kn-V(0,0,.05),ft+V(0,0,.1),.145,.125,k=.02);pl.ell(kn+to*.05,(.125,.1,.125),RT,k=.015);pl.ell(kn+to*.12,(.05,.06,.06),RT,k=.02);br.tor(kn-V(0,0,.1)+to*.01,nrm(ft-kn),.148,.014)
        le.cone(ft+V(0,0,.14),ft,.13,.13,k=.05);le.ell(ft+to*.1,(.135,.22,.1),RT,k=.06);le.ell(ft-to*.05,(.125,.13,.1),RT,k=.05);le.op('s',f_box(ft-V(0,0,.17),(.5,.5,.09),RT,.01),.015,sig=('fl',tuple(ft.round(3))));le.box(ft+to*.07-V(0,0,.075),(.105,.2,.02),RT,rd=.015,k=.03);pl.ell(ft+to*.21,(.122,.12,.095),RT,k=.01)
        PART[0]='arm_'+k.lower()
        ps=S(.007);Rp=B@rot('y',s*28);c=a+B@V(s*.045,.0,.03);r=V(.255,.265,.215)
        ps.ell(c,r,Rp,k=0);ps.op('i',(lambda c,u:lambda P_:-((P_-c.astype(f32))@u.astype(f32)))(c-Rp[:,2]*.03,Rp[:,2]),.008,sig=('pp',tuple(c.round(3)),tuple(Rp.ravel().round(3))))
        ps.dent([c+Rp@V(s*.14,-.2,.1)],.06,.03);ps.dent([c+Rp@V(-.05,-.2,.15),c+Rp@V(s*.12,-.12,.2)],.008,.016);ps.disp(lambda p:fbm(p,6,3,2)*.01,'pd');ps.mask('paint',(lambda c,u:lambda P_:-((P_-c.astype(f32))@u.astype(f32)))(c+Rp[:,2]*.0,Rp[:,2]),.004);ps.sig.append(('pm',tuple(c.round(3))))
        o.append(ps.mesh(name+'_paul'+k,steel()));br.tube([c+Rp@V(1.0*r[0]*math.cos(x),1.0*r[1]*math.sin(x),-.028) for x in np.linspace(0,6.283,50)],.024,raw=True);pl.ell(c+Rp@V(s*.03,0,-.07),(.225,.235,.17),Rp,k=0);br.ell(c+Rp@V(0,0,.215),(.05,.05,.03),Rp,k=0)
        for x in np.arange(5)*.6-1.2+(0 if s>0 else 3.1416): br.ell(c+Rp@V(.95*r[0]*math.cos(x),.95*r[1]*math.sin(x),.035),.018,k=0)
    ml.disp(lambda p:fbm(p,6,3,5)*.012,'ml');cl.disp(lambda p:fbm(p,(6,6,9),3,7)*.012,'cl');pl.disp(lambda p:fbm(p,6,3,9)*.012,'pl');le.disp(lambda p:fbm(p,9,3,4)*.007,'le')
    o+=[ml.mesh(name+'_mail',mail()),cl.mesh(name+'_cloth',hcloth()),pl.mesh(name+'_plate',steel()),le.mesh(name+'_leath',leather('#7a4a26','#3a2010',2.4)),br.mesh(name+'_brass',hbrass())]
    PART[0]='head';eyes=face(b,tee,F,mood,1.,look,nose,scar,ears=False);finish(name,o,b,tee,eyes,F,look,eyec,hs,skinc or hskin());o+=facehair(name,F,hairc,fh,mood,seed);o+=helm(name,F,plume,True,nasal,visor,seed)
    # belt + tabard
    t=np.linspace(0,6.283,17)[:-1];kc=P+up*.1;bt=S(.01);bt.ell(P,(.37,.34,.24),B,k=.1);bt.ops+=pl.ops[:0]
    pl_only=pl;s_,X_,N_=strap(name+'_belt',pl_only,[kc+B@V(math.cos(a)*.5,math.sin(a)*.5,0) for a in t],.1,.024,leather('#6a3f20','#2c1709'),off=.01);o.append(s_)
    i=np.argmax(X_@f-1.5*np.abs((X_-P)@X));c=X_[i]+N_[i]*.02;Rb=np.stack([X,-N_[i],np.cross(X,-N_[i])],1);bk=S(.0055);bk.box(c,(.095,.03,.08),Rb,rd=.02);bk.box(c+N_[i]*.03,(.062,.03,.048),Rb,rd=.015,m='s');bk.box(c+N_[i]*.02,(.075,.012,.014),Rb,rd=.008);o.append(bk.mesh(name+'_bk',hbrass()))
    for sg,n_ in ((1,1),(-1,2)):
        c0=c if sg>0 else X_[np.argmin(X_@f+1.5*np.abs((X_-P)@X))]
        fl=flap(name+'_tab%d'%n_,[c0-up*.03+f*.03*sg+X*x-f*sg*abs(x)*.25 for x in np.linspace(-.21,.21,7)],nrm(-up+f*sg*.12),.5,hcloth(dev='#e8b040'),50,50,.022,2,.05,.016,n_+seed*3,out=f*sg,curl=.03,taper=-.12);me=fl.data;u=np.zeros(len(me.vertices),f32);v=u.copy();me.attributes['u'].data.foreach_get('value',u);me.attributes['t'].data.foreach_get('value',v)
        x=(u-.5)*.46;y=(.56-v)*.5;d=beld(x,y,.62);me.attributes.new('em','FLOAT','POINT').data.foreach_set('value',np.clip(.5-d/.012,0,1).astype(f32));e2=np.maximum(np.clip(.5-(.022-np.minimum(.23-np.abs(x),.5))/-.01,0,0),((v>.9)&(v<.96))*1.);me.attributes.new('em2','FLOAT','POINT').data.foreach_set('value',e2.astype(f32));o.append(fl)
    PART[0]='body';o=flat(o);return o,dict(j=j,F=F,B=B,q=q,body=pl)
soldier_=soldier
def footman(pos=(0,0,0),rt=0.,pose='guard',sc=1.,**kw):
    """pose: 'guard' | 'charge' | 'watch'.  returns (objects, info)"""
    n='ft_'+pose
    def soldier(*a,**k): k.update(zip(('name','J','mood','hands','hairc','fh'),a));k.update(kw);return soldier_(**k)
    if pose=='guard':   # braced behind the shield, sword held back low
        hL=V(.44,-.55,.92);Rs=eul(-6,2,14);ax=nrm(V(-.35,-.75,.55));hR=V(-.72,-.18,.92)
        o,d=soldier(n,dict(pel=(0,.1,.66),che=(0,.02,1.05),hd=(-.02,-.17,1.46),hr=eul(-3,2,-10),shL=(.4,-.1,1.24),shR=(-.41,.06,1.25),elL=(.68,-.24,.98),haL=hL,elR=(-.74,.2,1.0),haR=hR,knL=(.27,-.2,.37),ftL=(.3,-.2,.09),knR=(-.27,.04,.35),ftR=(-.36,.24,.09),toR=(-.55,-1,0)),'gruff',{'L':('grip',(0,0,1),(0,1,0),.035),'R':('grip',ax,(-.5,.2,-.1),.033)},'ginger','walrus',look=(-.1,-1,-.05));sh=(hL,Rs,0);sw=(hR,ax,(1,.0,.3))
    elif pose=='rest':  # neutral stand for rigging
        hL=V(.68,-.3,.9);Rs=eul(-2,0,16);ax=nrm(V(-.62,-.3,.75));hR=V(-.82,-.26,.86)
        o,d=soldier(n,dict(pel=(0,.04,.69),che=(0,.0,1.1),hd=(0,-.1,1.52),hr=eul(0),shL=(.42,0,1.28),shR=(-.42,0,1.28),elL=(.7,.04,1.02),haL=hL,elR=(-.7,.06,.99),haR=hR,ftL=(.27,.0,.09),ftR=(-.27,.0,.09),toL=(.12,-1,0),toR=(-.12,-1,0)),'gruff',{'L':('grip',(0,0,1),(0,1,0),.035),'R':('grip',ax,(-1,.1,0),.033)},'ginger','walrus',look=(0,-1,0));sh=(hL,Rs,0);sw=(hR,ax,(1,0,.8),1.4,2.05)
    elif pose=='charge': # shouting, sword high
        hL=V(.5,-.62,1.0);Rs=eul(4,-8,20);ax=nrm(V(-.3,.35,.95));hR=V(-.74,-.1,1.72)
        o,d=soldier(n,dict(pel=(0,.14,.66),che=(.02,-.04,1.04),hd=(0,-.26,1.44),hr=eul(2,-4,-6),shL=(.42,-.16,1.22),shR=(-.4,.0,1.28),elL=(.74,-.36,1.0),haL=hL,elR=(-.8,.06,1.38),haR=hR,knL=(.27,-.34,.42),ftL=(.29,-.42,.13),knR=(-.24,.16,.36),ftR=(-.3,.48,.12)),'roar',{'L':('grip',(0,0,1),(0,1,0),.035),'R':('grip',ax,(-.3,.6,-.4),.033)},'brown','stache',look=(0,-1,.0),scar=True,visor=True,eyec='#6a4a24',seed=1,skinc=hskin('#c98a62','#ab5f42','#8a4e38'));sh=(hL,Rs,1);sw=(hR,ax,(1,-.3,.2),1.35,2.0)
    else:               # on watch: shield grounded, sword on shoulder
        hL=V(.6,-.34,1.02);Rs=eul(-4,0,10);ax=nrm(V(-.12,.62,.75));hR=V(-.56,-.3,1.06)
        o,d=soldier(n,dict(pel=(0,.04,.69),che=(0,.0,1.1),hd=(0,-.1,1.53),hr=eul(-1,3,-16),elL=(.7,.1,1.08),haL=hL,elR=(-.7,.06,.98),haR=hR,ftL=(.27,-.02,.09),ftR=(-.27,.02,.09),toL=(.4,-1,0),toR=(-.4,-1,0)),'gruff',{'L':('grip',(0,0,1),(0,1,0),.035),'R':('grip',ax,(-.5,-.4,-.3),.033)},'grey','beard',look=(-.15,-1,.03),seed=2,nose=1.15,eyec='#5a7a5a');sh=(hL+V(0,0,-.27),Rs,0);sw=(hR,ax,(1,-.2,.2))
    c,Rs,sd=sh;Rm=Rs@np.array([[1,0,0],[0,0,-1],[0,1,0]],float);o+=shield(n+'s',V(c)+Rm@V(0,0,.12),Rm,pose not in ('watch','rest'),sd);o+=sword(n+'w',*sw);tagparts(o);T=place(o,pos,rt,sc);return o,dict(top=T((0,0,1.95)),tip=T(V(sw[0])+nrm(sw[1])*.88),head=T(d['F'].o),pivot=pivots(d['j'],d['F'],T))

def pickaxe(name,c,ax,tip,lo=-.35,up=.62):
    ax=nrm(ax);e=nrm(V(tip)-ax*np.dot(V(tip),ax));n=np.cross(ax,e);A=lambda x,y,z=0:V(c)+e*x+ax*y+n*z;o=[];w=S(.007)
    w.tube([A(0,lo),A(.012,(lo+up)*.4),A(-.01,(lo+up)*.7),A(0,up+.07)],[.036,.03,.031,.036],14);w.ell(A(0,lo),.045,k=.02);w.disp(lambda p:fbm(p,9,3,1)*.006,'pw');o.append(w.mesh(name+'_h',wood(2)))
    m=S(.006);m.tube([A(-.56,up-.2),A(-.33,up-.03),A(0,up+.03),A(.33,up-.03),A(.58,up-.22)],[.02,.068,.088,.07,.012],24);m.box(A(0,up+.01),(.085,.1,.085),np.stack([e,ax,n],1),rd=.015,k=.02);m.disp(lambda p:fbm(p,8,4,2)*.008,'pm');o.append(m.mesh(name+'_m',blade()));return o
def coil(name,F,prof,r,mat,turns_gap=1.6,wob=.0,sd=0):
    """coiled straw rope following a profile [(radius,z)]"""
    P=spl([(a,b_,0) for a,b_ in prof],200);L=np.r_[0,np.cumsum(np.linalg.norm(np.diff(P,axis=0),axis=1))];T=[];a=0;l=0
    while l<L[-1]:
        x=np.interp(l,L,P[:,0]);z=np.interp(l,L,P[:,1]);T.append(F(x*math.cos(a),x*math.sin(a),z+wob*x*x*math.sin(a*2+1)+wob*.8*x*x*math.sin(a+2.2)));da=min(.35,.035/max(x,.02));a+=da;l+=da/6.283*r*turns_gap
    return rope(name,[T],r,mat)
def strawhat(name,F):
    o=[coil(name+'_hat',Fr(F(0,.05,.13),F.R@rot('x',-30)@rot('y',7),F.s),[(.012,.215),(.1,.21),(.17,.17),(.2,.08),(.222,.0),(.3,-.018),(.4,-.035),(.52,-.045)],.0155,straw(),1.55,.45)]
    G=Fr(F(0,.05,.13),F.R@rot('x',-30)@rot('y',7),F.s);c=S(.007);c.tube([G(.225*math.cos(a),.225*math.sin(a),.035+.008*math.sin(3*a)) for a in np.linspace(0,6.2832,50)],.026*F.s,raw=True);c.tube([G(.225*math.cos(a),.225*math.sin(a),.062) for a in np.linspace(0,6.2832,50)],.02*F.s,raw=True,k=.02);c.ell(G(.24,.08,.045),.04,k=.02);c.tube([G(.24,.08,.04),G(.3,.13,.03),G(.36,.17,-.01)],[.02,.03,.02],8);o.append(c.mesh(name+'_hband',hcloth()));rg=np.random.default_rng(3);a=rg.random(260)*6.28
    P=np.array([G(.52*math.cos(x),.52*math.sin(x),-.05+.45*.2704*(math.sin(2*x+1)+.8*math.sin(x+2.2))) for x in a]);D=np.array([G.R@V(math.cos(x),math.sin(x),-.15) for x in a]);o.append(hair(name+'_hfr',P,D,rg.uniform(.02,.08,260),.004,straw(),4,(0,0,-.3),.15,taper=False));return o
def nuggets(name,c,R,rx,rz,n,s=(.05,.1),seed=0,em=1.6):
    rg=np.random.default_rng(seed);b=S(.0085)
    for i in range(n):
        a=rg.random()*6.28;r=math.sqrt(rg.random());p=V(c)+R@V(rx*r*math.cos(a),rx*r*math.sin(a),rz*(1-r*r)+rg.normal()*.012);z=rg.uniform(*s);b.box(p,V(z,z*rg.uniform(.6,.9),z*rg.uniform(.6,.9)),eul(*rg.uniform(0,360,3)),rd=z*.4,k=.008)
    b.disp(lambda p:ridge(p,(9,9,9),3,3)*.012,'ng');return b.mesh(name,goldore(em),(.02,.06))
def worker(pos=(0,0,0),rt=0.,pose='carry',sc=1.,glow=1.6,tool='pick',load=None):
    """pose: 'carry' (walking, basket of glowing gold on the back, waving) | 'mine' (pickaxe swung overhead). returns (objects, info)"""
    n='wk_'+pose;hs=1.36;car=pose=='carry'
    if car: J=dict(pel=(0,.04,.62),che=(0,-.07,.98),hd=(0,-.28,1.36),hr=eul(-4,6,8),shL=(.37,-.1,1.15),shR=(-.37,-.04,1.15),elL=(.74,-.1,1.12),haL=(.86,-.34,1.46),elR=(-.62,-.06,.86),haR=(-.48,-.42,1.0),knL=(.2,-.34,.44),ftL=(.24,-.46,.17),knR=(-.2,.1,.33),ftR=(-.25,.36,.1));ax=nrm(V(-.12,.72,.62));tip=(1,0,.3);hands={'L':('open',(.1,-.05,1),(.1,1,.1),-1),'R':('grip',ax,(-.5,-.4,-.4),.032)};lo,up=-.38,.72
    elif pose=='rest':
        J=dict(pel=(0,.04,.63),che=(0,0,1.),hd=(0,-.13,1.4),hr=eul(0),shL=(.37,0,1.18),shR=(-.37,0,1.18),elL=(.62,.02,.92),haL=(.7,-.14,.68),elR=(-.62,.0,.92),haR=(-.72,-.26,.76),knL=(.23,-.05,.35),ftL=(.25,0,.09),knR=(-.23,-.05,.35),ftR=(-.25,0,.09));ax=nrm(V(-.06,-.18,1));tip=(0,-1,0);hands={'L':('grip',(0,-1,.1),(1,.0,.1),.03),'R':('grip',ax,(-1,.1,0),.032)};lo,up=-.5,.75
    else:
        J=dict(pel=(0,.08,.62),che=(0,.04,1.0),hd=(0,-.16,1.4),hr=eul(-2,-5,-6),shL=(.36,.0,1.2),shR=(-.36,.02,1.2),elL=(.52,-.12,1.5),haL=(.1,-.02,1.82),elR=(-.6,.06,1.46),haR=(-.17,.1,1.98),knL=(.26,-.24,.38),ftL=(.3,-.26,.09),knR=(-.24,.1,.35),ftR=(-.32,.34,.1),toR=(-.4,-1,0));ax=nrm(V(-.55,.4,.72));tip=(0,-1,.5);hands={'L':('grip',ax,(.4,.6,-.2),.032),'R':('grip',ax,(-.1,.9,-.2),.032)};lo,up=-.12,.62
    j,P,C,up_,X,Y,Z,B,F=skel(J,hs);f=-Y;q=lambda x,y,z:C+B@V(x,y,z);o=[];PART[0]='body';b=PS(.0062);tee=PS(.005);tu=PS(.0085);sh=PS(.008);tr=PS(.0085);le=PS(.0075);nl=PS(.0055)
    tu.ell(q(0,0,.02),(.34,.27,.28),B,k=.1);tu.ell(P*.62+C*.38+f*.09,(.36,.34,.3),B,k=.12);tu.ell(P,(.33,.3,.2),B,k=.08);tu.cone(P,P-up_*.17,.34,.4,k=.06);tu.op('s',f_ell(P-up_*.36,(.36,.36,.24),B),.02,sig='wk%s'%P.round(3));tu.dent([q(0,-.36,.24),q(0,-.42,.0)],.02,.03)
    for a in np.arange(9)*.698: tu.dent([P+up_*.02+B@V(.36*math.cos(a),.36*math.sin(a),0),P-up_*.18+B@V(.43*math.cos(a+.1),.43*math.sin(a+.1),0)],.03,.022)
    PART[0]='head';b.cone(q(0,.02,.2),F(0,.04,-.12),.17,.16,k=.06);PART[0]='body';sh.tube([q(.2*math.cos(a),-.03+.2*math.sin(a),.25+.02*math.cos(2*a)) for a in np.linspace(0,6.283,30)],.055,raw=True,k=.02)
    for s,k in ((1,'L'),(-1,'R')):
        PART[0]='arm_'+k.lower();a,e,hd=j['sh'+k],j['el'+k],j['ha'+k];ud=nrm(e-a);fd=nrm(hd-e);w=hd-fd*.15;Rf=frame_to(fd);sh.ell(a,(.175,.17,.17),k=.07);sh.cone(a,e,.155,.145,k=.05);sh.ell(a*.45+e*.55,(.16,.16,.15),frame_to(ud),k=.05);PART[0]='body';tu.ell(a-V(s*.05,0,-.02),(.17,.18,.17),k=.08);PART[0]='arm_'+k.lower()
        for t in (0,.05,.1): sh.tor(e+fd*(t-.0),fd,.125-.01*t,.032,k=.012)
        for t in (.4,.65): Rr=frame_to(ud);sh.dent([a*(1-t)+e*t+Rr@V(math.cos(x)*.16,math.sin(x)*.16,.03*math.sin(x*2+t*9)) for x in np.linspace(0,6.283,14)],.016,.02,40)
        L=np.linalg.norm(hd-e);b.cone(e,w,.115,.09,k=.04);b.ell(e+fd*L*.38,(.135,.125,.17),Rf,k=.05);b.dent([e+fd*.1+Rf[:,0]*.14,e+fd*L*.7+Rf[:,0]*.1],.015,.012);b.mtube('dirt',[hd],.06,.1)
        hh=hands[k]
        if hh[0]=='grip': grip(b,nl,hd,hh[1],hh[2],hh[3],side=s,s=1.12*HANDS,wr=w)
        else: openhand(b,nl,hd,hh[1],hh[2],side=hh[3]*s,s=1.12*HANDS);b.cone(w,hd-fd*.05,.095,.1,k=.05)
        PART[0]='leg_'+k.lower();h_,kn,ft=j['hp'+k],j['kn'+k],j['ft'+k];to=nrm(j['to'+k]);tl=0 if car and k=='L' else (.5 if car else 0);RT=np.stack([np.cross(V(0,0,1),-to),-to,V(0,0,1)],1)@rot('x',(-14 if k=='L' else 20) if car else 0)
        tr.cone(h_,kn,.18,.15,k=.06);tr.ell(kn,(.155,.155,.14),k=.05);tr.cone(kn,ft+V(0,0,.17),.14,.13,k=.04);U=lambda x,y,z:ft+RT@V(x,y,z)
        le.cone(U(0,.02,.2),U(0,0,0),.14,.135,k=.05);le.tor(U(0,.02,.2),RT[:,2],.135,.034,k=.01);le.ell(U(0,-.12,.005),(.15,.24,.12),RT,k=.06);le.ell(U(0,-.26,.0),(.14,.13,.12),RT,k=.04);le.ell(U(0,.06,0),(.13,.13,.11),RT,k=.05);le.op('s',f_box(U(0,0,-.18),(.4,.6,.09),RT,.01),.015,sig=('bt',tuple(ft.round(3)),k));le.box(U(0,-.09,-.083),(.12,.24,.02),RT,rd=.015,k=.02);le.dent([U(-.13,-.05,.05),U(0,-.13,.12),U(.13,-.05,.05)],.014,.018);le.dent([U(-.14,-.18,.02),U(0,-.2,.13),U(.14,-.18,.02)],.012,.014)
    tu.disp(lambda p:fbm(p,(6,6,9),3,7)*.014,'tu');sh.disp(lambda p:fbm(p,8,3,7)*.012,'sh');tr.disp(lambda p:fbm(p,(7,7,10),3,2)*.016,'tr');le.disp(lambda p:fbm(p,8,3,4)*.01,'lb')
    o+=[tu.mesh(n+'_tunic',hcloth()),sh.mesh(n+'_shirt',shirt()),tr.mesh(n+'_trous',hcloth('#6b4c30','#38240f',1.,None,.1)),le.mesh(n+'_boots',leather('#80502a','#3d2210',2.2)),nl.mesh(n+'_nails',bone('#e8c0a0','#a06a50'))]
    PART[0]='head';eyes=face(b,tee,F,'grin',1.,(-.1,-1,.02),1.25);finish(n,o,b,tee,eyes,F,(.05,-1,.0),'#4a8a4a' if car else '#3f86c8',hs,hskin('#e6a884','#cf7f60','#b8694c'));o+=facehair(n,F,'blond' if car else 'ginger','curl' if car else 'stache','grin',4);o+=strawhat(n,F)
    PART[0]='body';kc=P+up_*.09;t=np.linspace(0,6.283,17)[:-1];s_,X_,N_=strap(n+'_belt',tu,[kc+B@V(math.cos(a)*.5,math.sin(a)*.5,0) for a in t],.085,.022,leather('#6a3f20','#2c1709'),off=.008);o.append(s_);i=np.argmax(X_@f-1.5*np.abs((X_-P)@X));c=X_[i]+N_[i]*.02;Rb=np.stack([X,-N_[i],np.cross(X,-N_[i])],1);bk=S(.0055);bk.box(c,(.075,.028,.065),Rb,rd=.02);bk.box(c+N_[i]*.03,(.048,.03,.038),Rb,rd=.012,m='s');bk.box(c+N_[i]*.02,(.06,.012,.012),Rb,rd=.008);o.append(bk.mesh(n+'_bk',hbrass()))
    o+=(pickaxe if tool=='pick' else axe)(n+'_pick',j['haR'],ax,tip,lo,up);info={}
    if car or load:
        Rk=B@rot('x',10);BF=Fr(q(-.04,.54,-.2),Rk,1.08);prof=[(.02,.0),(.2,.0),(.25,.08),(.29,.3),(.34,.55),(.37,.62)];o.append(coil(n+'_bask',BF,prof,.027,straw(),1.5));s1=S(.01);s1.tor(BF(0,0,.63),Rk[:,2],.37,.04);s1.disp(lambda p:fbm(p,9,3,1)*.01,'bk');o.append(s1.mesh(n+'_brim',wood(0,'#9a6c3a','#5a3818')));o+=[nuggets(n+'_gold',BF(0,0,.57),Rk,.35,.36,95,(.05,.11),2,glow)] if load!='wood' else logs(n+'_load',BF)
        for s in (1,-1): o.append(strap(n+'_str%d'%s,tu_u(tu,sh),[q(s*.2,.3,.1),q(s*.24,.16,.28),q(s*.25,-.05,.32),q(s*.25,-.26,.2),q(s*.27,-.3,-.05),q(s*.33,-.1,-.24),q(s*.28,.2,-.3)],.075,.02,leather('#5a3318','#2a1408'),closed=False,off=.012)[0])
        info['gold']=BF(0,-.1,.95)
    o=flat(o);T=place(o,pos,rt,sc);info={k_:T(v) for k_,v in info.items()};info.update(head=T(F.o),hand=T(j['haR']),pivot=pivots(j,F,T));return tagparts(o),info
def pivots(j,F,T): return {k:T(v) for k,v in dict(head=F(0,.05,-.2),arm_l=j['shL'],arm_r=j['shR'],elbow_l=j['elL'],elbow_r=j['elR'],hand_l=j['haL'],hand_r=j['haR'],leg_l=j['hpL'],leg_r=j['hpR'],knee_l=j['knL'],knee_r=j['knR'],body=j['pel']).items()}
def axe(name,c,ax,tip,lo=-.35,up=.62):
    ax=nrm(ax);e=nrm(V(tip)-ax*np.dot(V(tip),ax));R=np.stack([e,ax,np.cross(e,ax)],1);A=lambda x,y,z=0:V(c)+R@V(x,y,z);o=[];w=S(.007);w.tube([A(0,lo),A(.012,(lo+up)*.5),A(0,up+.07)],[.036,.03,.036],10);w.ell(A(0,lo),.045,k=.02);w.disp(lambda p:fbm(p,9,3,1)*.006,'pw');o.append(w.mesh(name+'_h',wood(2)))
    m=S(.006);poly(m,[(-.09,up-.07),(.06,up-.07),(.2,up-.17),(.33,up-.25),(.39,up-.08),(.38,up+.12),(.3,up+.22),(.16,up+.1),(.06,up+.06),(-.09,up+.06)],c,R,.045,.006,.1);m.disp(lambda p:fbm(p,8,4,2)*.006,'pm');o.append(m.mesh(name+'_m',steel('#a3a9b2',.2)));return o
def logs(name,BF):
    w=S(.011);rg=np.random.default_rng(4)
    for i,(x,y) in enumerate(((-.17,.0),(.16,.05),(0,.2),(.02,-.18),(-.2,.2),(.22,-.17))): w.cyl(BF(x,y,.3),BF(x*1.5,y*1.5,1.0+.12*(i%3)),.115,.02)
    w.disp(lambda p:fbm(p,(7,7,2),4,3)*.02,'lg');return [w.mesh(name,wood(2,'#9a6a3c','#5a3a1c'))]
def tu_u(a,b):
    c=S(.01);c.ops=a.ops+b.ops;return c
