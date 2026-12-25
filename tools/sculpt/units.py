from heavy import *
import hum as _h
def split(f):
    """run a unit function with separate moving parts"""
    def g(*a,**k):
        o_=_h.SPLIT[0];_h.SPLIT[0]=True
        try: return f(*a,**k)
        finally: _h.SPLIT[0]=o_;_h.PART[0]='body'
    g.__doc__=f.__doc__;g.__name__=f.__name__;return g
P_=_h.PART
def villager(pos=(0,0,0),rt=0.,pose='rest',sc=1.,tool='pick',load=None): return split(worker)(pos,rt,pose,sc,1.6,tool,load)
def ftm(pos=(0,0,0),rt=0.,pose='rest',sc=1.,**k): return split(footman)(pos,rt,pose,sc,**k)
def boot(le,ft,to,s=1.,hgt=.2):
    RT=np.stack([np.cross(V(0,0,1),-to),-to,V(0,0,1)],1);U=lambda x,y,z:ft+RT@(V(x,y,z)*s)
    le.cone(U(0,.02,hgt/s),U(0,0,0),.125*s,.12*s,k=.05);le.tor(U(0,.02,hgt/s),RT[:,2],.125*s,.03*s,k=.01);le.ell(U(0,-.12,.0),V(.125,.24,.1)*s,RT,k=.05);le.ell(U(0,.05,0),V(.115,.12,.1)*s,RT,k=.05);le.op('s',f_box(ft-V(0,0,.17),(.5,.5,.1),RT,.01),.015,sig=('ub',tuple(ft.round(3))))
def bigbow(n,O,d,up=(0,0,1),s=1.,loaded=True):
    """huge crossbow. O = grip point, d = shooting direction. parts weapon / string / bolt"""
    d=nrm(d);u=nrm(V(up)-d*np.dot(V(up),d));x=np.cross(d,u);R=np.stack([x,d,u],1);A=lambda a,b_,c=0:V(O)+R@(V(a,b_,c)*s);o=[]
    w=S(.0085*s);Rs=np.stack([d,u,x],1);poly(w,V([(-.42,-.13),(-.36,.03),(-.12,.05),(.2,.07),(1.02,.07),(1.05,-.03),(.35,-.05),(.05,-.05),(-.14,-.09)])*s,A(0,0,.04),Rs,.05*s,.012);w.tube([A(0,.02,.0),A(0,-.03,-.16)],[.035*s,.03*s],4);w.box(A(0,.95,.05),V(.085,.12,.075)*s,R,rd=.02);w.disp(lambda p:fbm(p,8,3,1)*.008,'xb');o.append(w.mesh(n+'_wpn_st',wood(1,'#8a5630','#42240f')))
    m=S(.0085*s);B_=[A(q*x_,y,.075) for q in (1,) for x_,y in ((-.98,.52),(-.86,.66),(-.5,.88),(0,1.0),(.5,.88),(.86,.66),(.98,.52))];m.tube(B_,V(.034,.062,.088,.1,.088,.062,.034)*s,36);m.tor(A(0,1.2,.0),R[:,2],.12*s,.024*s,sq=1.3);m.disp(lambda p:fbm(p,8,3,2)*.006,'xm');o.append(m.mesh(n+'_wpn_bow',_h.blade()))
    g=S(.007*s);[g.cyl(A(q*.17,.955,.075)-R@V(.02,0,0)*s,A(q*.17,.955,.075)+R@V(.02,0,0)*s,.085*s,.01) for q in (1,-1)];[g.ell(A(q*.97,.53,.075),.05*s,k=0) for q in (1,-1)];g.box(A(0,.12,.115),V(.05,.07,.03)*s,R,rd=.01);o.append(g.mesh(n+'_wpn_br',hbrass()))
    o.append(rope(n+'_string',[np.array([A(-.97,.53,.09),A(0,.17,.13)]),np.array([A(0,.17,.13),A(.97,.53,.09)])] if loaded else [np.array([A(-.97,.53,.09),A(.97,.53,.09)])],.014*s,ropem()));o[-1]['part']='string'
    if loaded: o+=bolt(n+'_bolt',A(0,.18,.145),d,u,s*1.05)
    for q in o:
        if 'part' not in q: q['part']='weapon'
    return o
def bolt(n,a,d,u,s=1.,L=1.12):
    x=np.cross(d,u);w=S(.0065*s);w.cone(a,a+d*L*s,.026*s,k=0);o=[w.mesh(n+'_w',wood(1,'#b08050','#6a4424'))];m=S(.006*s);t=a+d*L*s;m.cone(t-d*.06*s,t+d*.22*s,.075*s,.006,k=0);o.append(m.mesh(n+'_m',steel()))
    o.append(mkmesh(n+'_f',[a+d*(b_)*s+(x*math.cos(g)+u*math.sin(g))*r*s for g in (1.57,3.67,5.76) for b_,r in ((.02,.02),(.06,.1),(.3,.1),(.36,.02))],[(i*4,i*4+1,i*4+2,i*4+3) for i in range(3)],hcloth('#f0e8d4','#c8b890'),smooth=False));md=o[-1].modifiers.new('s','SOLIDIFY');md.thickness=.014*s
    for q in o:q['part']='bolt'
    return o
def _crossbow(pos=(0,0,0),rt=0.,pose='rest',sc=1.):
    """lanky hooded crossbowman. pose 'rest' | 'aim'"""
    n='xb_'+pose;hs=1.2;aim=pose=='aim';z=.0
    J=dict(pel=(0,.05,.95),che=(0,.03,1.4),hd=(0,-.13,1.86),hr=eul(0),shL=(.29,-.02,1.56),shR=(-.29,-.02,1.56),elL=(.5,-.3,1.22),haL=(.0,-.72,1.21),elR=(-.58,.06,1.24),haR=(-.12,-.2,1.22),hpL=(.13,.04,.92),hpR=(-.13,.04,.92),knL=(.19,-.07,.5),knR=(-.19,-.07,.5),ftL=(.22,0,.09),ftR=(-.22,0,.09))
    O=V(-.06,-.17,1.3);d=nrm(V(.05,-1,.0))
    if aim: J.update(pel=(0,.14,.9),che=(0,.05,1.36),hd=(-.02,-.14,1.8),hr=eul(2,10,0),elL=(.44,-.42,1.3),haL=(-.02,-.8,1.5),elR=(-.66,-.0,1.5),haR=(-.14,-.26,1.52),knL=(.22,-.34,.52),ftL=(.24,-.42,.09),knR=(-.2,.2,.46),ftR=(-.28,.5,.1));O=V(-.1,-.23,1.6)
    else: J.update(haL=O+d*.62-V(0,0,.07),haR=O-V(.02,-.0,.1))
    j,P,C,up,X,Y,Z,B,F=skel(J,hs);f=-Y;q=lambda x,y,z_:C+B@V(x,y,z_);o=[];P_[0]='body';b=PS(.0062);tee=PS(.005);ck=PS(.0085);jk=PS(.0085);sh=PS(.0085);le=PS(.0078);tr=PS(.0085);nl=PS(.006)
    jk.ell(q(0,0,.0),(.27,.2,.3),B,k=.1);jk.cone(C-up*.1,P,.22,.2,k=.08);jk.cone(P+up*.02,P-up*.42,.21,.34,k=.05);jk.op('s',f_cone(P-up*.25,P-up*.62,.1,.36),.02,sig='jk%s'%P.round(3));jk.op('s',f_box(P-up*.5+f*.3,(.035,.3,.35),B,.01),.02,sig='jv%s'%P.round(3))
    for a in np.arange(8)*.785+.39: jk.dent([P+B@V(.26*math.cos(a),.26*math.sin(a),-.05),P+B@V(.38*math.cos(a),.38*math.sin(a),-.42)],.025,.02)
    for x in (-.09,.09): jk.dent([q(x,-.24,.2),q(x,-.24,-.35)],.008,.014)
    # mantle with zigzag hem
    ck.cone(q(0,.0,.38),q(0,.02,.08),.13,.42,k=.05);ck.ell(q(0,0,.12),(.4,.29,.17),B,k=.08);ck.op('s',lambda p_,C=C.astype(f32),B=B.astype(f32):(lambda l:(l[...,2]-(-.02+.075*np.abs(((np.arctan2(l[...,1],l[...,0])*8/3.14159)%2)-1)))*.6)((p_-C)@B),.01,sig='zz%s'%C.round(3))
    P_[0]='head';E=lambda c,r,k=.04,m='u',R=None:ck.ell(F(*c),V(r)*hs,F.R if R is None else F.R@R,k=k,m=m)
    E((0,.05,.08),(.285,.31,.3));E((0,.02,-.16),(.25,.25,.22),.08);ck.tube(F.pts([(0,.12,.28),(0,.3,.42),(0,.52,.36),(.03,.66,.1),(.05,.68,-.16)]),[.2,.15,.1,.07,.03],20,k=.08);E((0,-.24,-.02),(.18,.3,.235),.05,'s');E((0,.02,-.02),(.205,.24,.22),.02,'s');ck.tube([F(.19*math.cos(a),-.17-.05*math.sin(a),-.02+.25*math.sin(a)) for a in np.linspace(-.9,4.04,40)],.03,raw=True,k=.02);b.cone(q(0,.0,.3),F(0,.03,-.12),.1,.1,k=.05)
    for s,k in ((1,'L'),(-1,'R')):
        P_[0]='arm_'+k.lower();a,e,hd=j['sh'+k],j['el'+k],j['ha'+k];ud=nrm(e-a);fd=nrm(hd-e);w=hd-fd*.13;sh.ell(a,(.13,.13,.13),k=.05);sh.cone(a,e,.115,.095,k=.04);sh.cone(e,e+fd*.06,.1,.09,k=.04);le.cone(e+fd*.05,w,.095,.085,k=.02);[le.tor(e+fd*(.07+t),fd,.095,.018,k=.01) for t in (0,np.linalg.norm(w-e)-.08)]
        sh.dent([a*.6+e*.4+V(0,-.14,0),a*.5+e*.5+V(0,.14,0)],.015,.018)
        hx=np.cross(d,V(0,0,1))
        if k=='R': grip(b,nl,hd,nrm(V(0,-.35,1)),(-.6,.7,0),.03,side=-1,s=.98*_h.HANDS,wr=w)
        else: grip(b,nl,hd,-d,(.25,0,-1),.055,side=1,s=.98*_h.HANDS,wr=w)
        P_[0]='leg_'+k.lower();h_,kn,ft=j['hp'+k],j['kn'+k],j['ft'+k];to=nrm(j['to'+k]);tr.cone(h_,kn,.12,.095,k=.05);tr.cone(kn,ft+V(0,0,.25),.095,.09,k=.04);le.cone(kn-V(0,0,.08),ft+V(0,0,.05),.125,.1,k=.03);le.tor(kn-V(0,0,.09),nrm(ft-kn),.125,.035,k=.01);boot(le,ft,to,.92,.12)
    sh.disp(lambda p:fbm(p,8,3,7)*.01,'sh');ck.disp(lambda p:fbm(p,(6,6,9),3,7)*.012,'ck');jk.disp(lambda p:fbm(p,7,3,2)*.01,'jk');le.disp(lambda p:fbm(p,8,3,4)*.008,'lb');tr.disp(lambda p:fbm(p,8,3,2)*.012,'tr')
    o+=[ck.mesh(n+'_hood',hcloth()),jk.mesh(n+'_jerk',leather('#a06a38','#5a3518',1.8)),sh.mesh(n+'_slv',shirt()),le.mesh(n+'_boot',leather('#6a4224','#2f1a0c',2.2)),tr.mesh(n+'_trs',hcloth('#4a4e5c','#2a2c38',1.,None,.1)),nl.mesh(n+'_nail',bone('#e8c0a0','#a06a50'))]
    P_[0]='head';ey=face(b,tee,F,'gruff',1.,(0,-1,0),1.05,ears=False);finish(n,o,b,tee,ey,F,(0,-1,0),'#5a8a4a',hs,hskin('#d6a27e','#bd7a5c','#a0644a'));P=[]
    for s in (1,-1): P.append(strands(F.pts([(s*.01,-.285,-.108),(s*.08,-.29,-.13),(s*.14,-.26,-.22),(s*.15,-.26,-.33)]),[.014,.022,.014,.003],170,s+3));P.append(strands(F.pts([(s*.032,-.246,.05),(s*.09,-.246,.09),(s*.165,-.165,.075)]),[.013,.02,.006],120,s+7))
    P.append(strands(F.pts([(0,-.25,-.2),(0,-.29,-.3),(0,-.27,-.46)]),[.035,.04,.004],240,9));o.append(curves(n+'_fh',np.concatenate(P),.0042,hairm('brown')));P_[0]='body'
    t=np.linspace(0,6.283,17)[:-1];o.append(strap(n+'_belt',jk,[P_c+B@V(.45*math.cos(a),.45*math.sin(a),0) for a in t for P_c in (j['pel']+up*.03,)],.085,.022,leather('#4a2a14','#1f0f06'),off=.008)[0]);bk=S(.0055);bk.box(j['pel']+up*.03+f*.235,(.07,.03,.06),B,rd=.02);bk.box(j['pel']+up*.03+f*.26,(.042,.03,.034),B,rd=.012,m='s');o.append(bk.mesh(n+'_bk',hbrass()))
    # cape and quiver
    o.append(flap(n+'_cape',[q(x,.24+.02*abs(x),.2-.1*abs(x)) for x in np.linspace(-.3,.3,7)],(0,.16,-1),.98,hcloth(),50,50,.04,3,.07,.016,5,out=(0,1,0),curl=.06,taper=-.25))
    qv=S(.008);qa=nrm(V(-.38,.1,1));qc=q(-.1,.36,-.1);qv.cyl(qc-qa*.4,qc+qa*.34,.115,.02);qv.cyl(qc+qa*.0,qc+qa*.5,.09,.01,m='s');[qv.tor(qc+qa*z_,qa,.115,.022) for z_ in (-.36,-.05,.33)];o.append(qv.mesh(n+'_quiv',leather('#7a4826','#3a200e')))
    for i in range(4):
        a=i*1.6;c=qc+qa*.1+frame_to(qa)@V(.045*math.cos(a),.045*math.sin(a),0);w=S(.0055);w.cone(c,c+qa*(.5+.04*i),.014,k=0);o.append(w.mesh(n+'_bq%d'%i,wood(2)));Zf=frame_to(qa);c2=c+qa*(.3+.04*i);o.append(mkmesh(n+'_bf%d'%i,[c2+qa*b_+(Zf@V(math.cos(g+i),math.sin(g+i),0))*r for g in (0,2.1,4.2) for b_,r in ((0,.01),(.03,.075),(.17,.075),(.2,.01))],[(k*4,k*4+1,k*4+2,k*4+3) for k in range(3)],hcloth('#3a7cf0',BLUE),smooth=False))
    o=flat(o)+bigbow(n,O,d,s=1.12);tagparts(o);T=place(o,pos,rt,sc);return o,dict(tip=T(O+d*1.3),head=T(F.o),pivot=pivots(j,F,T))
crossbow=split(_crossbow)
def lamp(n,c,s=1.,col=(1,.5,.08)):
    c=V(c);m=S(.0068);m.cone(c+V(0,0,.17)*s,c+V(0,0,.32)*s,.19*s,.03*s,k=0);m.tor(c+V(0,0,.37)*s,(0,1,0),.05*s,.018*s);m.cyl(c-V(0,0,.2)*s,c-V(0,0,.15)*s,.17*s,.015);m.cyl(c+V(0,0,.14)*s,c+V(0,0,.18)*s,.17*s,.015);m.ell(c-V(0,0,.23)*s,(.05*s,.05*s,.06*s),k=.01)
    for i in range(6): a=i*1.047;m.cone(c+V(.145*math.cos(a),.145*math.sin(a),-.17)*s,c+V(.145*math.cos(a),.145*math.sin(a),.16)*s,.017*s,k=0)
    g=S(.007);g.cone(c-V(0,0,.08)*s,c+V(0,0,.07)*s,.105*s,.085*s);n_=NT(n+'gl');o=[m.mesh(n+'_lamp',hbrass()),g.mesh(n+'_glow',n_.bsdf((1,.6,.2),.3,em=col,ems=4.))];return o
def _friar(pos=(0,0,0),rt=0.,pose='rest',sc=1.):
    """round bald friar with a lantern staff. pose 'rest' | 'bless' (lantern raised)"""
    n='fr_'+pose;hs=1.34;bl=pose=='bless';J=dict(pel=(0,.05,.5),che=(0,.0,.95),hd=(0,-.2,1.42),hr=eul(0),shL=(.4,-.02,1.14),shR=(-.4,-.02,1.14),elL=(.68,-.05,.92),haL=(.7,-.38,.82),elR=(-.7,.0,.92),haR=(-.82,-.32,.98),hpL=(.2,.03,.4),hpR=(-.2,.03,.4),knL=(.22,.0,.25),knR=(-.22,.0,.25),ftL=(.23,-.1,.08),ftR=(-.23,-.1,.08))
    if bl: J.update(elR=(-.74,-.12,1.28),haR=(-.8,-.42,1.6),elL=(.76,-.12,1.16),haL=(.88,-.42,1.42),hr=eul(-10,0,0),ftL=(.25,-.28,.08))
    j,P,C,up,X,Y,Z,B,F=skel(J,hs);f=-Y;q=lambda x,y,z:C+B@V(x,y,z);o=[];P_[0]='body';b=PS(.0064);tee=PS(.005);rb=PS(.009);le=PS(.0075);nl=PS(.0055);sa=S(.008)
    rb.ell((0,.0,.78),(.54,.5,.5),k=.1);rb.ell(q(0,.02,.05),(.42,.34,.28),B,k=.12);rb.cone((0,.03,.62),(0,.03,.13),.47,.56,k=.1);rb.op('i',lambda p:-p[...,2]+.13,.03,sig='hem');rb.op('s',f_ell((0,.03,.05),(.5,.5,.16)),.02,sig='hem2')
    for a in np.arange(11)*.571+.2: rb.dent([(.5*math.cos(a),.03+.48*math.sin(a),.62),(.58*math.cos(a+.06),.03+.58*math.sin(a+.06),.12)],.04,.035)
    rb.tube([q(.27*math.cos(a),.02+.25*math.sin(a),.24+.05*math.sin(a)) for a in np.linspace(0,6.283,30)],.085,raw=True,k=.05);rb.ell(q(0,.34,.16),(.24,.15,.2),B,k=.07)
    P_[0]='head';b.cone(q(0,0,.15),F(0,.02,-.12),.22,.2,k=.05);b.ell(F(0,-.1,-.27),V(.19,.15,.085)*hs,F.R,k=.05);b.ell(F(0,.06,.12),V(.215,.24,.215)*hs,F.R,k=.05)
    for s,k in ((1,'L'),(-1,'R')):
        P_[0]='arm_'+k.lower();a,e,hd=j['sh'+k],j['el'+k],j['ha'+k];ud=nrm(e-a);fd=nrm(hd-e);w=hd-fd*.14;rb.ell(a,(.2,.2,.19),k=.07);rb.cone(a,e,.18,.17,k=.05);rb.cone(e,w+fd*.0,.16,.21,k=.05);rb.op('s',f_cone(w-fd*.04,w+fd*.14,.12,.2),.015,sig='cu%s'%w.round(3));rb.dent([a*.6+e*.4+V(0,-.18,0),a*.5+e*.5+V(0,.18,0)],.02,.022);b.cone(e+fd*.1,w,.1,.09,k=.04)
        if k=='R': grip(b,nl,hd,(0,0,1),(-1,.25,0),.034,side=-1,s=1.1*_h.HANDS,wr=w)
        else: openhand(b,nl,hd,(.15,-.6,.8) if bl else (.1,-1,.05),(.1,.8,.6) if bl else (.15,.1,1),side=-1 ,s=1.08*_h.HANDS,curl=.5);b.cone(w,hd-fd*.05,.095,.1,k=.05)
        P_[0]='leg_'+k.lower();ft=j['ft'+k];to=nrm(j['to'+k]);b.cone(j['hp'+k],ft+V(0,0,.06),.13,.1,k=.04);b.ell(ft+to*.12,(.115,.2,.08),k=.05);[b.ell(ft+to*(.3-.02*abs(i-1.5))+V((i-1.5)*.06,0,-.02),.036,k=.012) for i in range(4)];le.box(ft+to*.1-V(0,0,.065),(.13,.25,.025),rd=.02);[le.tube([ft+to*y+V(-.125,0,-.04),ft+to*y+V(0,0,.09),ft+to*y+V(.125,0,-.04)],.022,10) for y in (.05,.2)]
    rb.disp(lambda p:fbm(p,(6,6,8),3,7)*.013,'rb');le.disp(lambda p:fbm(p,8,2,4)*.004,'sd')
    o+=[rb.mesh(n+'_robe',hcloth('#8a5a34','#4e2f18',.9,None,.0)),le.mesh(n+'_sand',leather('#5a3218','#2a160a',2.))]
    P_[0]='head';ey=face(b,tee,F,'gruff',1.,(0,-1,0),1.2);finish(n,o,b,tee,ey,F,(0,-1,0),'#6a4a24',hs,hskin('#ecae8a','#d88a68','#c07252'));PS_=[]
    for a in np.linspace(-.25,3.39,24): c=(.222*math.cos(a),.05+.245*math.sin(a),.07);PS_.append(strands(F.pts([c,(c[0]*1.16,.05+(c[1]-.05)*1.16,.03),(c[0]*1.16,.05+(c[1]-.05)*1.16,-.07)]),V(.035,.045,.012)*hs,90,int(a*20)+9))
    for s in (1,-1): PS_.append(strands(F.pts([(s*.035,-.235,.165),(s*.1,-.235,.155),(s*.185,-.15,.06)]),V(.016,.03,.008)*hs,170,s+5))
    o.append(curves(n+'_fh',np.concatenate(PS_),.0055,hairm('brown')));P_[0]='body'
    # sash, stole, staff
    t=np.linspace(0,6.283,17)[:-1];o.append(strap(n+'_sash',rb,[V(.8*math.cos(a),.8*math.sin(a),.66+.03*math.sin(a)) for a in t],.17,.035,hcloth(),off=.012)[0]);kn_=V(.2,-.52,.65);sa.ell(kn_,(.09,.06,.09),k=.02);sa.disp(lambda p:fbm(p,9,2,3)*.01,'kn');o.append(sa.mesh(n+'_knot',hcloth()))
    for i,x in enumerate((.12,.28)): o.append(flap(n+'_end%d'%i,[(x+u,-.55+.05*abs(x),.63) for u in np.linspace(-.075,.075,5)],(.05,-.12,-1),.42+.08*i,hcloth(),24,30,.015,1,.06,.016,i+3,avoid=rb))
    for s in (1,): o.append(strap(n+'_stole',rb,[q(-.2,.3,.28),q(-.27,.05,.36),q(-.24,-.3,.22),q(-.1,-.5,-.02),q(.14,-.55,-.22),q(.35,-.4,-.32)],.15,.028,hcloth(dev=None),closed=False,off=.014)[0])
    hd=j['haR'];w=S(.0085);zt=2.1 if not bl else 2.62;zb=.0 if not bl else .62;w.tube([(hd[0],hd[1],zb),(hd[0]+.01,hd[1],1.),(hd[0]-.01,hd[1],zt),(hd[0],hd[1]-.08,zt+.2),(hd[0],hd[1]-.26,zt+.24),(hd[0],hd[1]-.36,zt+.12)],[.045,.04,.045,.045,.04,.03],36);w.ell((hd[0],hd[1],zb+.03),.06,k=.02);w.disp(lambda p:fbm(p,(9,9,3),3,1)*.012,'stf');o.append(w.mesh(n+'_wpn_staff',wood(2,'#8a5c34','#4a2a14')));lc=V(hd[0],hd[1]-.36,zt-.42);L=lamp(n+'_wpn',lc,1.5);o+=L
    o=flat(o);tagparts(o);T=place(o,pos,rt,sc);return o,dict(lamp=T(lc),head=T(F.o),pivot=pivots(j,F,T))
friar=split(_friar)
