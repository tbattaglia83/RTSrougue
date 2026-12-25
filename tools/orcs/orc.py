from mats import *
def eyeball(name,c,r,look,mat):
    u,w=np.meshgrid(np.linspace(0,np.pi,25),np.arange(32)/32*2*np.pi,indexing='ij');F=frame_to(look)
    P=np.stack([np.sin(u)*np.cos(w),np.sin(u)*np.sin(w),np.cos(u)],-1).reshape(-1,3)
    i,j=np.meshgrid(np.arange(24),np.arange(32),indexing='ij');i=i.ravel();j=j.ravel();jj=(j+1)%32
    return mkmesh(name,V(c)+(P@F.T)*r,np.stack([i*32+j,(i+1)*32+j,(i+1)*32+jj,i*32+jj],1),mat,{'r':(u/np.pi*2).clip(0,1).ravel()})
def grip(b,nl,c,a,n,rh,side=1,s=1.,wr=None):
    """fingers round a handle at c with axis a (pinky->index), n = towards back of hand"""
    c=V(c);a=nrm(a);n=nrm(V(n)-a*np.dot(V(n),a));t=np.cross(a,n)*side;fr=.05*s;R=rh+fr*.8
    at=lambda th,r,h:c+a*h+(n*math.cos(math.radians(th))+t*math.sin(math.radians(th)))*r
    b.ell(at(-8,rh+.075*s,0),(.17*s,.085*s,.13*s),np.stack([a,n,t],1),k=.05)
    for i in range(4):
        h=(i-1.5)*.088*s;q=[1.,1.08,1.05,.92][i]
        P=[at(28,R+.045*s,h*.9),at(62,R+.03*s,h),at(118,R+.012*s,h),at(178,R,h*1.02),at(232,R-.004,h*1.02)]
        b.tube(P,[fr*1.12*q,fr*1.16*q,fr*.98*q,fr*.98*q,fr*.82*q],12,k=.018)
        b.ell(at(60,R+.05*s,h),fr*.75*q,k=.03);b.dent([at(118,R+fr,h-.03),at(118,R+fr,h+.03)],.012,.008);b.mtube('warm',[at(60,R+.06*s,h)],.03,.03)
        nl.ell(at(226,R+fr*.62,h*1.02),(.03*s,.016*s,.036*s),np.stack([a,(n*math.cos(math.radians(226))+t*math.sin(math.radians(226))),np.cross(a,n*math.cos(math.radians(226))+t*math.sin(math.radians(226)))],1),k=.0)
    P=[at(-50,rh+.07*s,.03*s),at(-75,R+.05*s,.13*s),at(-125,R+.02*s,.165*s),at(-180,R+.005,.15*s)]
    b.tube(P,[.065*s,.062*s,.055*s,.045*s],12,k=.03)
    if wr is not None: b.cone(wr,at(-15,rh+.1*s,0),.125*s,.12*s,k=.08)
def openhand(b,nl,c,f,n,side=1,s=1.,spread=.5,curl=.8):
    c=V(c);f=nrm(f);n=nrm(V(n)-f*np.dot(V(n),f));t=np.cross(f,n)*side
    b.ell(c,(.15*s,.13*s,.08*s),np.stack([t,f,n],1),k=.05)
    for i in range(4):
        u=(i-1.5)/1.5;d=nrm(f+t*u*spread);p=c+f*.1*s+t*u*.115*s;q=[.9,1.05,1.05,.95][i];L=.115*s*q
        d2=nrm(d-n*curl*.6);d3=nrm(d-n*curl*1.9);p1=p+nrm(d+n*.25)*L;p2=p1+d2*L*.85;p3=p2+d3*L*.8
        b.tube([p,p1,p2,p3],[.058*s,.06*s,.052*s,.042*s],12,k=.025);b.ell(p1+n*.02*s,.05*s,k=.02);b.mtube('warm',[p1+n*.03],.03,.03)
        nl.cone(p3+n*.022*s,p3+d3*.075*s+n*.01,.027*s,.008,k=0)
    p=c-t*.1*s-f*.04*s;d=nrm(-t*1.+f*.55);p1=p+d*.12*s;p2=p1+nrm(d-n*.5+f*.3)*.1*s;b.tube([p,p1,p2],[.065*s,.06*s,.045*s],10,k=.035);nl.cone(p2+n*.02*s,p2+nrm(d-n*.9+f*.5)*.075*s,.027*s,.008,k=0)
def head(b,bn,mt,cap,F,face='grim',tusk='L',ears=True,jaw=0.,paint='band'):
    """F: head frame (forward -y). returns eye list"""
    E=lambda c,r,R=None,k=.05,m='u':b.ell(F(*c),V(r)*F.s,F.R if R is None else F.R@R,k=k*F.s,m=m)
    T=lambda P,r,k=.02,m='u',n=14:b.tube(F.pts(P),np.atleast_1d(np.array(r,dtype=float))*F.s,n,k=k*F.s,m=m)
    D=lambda P,w,a:b.dent(F.pts(P),w*F.s,a*F.s)
    M=lambda nm,P,r,w=.02:b.mtube(nm,F.pts(P),np.atleast_1d(np.array(r,dtype=float))*F.s,w*F.s)
    j=jaw
    E((0,.07,.07),(.215,.26,.19));E((0,.2,-.04),(.22,.2,.2));E((0,-.08,.06),(.19,.17,.12))
    E((0,-.12,-.09),(.2,.17,.13));E((0,-.19,-.1),(.135,.12,.085),k=.06)
    # jaw (hinged by dropping)
    jd=lambda x,y,z:(x,y+j*.05,z-j*.13)
    E(jd(0,-.1,-.22),(.225,.19,.095),k=.06);E(jd(0,-.23,-.235),(.13,.09,.075),k=.05)
    for s in (1,-1):
        E((s*.2,.02,-.14-j*.05),(.075,.13,.14),k=.07);E((s*.175,-.15,-.02),(.075,.085,.055),k=.045);E(jd(s*.17,-.13,-.25),(.07,.08,.06),k=.05)
        T([(s*.215,-.08,.075),(s*.15,-.215,.085),(s*.07,-.262,.055),(0,-.262,.035)],[.045,.062,.062,.05],k=.04)
        E((s*.105,-.262,-.002),(.066,.05,.046),k=.03,m='s')
        T([(s*.045,-.262,-.012),(s*.1,-.268,.036),(s*.165,-.222,.012)],[.02,.026,.02],k=.012)
        T([(s*.05,-.258,-.02),(s*.105,-.258,-.046),(s*.165,-.215,-.008)],[.018,.022,.016],k=.012)
        E((s*.055,-.285,-.075),(.047,.05,.04),k=.03);E((s*.034,-.335,-.088),(.019,.03,.017),k=.012,m='s')
        D([(s*.075,-.27,-.06),(s*.135,-.25,-.1),(s*.17,-.2,-.17)],.018,.02);D([(s*.12,-.25,-.05),(s*.18,-.2,-.07),(s*.22,-.12,-.09)],.014,.012)
        D([(s*.18,-.19,.02),(s*.23,-.12,.04)],.009,.01);D([(s*.18,-.19,0),(s*.235,-.12,-.0)],.009,.01)
        D([(s*.03,-.28,.09),(s*.02,-.29,.0)],.012,.014);D([(s*.05,-.29,-.03),(0,-.3,-.018)],.009,.012)
        if ears:
            e=[(s*.2,.03,.02),(s*.29,.05,.055),(s*.4,.09,.03),(s*.5,.14,-.06)];T(e,[.055,.07,.055,.018],k=.03)
            E((s*.34,.02,.03),(.12,.035,.045),rot('z',s*18)@rot('y',s*12),k=.02,m='s');M('warm',e[1:],[.06,.07,.05],.05)
            b.ell(F(s*.42,.09,-.025),.028*F.s,k=.01,m='s')
            if s>0: mt.tor(F(s*.33,.06,-.045),F.R@V(1,.2,.4),.045*F.s,.011*F.s);mt.tor(F(s*.39,.075,-.05),F.R@V(1,-.3,.2),.035*F.s,.009*F.s)
    T([(0,-.25,.05),(0,-.29,-.03),(0,-.315,-.065)],[.032,.036,.05],k=.03);M('warm',[(-.05,-.3,-.07),(.05,-.3,-.07)],.05,.03)
    for z in (.11,.145,.18):D([(-.14,-.17,z+.015),(-.05,-.225,z-.01),(0,-.225,z-.018),(.05,-.225,z-.01),(.14,-.17,z+.015)],.011,.012)
    # mouth
    tusks=[]
    if face=='roar':
        E((0,-.27,-.18-j*.05),(.135,.16,.075+j*.06),k=.03,m='s');E((0,-.12,-.175-j*.06),(.12,.14,.06+j*.045),k=.02,m='s')
        up=-.125;lo=-.225-j*.12
        T([(-.15,-.2,up-.05),(-.1,-.268,up-.005),(0,-.3,up+.012),(.1,-.268,up-.005),(.15,-.2,up-.05)],[.022,.028,.03,.028,.022],k=.02)
        T([(-.15,-.19,up-.07),(-.11,-.26,lo+.005),(0,-.315,lo-.01),(.11,-.26,lo+.005),(.15,-.19,up-.07)],[.024,.032,.034,.032,.024],k=.02)
        M('warm',[(-.12,-.25,lo),(0,-.31,lo),(.12,-.25,lo)],.04,.02)
        for i,x in enumerate(np.linspace(-.095,.095,7)):
            y=-.285+abs(x)*.55;bn.cone(F(x,y+.02,up),F(x*1.02,y,up-.045-.012*(i%2)),.018*F.s,.007*F.s,k=0)
            if abs(x)<.07: bn.cone(F(x,y+.01,lo+.0),F(x,y,lo+.05+.01*((i+1)%2)),.019*F.s,.009*F.s,k=0)
        ty=lo
    else:
        up=-.165;g=.012 if face=='grin' else 0
        smile=.03 if face=='grin' else -.018
        L=[(-.165,-.17,up+smile),(-.1,-.27,up),(0,-.305,up-.004),(.1,-.27,up),(.165,-.17,up+smile)]
        T([V(p)*V(1.02,1.06,1) for p in L],[.012,.017+g,.017+g,.017+g,.012],k=.016,m='s')
        T([V(p)+V(0,.004,-.034-g) for p in L],[.02,.03,.032,.03,.02],k=.022);T([V(p)+V(0,.004,.026+g) for p in L],[.015,.024,.026,.024,.015],k=.02)
        M('warm',[V(p)+V(0,0,-.034) for p in L],.026,.02);ty=up-.02
        if face=='grin':
            for x in np.linspace(-.1,.1,8):bn.box(F(x,-.29+abs(x)*.45,up),V(.0125,.012,.026)*F.s,F.R@rot('z',x*300*.6),rd=.006,k=0)
    for s in (1,-1):
        x=s*.105;base=(x,-.245,ty-.02);br=(tusk=='L')==(s>0) or tusk=='B'
        base=(s*.125,-.235,ty-.02);x=s*.125;P=[base,(x*1.25,-.29,ty+.035),(x*1.52,-.295,ty+.095),(x*1.62,-.26,ty+.165)]
        if br:
            bn.tube(F.pts(P[:3]),V(.04,.037,.031)*F.s,10,k=0);cap.cone(F(*(V(P[1])*.35+V(P[2])*.65)),F(*(V(P[2])+V(0,0,.028))),.041*F.s,.034*F.s,k=.006)
            cap.tor(F(*(V(P[1])*.4+V(P[2])*.6)),F.R@V(0,0,1),.036*F.s,.011*F.s)
        else: bn.tube(F.pts(P),V(.04,.036,.026,.008)*F.s,14,k=0)
        E((x,-.255,ty-.03),(.05,.045,.035),k=.03)
    if paint=='band': M('paint',[(-.25,-.08,.03),(-.12,-.26,.02),(0,-.29,.02),(.12,-.26,.02),(.25,-.08,.03)],.055,.02);M('red',[(0,-.3,-.2),(0,-.3,-.34)],.03,.012)
    if paint=='hand':
        for s,x in ((1,.06),(1,.12),(1,.18)): M('red',[(x,-.2,.17),(x+.005,-.28,0),(x*1.05,-.22,-.17)],.018,.008)
        M('paint',[(-.18,-.14,-.12),(-.1,-.27,-.08)],.02,.01);M('paint',[(-.2,-.12,-.06),(-.12,-.26,-.03)],.02,.01)
    if paint=='jaw': M('paint',[(-.23,-.1,-.24),(0,-.26,-.28),(.23,-.1,-.24)],.09,.02);M('red',[(-.2,-.12,.1),(0,-.25,.08),(.2,-.12,.1)],.03,.015)
    return [F(s*.105,-.224,-.003) for s in (1,-1)]
def braid(P,r,n=260,seed=0):
    P=spl(P,40);T=np.gradient(P,axis=0);T/=np.linalg.norm(T,axis=1)[:,None];rg=np.random.default_rng(seed);out=[]
    u=np.cross(T,V(.2,.1,1.));u/=np.linalg.norm(u,axis=1)[:,None];w=np.cross(T,u);L=np.linalg.norm(np.diff(P,axis=0),axis=1).sum();f=L/(r*4.6);t=np.linspace(0,1,40);env=np.interp(t,[0,.85,1],[1,.7,.25])
    for i in range(n):
        k=i%3;a=t*f*2*np.pi+k*2.094;ph,q=rg.random()*6.28,math.sqrt(rg.random())*r*.55
        out.append(P+u*((np.cos(a)*r*.75+q*np.cos(ph+a*.5))*env)[:,None]+w*((np.sin(2*a)*r*.42+q*np.sin(ph+a*.5))*env)[:,None])
    return np.array(out)
def orc(name,J,face='grim',tusk='L',skinm=None,hs=1.2,paint='band',jaw=0.,hands={},fur_tip='#8a5e38',mantle=True,braids=3,look=(0,-1,0),belly=1.,vox=.0085,maneL=1.,helm=False,split=False):
    sk_=skinm or skin();b=S(vox);nl=S(.007);bn=S(.006);mt=S(.006);cap=S(.006);obs=[]
    j=dict(pel=(0,.06,.74),che=(0,-.05,1.2),hd=(0,-.40,1.46),hr=eul(-8),shL=(.47,-.02,1.4),shR=(-.47,-.02,1.4),elL=(.78,.05,1.02),elR=(-.78,.05,1.02),haL=(.7,-.35,.82),haR=(-.7,-.35,.82),
      hpL=(.2,.07,.68),hpR=(-.2,.07,.68),knL=(.3,-.1,.4),knR=(-.3,-.1,.4),ftL=(.33,.03,.08),ftR=(-.33,.03,.08),toL=(.12,-1,0),toR=(-.12,-1,0));j.update(J)
    j={k:(V(v) if k!='hr' else v) for k,v in j.items()};P,C=j['pel'],j['che'];up=nrm(C-P);X=nrm(j['shL']-j['shR']);Y=np.cross(up,X);Y=nrm(Y);Z=np.cross(X,Y);B=np.stack([X,Y,Z],1);f=-Y;F=Fr(j['hd'],j['hr'],hs)
    q=lambda x,y,z:C+B@V(x,y,z)
    b.tag=nl.tag='torso'
    b.ell(P,(.31,.27,.2),B,k=.1);b.ell((P*.55+C*.45)+f*.09*belly,V(.36,.34,.29)*V(belly,belly,1),B,k=.12);b.ell(C,(.42,.3,.34),B,k=.14)
    b.ell(q(0,.12,.24),(.36,.24,.2),B,k=.12);b.cone(q(0,.03,.24),F(0,.12,-.04),.25,.2*hs,k=.1)
    for s in (1,-1):
        b.ell(q(s*.19,-.2,.08),(.22,.13,.16),B@rot('y',s*-12),k=.05);b.ell(q(s*.32,.06,-.04),(.14,.2,.3),B,k=.1)
        b.cone(q(s*.12,.05,.33),q(s*.42,.02,.24),.15,.13,k=.08);b.dent([q(s*.05,-.33,.0),q(s*.2,-.34,-.05),q(s*.38,-.2,.02)],.022,.026)
        for z in (-.13,-.2,-.27): b.dent([q(s*.3,-.24,z),q(s*.42,-.05,z+.03)],.018,.012)
        b.dent([q(s*.03,-.28,.22),q(s*.36,-.16,.25)],.02,.016);b.ell(q(s*.21,-.335,.01),(.026,.015,.02),B,k=.012);b.mtube('warm',[q(s*.21,-.33,.01)],.03,.02)
    b.dent([q(0,-.3,.2),q(0,-.33,-.05)],.025,.03);m=(P*.5+C*.5)+f*.38*belly
    for dz in (.07,-.05,-.13): b.dent([m+X*-.3+Z*(dz+.02)-f*.12,m+Z*dz,m+X*.3+Z*(dz+.02)-f*.12],.016,.018)
    b.ell(m-Z*.02+f*.03,(.028,.05,.028),B,k=.03,m='s')
    if paint=='hand':
        for i in range(4): b.mtube('red',[q(.02+i*.055,-.33,.17-.01*i),q(.05+i*.06,-.36,-.1)],.02,.008)
    if paint=='band':
        for i in range(3): b.mtube('paint',[q(-.36,-.25,.18-i*.09),q(-.1,-.38,.1-i*.09)],.022,.01)
    for s,k in ((1,'L'),(-1,'R')):
        a,e,hnd=j['sh'+k],j['el'+k],j['ha'+k];ud=nrm(e-a);fd=nrm(hnd-e);bend=nrm(np.cross(np.cross(ud,fd)+1e-6,ud));b.tag='arm_'+k.lower()
        b.ell(a,(.2,.19,.2),k=.07);b.ell(a+V(s*.05,0,-.05),(.17,.18,.21),k=.05);b.cone(a,e,.155,.125,k=.06);b.ell(a*.48+e*.52+bend*.055,(.11,.1,.17),frame_to(ud),k=.05);b.ell(a*.5+e*.5-bend*.06,(.115,.1,.18),frame_to(ud),k=.05)
        L=np.linalg.norm(hnd-e);w=hnd-fd*.16;Rf=frame_to(fd);b.tag=nl.tag='hand_'+k.lower();b.ell(e,.125,k=.05);b.cone(e,w,.15,.115,k=.05);b.ell(e+fd*L*.36,(.19,.175,.24),Rf,k=.07);b.ell(e+fd*L*.3-bend*.06,(.12,.12,.2),Rf,k=.05)
        b.dent([a+V(s*.1,-.13,.08),a*.6+e*.4+bend*.1],.02,.018);b.dent([e+fd*.05+Rf[:,0]*.16,e+fd*L*.65+Rf[:,0]*.13],.02,.018);b.dent([e+fd*.05-Rf[:,1]*.16,e+fd*L*.6-Rf[:,1]*.15],.018,.014)
        rg=np.random.default_rng(int(abs(hnd[0])*1000)+s+5)
        for v in range(4):
            an=rg.random()*6.28;PP=[e+fd*L*t+(Rf[:,0]*math.cos(an+rg.normal()*.35)+Rf[:,1]*math.sin(an+rg.normal()*.35))*r for t,r in ((.12,.17),(.32,.195),(.52,.17),(.75,.13))];b.dent(PP,.011,-.011)
        hh=hands.get(k,('fist',))
        if hh[0]=='grip': grip(b,nl,hnd,hh[1],hh[2],hh[3],side=hh[4] if len(hh)>4 else s,s=1.1,wr=w)
        elif hh[0]=='open': openhand(b,nl,hnd,hh[1],hh[2],side=hh[3] if len(hh)>3 else s,s=1.15)
        b.mtube('dirt',[e],.05,.1)
        b.tag=nl.tag='leg_'+k.lower();h,kn,ft=j['hp'+k],j['kn'+k],j['ft'+k];to=nrm(j['to'+k]);b.cone(h,kn,.2,.14,k=.09);b.ell(h*.55+kn*.45-V(0,.0,0)+to*.05,(.17,.17,.2),k=.06);b.ell(kn+to*.03,(.125,.12,.11),k=.05)
        b.cone(kn,ft+V(0,0,.05),.13,.1,k=.05);b.ell(kn*.6+ft*.4-to*.05,(.13,.13,.15),k=.05);RT=np.stack([np.cross(V(0,0,1),-to),-to,V(0,0,1)],1)
        b.ell(ft+to*.1+V(0,0,-.01),(.125,.2,.075),RT,k=.06);b.ell(ft-to*.06,(.09,.1,.08),RT,k=.05)
        for i in range(4):
            u=(i-1.5)*.07;p=ft+to*(.25-.02*abs(i-(1.8 if s>0 else 1.2)))+RT[:,0]*u-V(0,0,.025);b.ell(p,(.042,.06,.045),RT,k=.018);nl.ell(p+to*.045+V(0,0,.022),(.026,.03,.014),RT@rot('x',15),k=0)
        b.mtube('dirt',[kn+V(0,0,-.05),ft,ft+to*.25],[.03,.15,.12],.12)
    b.tag='head'
    eyes=head(b,bn,mt,cap,F,face,tusk,ears=not helm,jaw=jaw,paint=paint)
    b.disp(lambda p:fbm(p,7,3,3)*.007+ridge(p,16,2,9)*.0028,'sk1')
    nb=bone('#6b5a40','#241509')
    if split:
        bo=b.mesh(name+'_tmp',sk_);SPL=parts(b,name,sk_)+parts(nl,name,nb,True,'nails')
    else: bo=b.mesh(name+'_body',sk_);obs+=[bo,nl.mesh(name+'_nails',nb)]
    bn.disp(lambda p:fbm(p,22,3,1)*.003,'t');obs+=[bn.mesh(name+'_teeth',bone()),cap.mesh(name+'_cap',brass())]
    if not helm and mt.ops: obs.append(mt.mesh(name+'_rings',brass()))
    for i,e in enumerate(eyes): obs.append(eyeball(f'{name}_eye{i}',e,.052*hs,F.R@nrm(V(look)+V((-.12 if i==0 else .12),0,0)),eye()))
    # fur mantle
    fm=fur(tip=fur_tip);dn=V(0,0,-1.)
    if mantle:
        def wh(p):
            l=(p-C)@B;r=np.sqrt((l[:,0]/1.)**2+(l[:,1]*1.1)**2);hd=np.linalg.norm(p-F(0,-.02,0),axis=1);return ((l[:,2]>.2)&(np.abs(l[:,0])<.62)&(l[:,1]>-.2-.0)&(hd>.31*hs)&((l[:,2]>.27)|(l[:,1]>.0)))*1.
        r,n=scatter(bo,9000,1,wh);out=nrm(V(0,.2,0));ra=r-C;ra[:,2]=0;d=n*.55+ra*1.3+dn*.35;obs.append(hair(name+'_mantle',r-n*.01,d,np.random.default_rng(2).uniform(.13,.27,len(r)),.0036,fm,8,(0,0,-1.1),.05,22,.75,3))
    # kilt
    kl=S(.012);up2=nrm(up*.6+V(0,0,1)*.4);Rk=frame_to(up2);kc=P+up2*.02
    kl.ell(kc,(.36*max(1,belly*.97),.36,.13),Rk,k=.06);kl.cone(kc-up2*.02,kc-up2*.2,.35,.39,k=.08);kl.op('s',f_ell(kc-up2*.38,(.36,.36,.27),Rk),.02,sig='kc%s'%np.round(kc,3));kl.disp(lambda p:fbm(p,6,3,5)*.03,'k')
    ko=kl.mesh(name+'_kilt',leather());obs.append(ko);r,n=scatter(ko,8000,4,lambda p:((p-kc)@up2<.02)*1.);d=n*.45+V(0,0,-1);obs.append(hair(name+'_kiltf',r,d,np.random.default_rng(2).uniform(.12,.24,len(r)),.004,fm,7,(0,0,-1.),.06,26,.8,5))
    t=np.linspace(0,2*np.pi,17)[:-1];s_,X_,N_=strap(name+'_belt',b,[kc+up2*.09+Rk@V(math.cos(a)*.45,math.sin(a)*.45,0) for a in t],.11,.022,leather('#4a2a16','#1d0f07'),off=.02);obs.append(s_)
    bk=S(.006);i=np.argmax(X_@f);c=X_[i]+N_[i]*.02;Rb=np.stack([X,-N_[i],np.cross(X,-N_[i])],1);bk.ell(c,(.12,.035,.1),Rb,k=0);bk.ell(c+N_[i]*.035,(.075,.03,.06),Rb,k=0,m='s')
    for a in range(8): bk.ell(c+Rb@V(math.cos(a*.785)*.095,-.022,math.sin(a*.785)*.077),.013,k=.004)
    bk.ell(c+N_[i]*.02,(.036,.03,.036),Rb,k=.01);bk.disp(lambda p:fbm(p,30,3,1)*.004,'b');obs.append(bk.mesh(name+'_buckle',brass()))
    for sg,kk in ((1,11),(-1,12)): 
        c0=X_[i]*1.-up2*.05
        obs.append(flap(name+'_fl%d'%sg,[c0+f*(.05 if sg>0 else -.62*belly)+X*x+up2*0 for x in np.linspace(-.17,.17,6)],-up2,.42,cloth('#6d2417','#2c0d08'),30,30,.03,2,.15,.014,kk+hash(name[-1])%5,out=f*sg,curl=.03))
    # baldric + forearm wraps
    s_,X2,N2=strap(name+'_bald',b,[q(.33,-.25,.3),q(.1,-.4,.05),q(-.18,-.42,-.2),q(-.4,-.15,-.36),q(-.3,.25,-.25),q(.05,.4,.05),q(.35,.25,.35)],.1,.02,leather(),off=.006);obs.append(s_)
    rv=S(.006)
    for i in range(0,len(X2),9): rv.ell(X2[i]+N2[i]*.02,.017,k=0)
    obs.append(rv.mesh(name+'_riv',iron()));R=[]
    for k in 'LR':
        e,hnd=j['el'+k],j['ha'+k];fd=nrm(hnd-e);Rf=frame_to(fd);L=np.linalg.norm(hnd-e);tt=np.linspace(0,1,64);pp=np.array([e+fd*L*(.52+.2*x)+Rf@V(math.cos(x*31)*.21,math.sin(x*31)*.21,0) for x in tt]);R.append(proj(b,pp,.012)[0])
        kn,ft=j['kn'+k],j['ft'+k];pp=np.array([kn*(1-(.3+.55*x))+ft*(.3+.55*x)+V(math.cos(x*28)*.2,math.sin(x*28)*.2,0) for x in tt]);R.append(proj(b,pp,.012)[0])
    if split: SPL+=[rope(f'{name}.{t}.rope',[p],.017,ropem()) for t,p in zip(('hand_l','leg_l','hand_r','leg_r'),R)]
    else: obs.append(rope(name+'_ropes',R,.017,ropem()))
    # mane & braids
    hm=fur('#120c08','#5c2413','#2a1a12')
    if not helm:
        rg=np.random.default_rng(8);n=3400;t=rg.random(n);yy=-.12+t*.5;zz=.262-1.5*(t-.35)**2*(t>.35);xx=rg.normal(size=n)*(.045+.045*t);r=np.stack([xx,yy,zz-xx**2*2],1);r=np.array([F(*p) for p in r]);r,n_=proj(b,r,-.004)
        d=n_*1.05+(F.R@V(0,.6,0))+(F.R@V(1,0,0))[None]*rg.normal(size=(n,1))*.25;obs.append(hair(name+'_mane',r,d,(.24+.2*t)*maneL*rg.uniform(.75,1.1,n),.0042,hm,9,(0,.1,-1.3),.05,40,.75,9))
        BP=[];BR=[]
        for i,s in enumerate((1,-1,0)[:braids]):
            a=F(s*.16,.1 if s else .27,.17 if s else .15);dn_=F.R@V(s*.12,.0,0)
            p=[a,F(s*.265,-.02,.12),F(s*.3,-.13,-.12),F(s*.27,-.19,-.42),F(s*.25,-.17,-.62)] if s else [a,F(0,.42,.02),q(0,.42,.2),q(.05,.4,-.1),q(-.02,.42,-.35)]
            BP.append(braid(p,.036,240,i));P_=spl(p,40)
            for v in (24,35): BR.append((P_[v],P_[v+1]-P_[v]))
        if BP: obs.append(curves(name+'_braids',np.concatenate(BP),.0036,hm,taper=False))
        rg_=S(.005)
        for c,d in BR: d=nrm(d);rg_.cyl(c-d*.028,c+d*.028,.046,.008,.034)
        rg_.disp(lambda p:fbm(p,40,2,1)*.003,'r')
        if BP: obs.append(rg_.mesh(name+'_brings',brass()))
    if split:
        bpy.data.objects.remove(bo);HD=('eye','teeth','cap','rings','mane','braids','brings')
        for o in obs:
            t=o.name[len(name)+1:];o.name=f"{name}.{'head' if t.startswith(HD) and not t.startswith('mantle') else 'torso'}.{t}"
        obs=SPL+obs
    return obs,dict(j=j,F=F,B=B,q=q,body=b)
