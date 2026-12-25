from orc import *
def f_poly(pts,O,R,h,rd=.004,bev=0.):
    """extruded polygon: local x,y polygon, z thickness; bev thins towards the outline"""
    Pp=np.array(pts,dtype=f32);O=V(O).astype(f32);R=R.astype(f32)
    def f(P):
        p=(P-O)@R;x=p[...,0];y=p[...,1];d=np.full(x.shape,1e9,f32);s=np.ones(x.shape,f32);n=len(Pp)
        for i in range(n):
            a=Pp[i];b=Pp[i-1];e=b-a;wx=x-a[0];wy=y-a[1];t=np.clip((wx*e[0]+wy*e[1])/max(e@e,1e-9),0,1);bx=wx-e[0]*t;by=wy-e[1]*t;d=np.minimum(d,bx*bx+by*by)
            c1=y>=a[1];c2=y<b[1];c3=e[0]*wy>e[1]*wx;s=np.where((c1&c2&c3)|(~c1&~c2&~c3),-s,s)
        d=s*np.sqrt(d);hh=h if not bev else np.clip(h*np.clip(-d/bev,.12,1),0,h);dz=np.abs(p[...,2])-hh
        return (np.sqrt(np.maximum(d+rd,0)**2+np.maximum(dz+rd,0)**2)+np.minimum(np.maximum(d,dz)+rd,0)-rd)*(.8 if bev else 1)
    return f
def poly(s,pts,O,R,h,rd=.004,bev=0.,k=0.,m='u'):
    P=np.array(pts);s._p(m,f_poly(P,O,R,h,rd,bev),k,[V(O)+R@V(x,y,0) for x,y in P],h,('P',*P.ravel().round(4),*np.r_[O,R.ravel(),h,rd,bev].round(4)))
def f_rev(c,ax,prof,th):
    c=V(c).astype(f32);u=nrm(ax).astype(f32);A=np.array(prof,dtype=f32);T=rs(th,len(A))
    def f(P):
        p=P-c;y=p@u;x=np.sqrt(np.maximum((p*p).sum(-1)-y*y,0));d=None
        for i in range(len(A)-1):
            a=A[i];e=A[i+1]-a;t=np.clip(((x-a[0])*e[0]+(y-a[1])*e[1])/max(e@e,1e-9),0,1);q=np.sqrt((x-a[0]-e[0]*t)**2+(y-a[1]-e[1]*t)**2)-(T[i]+(T[i+1]-T[i])*t);d=q if d is None else np.minimum(d,q)
        return d.astype(f32)
    return f
def rev(s,c,ax,prof,th,k=0.,m='u',n=0):
    P=spl([(a,b,0) for a,b in prof],n)[:,:2] if n else np.array(prof);R=np.abs(P).max()*1.45;s._p(m,f_rev(c,ax,P,th),k,[c],R,('R',*np.r_[c,ax].round(4),*P.ravel().round(4),*np.atleast_1d(th).round(4)))
def cleaver_wpn(name,c,ax,edge,mt=None):
    ax=nrm(ax);e=nrm(V(edge)-ax*np.dot(V(edge),ax));R=np.stack([e,ax,np.cross(e,ax)],1);o=[];A=lambda x,y,z=0:V(c)+R@V(x,y,z)
    b=S(.007);pt=[(-.09,.2),(-.13,.5),(-.17,.95),(-.1,1.12),(.12,1.17),(.3,1.08),(.4,.85),(.4,.6),(.33,.38),(.2,.27),(.06,.24)];poly(b,pt,c,R,.024,.004,.11)
    b.cyl(A(.16,.98,-.1),A(.16,.98,.1),.055,.005,k=.01,m='s')
    for y,s in ((.5,.03),(.68,.022),(.93,.035),(1.12,.02)): b.ell(A(.41-.12*(y>1),y,0),(s,s*1.3,.06),R,k=.008,m='s')
    b.tube([A(-.1,.25),A(-.15,.6),A(-.18,.95)],.026,10,k=.02)
    for y in (.33,.42,.51): b.ell(A(-.06,y,.024),.02,k=.004);b.ell(A(-.06,y,-.024),.02,k=.004)
    b.disp(lambda p:fbm(p,9,3,1)*.008,'cl');o.append(b.mesh(name+'_blade',mt or iron('#7f8488',.12,13.)))
    w=S(.008);w.tube([A(-.02,-.3),A(.01,-.12),A(0,.1),A(-.02,.3)],[.052,.04,.042,.05],10);w.ell(A(-.02,-.33),(.065,.06,.06),R,k=.02);o.append(w.mesh(name+'_hd',wood(2)))
    t=np.linspace(0,1,80);o.append(rope(name+'_wrap',[[A(.052*math.cos(x*50),.12+.12*x,.052*math.sin(x*50)) for x in t]],.013,ropem()));return o
def door(name,O,R,col=('#71492a','#3a2110')):
    o=[];A=lambda x,y,z:V(O)+R@V(x,y,z);w=S(.009);rg=np.random.default_rng(4);top=[.5,.63,.7,.66,.46]
    for i in range(5):
        x=(i-2)*.196;t=top[i];bt=[-.72,-.7,-.74,-.71,-.55][i];w.box(A(x,rg.uniform(-.008,.008),(t+bt)/2),(.094,.036,(t-bt)/2),R@rot('y',rg.normal()*.7),rd=.014)
    for x,z,s in ((.44,-.6,.09),(.36,-.72,.07),(-.47,.5,.05),(.08,.72,.05),(-.2,-.74,.05)): w.ell(A(x,0,z),(s,s,s*1.3),R,k=.02,m='s')
    for q in range(3): w.dent([A(-.32+q*.09,-.04,.32-q*.02),A(-.2+q*.09,-.04,.05),A(-.12+q*.09,-.04,-.14)],.013,.022)
    w.mtube('paint',[A(-.3,-.036,-.1),A(-.24,-.036,-.35),A(0,-.036,-.44),A(.24,-.036,-.35),A(.3,-.036,-.1)],.045,.012)
    for s in (1,-1): w.mtube('paint',[A(s*.15,-.036,-.4),A(s*.2,-.036,-.15),A(s*.13,-.036,.12)],[.05,.04,.012],.012);w.mtube('paint',[A(s*.12,-.036,.28)],.05,.012)
    w.disp(lambda p:fbm(((p-O)@R),(16,16,2.2),4,2)*.012,'pl');o.append(w.mesh(name+'_pl',wood(2,col[0],col[1],'#e6d8b4')))
    m=S(.0075)
    for z,L in ((.36,.49),(-.24,.5)):
        m.box(A(-.02,-.046,z),(L,.014,.05),R,rd=.008);m.ell(A(L-.02,-.046,z),(.075,.018,.085),R,k=.02)
        for x in np.linspace(-.4,.4,5): m.ell(A(x,-.064,z),(.026,.022,.026),R,k=.004)
    m.tor(A(.0,-.09,.02),R@V(0,1,.25),.085,.017);m.ell(A(0,-.05,.11),(.05,.035,.05),R,k=.01);m.disp(lambda p:fbm(p,14,3,1)*.007,'x');o.append(m.mesh(name+'_ir',iron()))
    for x,z,d in ((.27,.18,(.3,1,-.25)),(-.36,-.5,(-.1,1,-.35))):
        d=R@nrm(d);p=A(x,-.02,z);s=S(.005);s.cone(p,p-d*.55,.011,k=0);o.append(s.mesh(name+'_ar%d'%(x*10),wood(1)))
        X=np.cross(d,V(0,0,1));o.append(mkmesh(name+'_fl',[p-d*(.36+a)+(rot('z',0)@(X*math.cos(g)+np.cross(d,X)*math.sin(g)))*r for g in (0,2.1,4.2) for a,r in ((0,.008),(.06,.05),(.2,.05),(.17,.008))],[(i*4,i*4+1,i*4+2,i*4+3) for i in range(3)],cloth('#c9bfa6','#6d5c40'),smooth=False))
    return o
def cannon(name,c,d,up=(0,0,1)):
    d=nrm(d);F=frame_to(d,up);A=lambda x,y,z:V(c)+F@V(x,y,z);o=[];b=S(.008)   # x=up z=forward
    rev(b,c,d,[(.0,-.32),(.1,-.31),(.15,-.24),(.155,-.05),(.125,.2),(.118,.6),(.15,.72),(.2,.8),(.205,.83)],[.03,.035,.035,.035,.03,.03,.034,.04,.03]);rev(b,c,d,[(0,-.24),(0,.15)],.12)
    for z in (-.2,.0,.24,.5,.74): b.tor(A(0,0,z),d,[.17,.175,.15,.145,.175][int(z*4+1.1)] if 0 else .16-.03*(.1<z<.6)+.02*(z>.7),.026)
    b.ell(A(.14,0,-.14),(.05,.05,.05),F,k=.03);b.cone(A(0,0,-.3),A(0,0,-.42),.05,.035,k=.03);b.ell(A(0,0,-.45),.06,k=.02);b.dent([A(.13,.03,.2),A(.12,.06,.4),A(.13,.02,.55)],.012,.012)
    b.disp(lambda p:fbm(p,10,3,1)*.008,'c');o.append(b.mesh(name+'_brl',brass()))
    w=S(.009);w.tube([A(-.17,0,.42),A(-.19,0,.1),A(-.2,0,-.3),A(-.26,0,-.62)],[.07,.085,.09,.12],14);w.box(A(-.31,0,-.66),(.17,.07,.07),F@rot('y',10),rd=.03,k=.04);w.disp(lambda p:fbm(p,8,3,1)*.01,'c');o.append(w.mesh(name+'_stk',wood(1)))
    R=[]
    for z in (.32,-.08):R.append([A(-.03+.21*math.cos(a)*(1.05 if math.cos(a)<0 else .8),.172*math.sin(a),z+.0085*a) for a in np.linspace(0,25,130)])
    o.append(rope(name+'_rp',R,.017,ropem()));o.append(tubemesh(name+'_fuse',[spl([A(.15,0,-.14),A(.24,.02,-.16),A(.27,.06,-.24)],10)],[.009],ropem()));return o,A(0,0,.86),A(.27,.06,-.24)
def bell(name,F,hs):
    b=S(.0065);ax=F.R@V(0,.12,1);c=F(0,.02,-.02);s=hs
    rev(b,c,ax,[(.31*s,.045*s),(.285*s,.075*s),(.262*s,.14*s),(.248*s,.25*s),(.215*s,.33*s),(.13*s,.385*s),(0,.4*s)],[.022,.018,.014,.013,.014,.015,.016],n=24)
    for h,r in ((.1,.278),(.135,.268),(.27,.246)): b.tor(V(c)+nrm(ax)*h*s,ax,r*s,.012)
    t=V(c)+nrm(ax)*.4*s;b.tor(t+nrm(ax)*.05*s,F.R@V(0,1,0),.055*s,.022*s,k=.03)
    b.dent([F(.12,-.24,.08),F(.09,-.245,.2),F(.14,-.2,.3)],.007,.022);b.ell(F(-.2,-.2,.2),.09,k=.04,m='d');b.ops[-1]=('d',b.ops[-1][1],.05,.03);b.ell(F(.13,-.3,.06),(.02,.05,.035),F.R,k=.006,m='s')
    b.disp(lambda p:fbm(p,7,3,1)*.012,'bl');o=[b.mesh(name+'_bell',brass())];return o
def cleaver_orc(skinm=None):
    ax=nrm(V(-.42,.2,.9));Rd=eul(-10,3,16)
    o,d=orc('cleav',dict(pel=(0,.1,.72),che=(.02,-.1,1.18),hd=(-.02,-.42,1.46),hr=eul(-7,3,-6),shL=(.48,-.14,1.36),shR=(-.46,-.02,1.44),elL=(.84,-.32,1.1),haL=(.7,-.66,.98),elR=(-.88,.02,1.56),haR=(-.8,-.22,2.02),
        knL=(.3,-.3,.42),ftL=(.36,-.36,.09),knR=(-.3,.12,.36),ftR=(-.36,.42,.12)),face='grin',tusk='L',paint='band',hands={'R':('grip',ax,(-.3,.6,-.4),.045),'L':('grip',(0,0,1),(0,1,0),.035)},look=(0,-1,-.02),skinm=skinm)
    o+=cleaver_wpn('clv',(-.8,-.22,2.02),ax,(.35,-1,.1));o+=door('door',V(.78,-.8,.86),Rd);return o
def cannon_orc(skinm=None):
    dr=nrm(V(.05,-1,.02));c=V(-.4,-.5,1.12);F_=frame_to(dr,(0,0,1));A=lambda x,y,z:c+F_@V(x,y,z);hL=A(-.19,0,.36);hR=A(-.24,0,-.42)
    o,d=orc('cann',dict(pel=(.02,.2,.7),che=(.04,.08,1.18),hd=(.06,-.2,1.5),hr=eul(-2,4,-4),shL=(.5,-.02,1.36),shR=(-.42,.1,1.38),elL=(.52,-.52,.92),haL=hL,elR=(-.8,.34,1.05),haR=hR,
        knL=(.36,-.22,.4),ftL=(.42,-.3,.08),knR=(-.36,.18,.38),ftR=(-.46,.42,.08),toR=(-.6,-1,0)),face='grim',tusk='R',paint='jaw',helm=True,hs=1.18,hands={'L':('grip',(-.0,-1,0),(.45,0,-1),.085,1),'R':('grip',(0,-1,0),(-.8,.0,-.4),.09,-1)},
        look=(0,-1,-.05),fur_tip='#5a5a55',skinm=skinm or skin('#6a5a48','#93502c','#3a3028','#d9d0b8'),belly=1.12,braids=2)
    q,mz,fu=cannon('can',c,dr);o+=q;o+=bell('cb',d['F'],1.18);return o,mz,fu
def roar_orc(skinm=None):
    o,d=orc('roar',dict(pel=(0,.02,.76),che=(0,.05,1.26),hd=(0,-.27,1.6),hr=eul(-20,-5,6),shL=(.5,.02,1.5),shR=(-.5,.02,1.5),elL=(.98,.0,1.34),haL=(1.12,-.36,1.68),elR=(-.98,.02,1.28),haR=(-1.18,-.34,1.56),
        knL=(.36,-.14,.42),ftL=(.44,.02,.08),knR=(-.36,-.14,.42),ftR=(-.44,.04,.08),toL=(.5,-1,0),toR=(-.5,-1,0)),face='roar',jaw=1.,tusk='B',paint='hand',skinm=skinm or skin('#4d5a52','#6d4630','#272b2a','#d0c6ac'),
        hands={'L':('open',(.15,-.3,1),(.25,1,.15),-1),'R':('open',(-.2,-.35,1),(-.25,1,.15),-1)},look=(0,-1,.0),fur_tip='#a08058',belly=.92,maneL=1.35);F=d['F']
    t=S(.007);t.tube(F.pts([(0,-.1,-.29),(0,-.2,-.285),(0,-.29,-.3)]),[.09,.085,.05],10,k=.02);t.dent(F.pts([(0,-.15,-.2),(0,-.28,-.24)]),.02,.02);t.ell(F(0,-.02,-.2),(.16,.06,.13),F.R);o.append(t.mesh('roar_tong',flesh()));return o
