from env import *
GREEN=lambda i=0:skin(*[('#3c6a22','#6f6a28','#203616'),('#4a7028','#80602a','#263c18'),('#2f5c2a','#5e6a28','#193018'),('#587630','#86662c','#2c3e1a')][i],'#e6dcc0','#8a4a2a')
RED='#a81c10'
@memo
def goldrock():
    n=NT('grock');g=n.noise(1.6,8,.65);col=n.mix(n.mr(g,.35,.68),h('#4a4038'),h('#8d7c68'));col=n.mix(n.mr(n.noise(6,6,.7),.5,.7,0,.5),col,h('#a08a6a'));geo=n.new('ShaderNodeNewGeometry');sx=n.new('ShaderNodeSeparateXYZ');n.put(sx.inputs[0],geo.outputs['Normal'])
    col=n.mix(n.ma('MULTIPLY',n.mr(sx.outputs[2],.55,.9),n.mr(n.noise(1.8,6,.7),.44,.6)),col,n.mix(n.noise(9,4),h('#35581c'),h('#7d8c34')));col=n.mix(n.mr(n.attr('cav'),.4,.95,.9,0),col,h('#1a120c'));col=n.mix(n.mr(geo.outputs['Pointiness'],.52,.6,0,.6),col,h('#c9b896'))
    v=n.noise(1.15,5,.62,dist=1.2);k=n.ma('MULTIPLY',n.mr(n.ma('ABSOLUTE',n.ma('SUBTRACT',v,.5)),.022,.010),n.mr(n.noise(2.2,3),.42,.55));k=n.ma('MULTIPLY',k,n.mr(sx.outputs[2],.8,.4))
    col=n.mix(k,col,h('#ffb52e'));return n.bsdf(col,n.ma('SUBTRACT',.8,n.ma('MULTIPLY',k,.52)),n.bump(n.ma('ADD',n.ma('ADD',n.noise(7,8,.7),n.ma('MULTIPLY',n.noise(38,5,.7),.35)),n.ma('MULTIPLY',k,.5)),.7,.05),metal=k,em=(1,.5,.08),ems=0.)
@memo
def goldm():
    n=NT('goldn');g=n.noise(7,6,.65);return n.bsdf(n.mix(n.mr(g,.35,.65),h('#e08a18'),h('#ffd257')),n.mr(g,.3,.7,.18,.4),n.bump(n.ma('ADD',g,n.noise(30,4)),.6,.03),metal=1.)
def nuggets(name,pts,sz,seed=0,v=.014):
    b=S(v);rg=np.random.default_rng(seed)
    for p in pts:
        R=eul(*rg.uniform(0,180,3));s=sz*rg.uniform(.6,1.25);b.box(p,V(1,.8,.65)*s*rg.uniform(.7,1.,3),R,rd=s*.22,k=.01)
        for d in range(2): b.box(V(p)+R@(rg.normal(size=3)*s*.5),V(.6,.6,.6)*s*rg.uniform(.6,1,3),eul(*rg.uniform(0,180,3)),rd=s*.12,k=.01)
    b.disp(lambda p:ridge(p,9,3,seed)*.01,'n');return b.mesh(name,goldm())
def mine():
    o=[];b=S(.03);rg=np.random.default_rng(3)
    for c,r in (((0,1.2,.6),(2.3,1.6,1.6)),((-1.5,.9,.4),(1.3,1.2,1.2)),((1.6,1.,.5),(1.35,1.2,1.35)),((.3,1.5,1.7),(1.35,1.1,1.25)),((-.5,1.7,2.1),(.8,.8,1.1))): b.ell(c,r,k=.35)
    for i in range(16): b.box(V(rg.uniform(-2.2,2.4),rg.uniform(.1,1.7),rg.uniform(.2,2.2)),rg.uniform(.35,.7,3),eul(*rg.uniform(0,90,3)),rd=.05,k=.12)
    b.disp(lambda p:ridge(p+fbm(p,.7,2,5)[...,None]*.4,(.7,.7,1.3),5,4)*.22+fbm(p,2.6,5,3)*.06,'m')
    b.box((0,-.3,.75),(.72,1.9,.95),rd=.5,k=.12,m='s');b.ell((0,1.1,.7),(1.1,1.1,1.1),k=.15,m='s');o.append(b.mesh('minerock',goldrock(),(.1,.4)))
    w=S(.016)
    for y,s in ((-.95,1.),(-.2,.95),(.6,.9)):
        for q in (1,-1): w.tube([(q*.86*s,y,-.15),(q*.8*s,y+.02,.8),(q*.7*s,y,1.62*s)],[.15,.135,.125],10);w.tube([(q*.78*s,y-.02,1.05),(q*.35*s,y-.02,1.62*s)],.07,5)
        w.tube([(-1.12*s,y,1.7*s),(0,y,1.78*s),(1.12*s,y,1.68*s)],[.14,.15,.14],10)
    for x in np.linspace(-.8,.8,7): w.box((x,-.35,1.9),(.1,.75,.035),rot('z',rg.normal()*2),rd=.015)
    for i in range(8): w.box((rg.normal()*.03,-2.75+i*.42,.03),(.52,.075,.05),rot('z',rg.normal()*4),rd=.02)
    for z in (.32,.5,.68):
        for s in (1,-1): w.box((.0+s*.4,-1.75,z+.05),(.035,.52,.085),rot('y',s*10),rd=.015);w.box((0,-1.75+s*.5,z+.05),(.4,.035,.085),rot('x',-s*8),rd=.015)
    w.box((0,-1.75,.26),(.38,.5,.04),rd=.01)
    for x,y in ((1.35,-.9),(1.72,-.75)): rev(w,(x,y,-.02),(0,0,1),[(0,.05),(.2,.05),(.25,.3),(.2,.56),(0,.54)],.03,n=14)
    w.disp(lambda p:fbm(p,(5,5,2.5),5,3)*.028+ridge(p,(9,9,2),2,3)*.006,'w');o.append(w.mesh('minewood',wood(2,'#8a6036','#432a14')));ir=S(.012)
    for s in (1,-1): ir.box((s*.36,-1.3,.095),(.028,1.75,.03),rd=.01)
    for s in (1,-1):
        for y in (-2.0,-1.5): ir.cyl((s*.3,y,.2),(s*.42,y,.2),.14,.02);ir.ell((s*.43,y,.2),.045,k=.01)
        for y in (-2.2,-1.3): ir.box((s*.47,y,.52),(.03,.04,.27),rot('y',s*10),rd=.01)
    for x,y in ((1.35,-.9),(1.72,-.75)): [ir.tor((x,y,z),(0,0,1),.255,.018,sq=2.2) for z in (.14,.44)]
    for y,s in ((-.95,1.),):
        for q in (1,-1): ir.box((q*.76,-.98,1.68),(.13,.14,.05),rd=.015,k=.01);ir.ell((q*.76,-1.13,1.68),.035)
    lp=[]
    for q in (1,-1): c=V(q*1.02,-1.12,1.2);lp.append(c);ir.tube([c+V(0,0,.42),c+V(0,0,.2)],.012,3);ir.tor(c+V(0,0,.15),(0,0,1),.07,.02);ir.tor(c-V(0,0,.12),(0,0,1),.085,.022);[ir.tube([c+V(math.cos(a)*.08,math.sin(a)*.08,-.12),c+V(math.cos(a)*.07,math.sin(a)*.07,.15)],.009,3) for a in (0,1.57,3.14,4.71)]
    ir.disp(lambda p:fbm(p,12,3,2)*.006,'i');o.append(ir.mesh('mineiron',iron()));g=S(.012);[g.ell(c,(.055,.055,.1)) for c in lp];o.append(g.mesh('lamp',emit((1,.45,.1),7)))
    o.append(nuggets('cartore',[(rg.uniform(-.27,.27),-1.75+rg.uniform(-.38,.38),.82+rg.random()*.14) for _ in range(34)],.1,1));P=[]
    for c in ((-1.5,-.75,.1),(1.9,-.35,.2),(-1.15,-.2,1.75),(1.15,.0,1.9),(.2,.6,2.95),(-2.5,.3,.5),(2.6,.5,.7)):
        q=rg.normal(size=(7,3))*V(.24,.16,.14)+V(c);P+=[tuple(x) for x in proj(b,q,-.02)[0]]
    o.append(nuggets('nugg',P,.15,2));P=[(rg.normal()*.9,-1.3-abs(rg.normal())*.8,.03) for _ in range(26)];o.append(nuggets('nugs',P,.05,3,.009));return o,lp
def sack(o,c,r):
    b=S(.014);c=V(c);b.ell(c,(r,r*.9,r*1.05),k=.1);b.ell(c-V(0,0,r*.45),(r*1.08,r*.95,r*.65),k=.15);b.cone(c+V(0,-.02,r*.8),c+V(.0,-.06,r*1.35),r*.42,r*.26,k=.12);b.cone(c+V(0,-.06,r*1.35),c+V(0,-.1,r*1.75),r*.24,r*.42,k=.05);b.ell(c+V(0,-.12,r*1.9),r*.36,k=.04,m='s')
    for a in np.arange(9)*.698: u=V(math.cos(a),math.sin(a),0);b.dent([c+u*r*.35+V(0,0,r*1.3),c+u*r*.75+V(0,0,r*.75),c+u*r+V(0,0,.0)],.03,.03)
    b.disp(lambda p:fbm(p,5,4,2)*.02,'s');o.append(b.mesh('sack',cloth('#a8875a','#5a4226',1.)));o.append(rope('sackr',[[c+V(r*.3*math.cos(a),-.06+r*.3*math.sin(a),r*1.35+.008*a) for a in np.linspace(0,18,70)]],.02,ropem()));return b
def labourer():
    hL=V(.42,-.3,1.52);ax=nrm(V(.0,-.75,.66));hR=V(-.72,-.42,.92)
    o,d=orc('labo',dict(pel=(0,.12,.72),che=(.02,-.1,1.12),hd=(-.06,-.46,1.36),hr=eul(-10,-6,-10),shL=(.44,-.08,1.3),shR=(-.44,-.1,1.26),elL=(.76,-.34,1.18),haL=hL,elR=(-.76,.06,.98),haR=hR,knL=(.3,-.24,.42),ftL=(.34,-.3,.08),knR=(-.28,.14,.38),ftR=(-.32,.42,.12)),
        face='grin',tusk='B',paint='none',mantle=False,braids=1,maneL=.75,belly=1.15,skinm=GREEN(3),hands={'L':('grip',(0,-.5,.8),(.6,-.6,.2),.05),'R':('grip',ax,(-1,.2,.1),.04)},hs=1.24,fur_tip='#a07a48',look=(.1,-1,.0))
    c=V(.42,.38,1.45);sack(o,c,.44);o.append(nuggets('sackn',[c+V(x,-.12+y,.86) for x,y in ((0,0),(.1,.04),(-.09,.05),(.03,-.09),(0,.1))],.075,4,.01));s=S(.012);s.tube([c+V(0,-.06,.6),c+V(0,-.35,.42),hL,hL+V(0,-.05,-.2)],[.07,.055,.05,.06],10);s.disp(lambda p:fbm(p,9,3,1)*.012,'q');o.append(s.mesh('sackt',cloth('#a8875a','#5a4226',1.)))
    w=S(.009);w.tube([hR-ax*.55,hR,hR+ax*.75],[.042,.038,.045],10);w.disp(lambda p:fbm(p,(9,9,9),3,2)*.01,'w');o.append(w.mesh('pickh',wood(1)));t=hR+ax*.72;y=np.cross(ax,V(1,0,0));m=S(.008);m.tube([t+y*.52-ax*.2,t+y*.28-ax*.03,t,t-y*.28-ax*.03,t-y*.5-ax*.2],[.008,.045,.062,.05,.012],20);m.box(t,(.055,.075,.09),frame_to(ax),rd=.015,k=.02);m.disp(lambda p:fbm(p,10,3,2)*.008,'p');o.append(m.mesh('pick',iron('#7f8488',.3)));return o
def spikes(w,P,L,seed=0):
    rg=np.random.default_rng(seed)
    for a,d in P: d=nrm(V(d)+rg.normal(size=3)*.08);l=L*rg.uniform(.8,1.15);a=V(a);w.cone(a,a+d*l*.72,.1,.085,k=.01);w.cone(a+d*l*.7,a+d*l,.088,.006,k=.005)
def hall():
    """great hall, front -Y, about 6 wide, 7.5 tall. returns objects and light spots"""
    K=1.28;o=hut(('#6e1a10','#8f2a14','#54160e','#9a5a2c','#a8331a'),(RED,RED));group(o,(0,-.6,.12),None,K);rg=np.random.default_rng(8);T=V(0,2.35,0)
    st=S(.034)   # stone drum + chimney
    for lay in range(7):
        n=13;R=1.72-.03*lay
        for i in range(n): a=(i+.5*(lay%2))/n*6.283+rg.normal()*.04;st.ell(T+V(math.cos(a)*R,math.sin(a)*R,.2+lay*.4),(.42,.3,.25)*rg.uniform(.85,1.12,3),rot('z',math.degrees(a)+90)@rot('y',rg.normal()*8),k=.05)
    st.cyl(T,T+V(0,0,2.9),1.6,.05,k=.05);C=V(2.35,1.2,0)
    for lay in range(13):
        R=.68-.022*lay
        for i in range(7): a=(i+.5*(lay%2))/7*6.283+rg.normal()*.09;st.ell(C+V(math.cos(a)*R,math.sin(a)*R,.15+lay*.36+rg.normal()*.05),(.27,.27,.19)*rg.uniform(.75,1.3,3),rot('z',math.degrees(a)+90)@rot('y',rg.normal()*16),k=.015)
    st.cyl(C,C+V(0,0,4.5),.55,.05,k=.05);st.cyl(C+V(0,0,3.4),C+V(0,0,6),.36,.03,k=.05,m='s');st.disp(lambda p:fbm(p,3.5,5,3)*.05,'st');o.append(st.mesh('stones',rock('#7d7468','#3a342e',.5),(.08,.3)))
    w=S(.024)
    for i in range(22): a=i/22*6.283;u=V(math.cos(a),math.sin(a),0);t=rg.uniform(4.55,4.95);p=T+u*1.62;q=T+u*1.86;w.cone(p+V(0,0,2.55),q+V(0,0,t-.3),.235,.21,k=.01);w.cone(q+V(0,0,t-.32),q+u*.03+V(0,0,t+.12),.21,.015,k=.01)
    for i in range(14): a=i/14*6.283;u=V(math.cos(a),math.sin(a),0);w.tube([T+u*1.5+V(0,0,2.1),T+u*2.25+V(0,0,2.78)],[.09,.08],4)
    for i in range(30): a=i/30*6.283;u=V(math.cos(a),math.sin(a),0);w.box(T+u*2.0+V(0,0,2.85),(.34,.195,.05),rot('z',math.degrees(a)+rg.normal()*2),rd=.02)
    for a in (-1.57,-.55,-2.6): u=V(math.cos(a),math.sin(a),0);w.box(T+u*1.85+V(0,0,3.75),(.4,.17,.32),rot('z',math.degrees(a)),rd=.03,k=.02,m='s')
    P=[]
    for s in (1,-1):
        for y in np.linspace(-1.8,1.4,6): P.append((V(s*2.62,y,-.1),(s*.95,-.1,.95)))
        for x in (3.0,3.5): P.append((V(s*x,-2.75,-.15),(s*.35,-1,.75)))
    spikes(w,P,1.35,2);w.tube([T+V(0,0,6.6),T+V(.03,0,8.0)],[.07,.045],8);w.disp(lambda p:fbm(p,(5,5,1.6),4,3)*.032+ridge(p,(9,9,1.5),2,1)*.008,'w');o.append(w.mesh('hallwood',wood(2,'#7d5330','#3b2411')))
    # conical hide roof
    nu,nv=260,70;U=np.linspace(0,2*np.pi,nu);v=np.linspace(0,1,nv);A,B=np.meshgrid(U,v,indexing='ij');sg=np.abs(np.sin(A*4))**.7;R=(2.42*(1-B)**1.18+.1)*(1-.09*(1-sg)*0-.1*sg*np.sin(B*3.14+.35));Z=4.62+B*2.25-.28*(1-B)**6*sg;P_=np.stack([T[0]+R*np.cos(A),T[1]+R*np.sin(A),Z],-1);nz=ridge(np.stack([np.cos(A)*2.4,np.sin(A)*2.4,B*1.2],-1),1.3,3,3)*.05+fbm(P_,2.5,4,2)*.05;P_[...,0]+=nz*np.cos(A);P_[...,1]+=nz*np.sin(A);P_[...,2]-=np.where(B<.05,(.05-B)*7*np.maximum(0,fbm(np.stack([np.cos(A)*3,np.sin(A)*3,A*0],-1),1.7,3)+.2),0)
    pat=(np.sin((np.floor(A*4/np.pi)*3.1+np.floor(B*2.6+np.floor(A*4/np.pi)*.37)*1.7)*12.9)*43758.5)%1;seam=np.minimum(np.abs((B*2.6+np.floor(A*4/np.pi)*.37)%1),.5*sg+.01);i,j=np.meshgrid(np.arange(nu-1),np.arange(nv-1),indexing='ij');i=i.ravel();j=j.ravel();r=mkmesh('cone',P_.reshape(-1,3),np.stack([i*nv+j,(i+1)*nv+j,(i+1)*nv+j+1,i*nv+j+1],1),bpy.data.materials['hide'],{'pat':pat.ravel(),'seam':seam.ravel()});m=r.modifiers.new('s','SOLIDIFY');m.thickness=.05;o.append(r)
    bn=S(.022)
    for i in range(8): a=i*np.pi/4;u=V(math.cos(a),math.sin(a),0);bn.tube([T+u*2.75+V(0,0,4.95),T+u*2.42+V(0,0,4.6),T+u*1.5+V(0,0,5.36),T+u*.55+V(0,0,6.25),T-u*.12+V(0,0,6.95+.1*(i%2))],[.015,.1,.095,.08,.03],22)
    bn.disp(lambda p:fbm(p,4,4,3)*.025,'r');o.append(bn.mesh('hallbone',bone()));RP=[[T+V(.24*math.cos(a),.24*math.sin(a),6.45+.012*a) for a in np.linspace(0,28,120)],[T+V(1.98*math.cos(a),1.98*math.sin(a),3.3+.012*a) for a in np.linspace(0,18.8,240)]];o.append(rope('hallrope',RP,.045,ropem()))
    o.append(banner('tban',T+V(0,-2.13,4.45),(1.15,0,0),1.75,(0,-.08,-1),a=RED,b='#40100a',seed=9));o.append(banner('pen',T+V(.05,0,7.66),(0,0,.5),1.35,(.95,-.25,-.12),a=RED,b='#40100a',seed=11,out=(.2,1,0)))
    g=S(.03);g.cyl(T+V(0,0,3.3),T+V(0,0,4.3),1.45,.05);o.append(g.mesh('winglow',emit((1,.36,.06),3.2)));o.append(flame('chimf',C+V(0,0,4.3),.85,.36,31));return o,dict(forge=V(0,-.6,1.7),front=V(0,-2.4,1.5),chim=C+V(0,0,4.9),tor=[V(s*2.5,-3.5,2.65) for s in (1,-1)],tower=T+V(0,-2.4,3.9))
def clod(R,U,seed=0,top_='g'):
    """floating clod: top at z=0, ragged underside"""
    b=S(.045);rg=np.random.default_rng(seed);b.ell((0,0,-.42),(R,R*.96,.62),k=.1);b.cyl((0,0,-.62),(0,0,-.02),R*.93,.18,k=.2)
    for i in range(15): a=rg.random()*6.28;r=R*rg.uniform(.15,.82);b.cone((r*math.cos(a),r*math.sin(a),-.6),(r*.9*math.cos(a),r*.9*math.sin(a),-U+.12+rg.random()*.35),.65,.1,k=.35)
    b.disp(lambda p:np.where(p[...,2]<-.1,1,.14)*(ridge(p+fbm(p,.5,2,5+seed)[...,None]*.5,(.65,.65,1.8),5,4+seed)*.24+np.abs(vn(p,(1.4,1.4,.6),8))*.22)+fbm(p,2.3,5,3)*.05,'c%d'%seed);ob=b.mesh('clod%d'%seed,clodmat(),(.12,.5));return ob
@memo
def clodmat():
    n=NT('clod');g=n.noise(1.5,8,.65);geo=n.new('ShaderNodeNewGeometry');sx=n.new('ShaderNodeSeparateXYZ');n.put(sx.inputs[0],geo.outputs['Normal']);r=n.mix(n.mr(g,.35,.68),h('#4a3a2c'),h('#8c7458'));t=n.mix(n.mr(n.noise(3,6,.7),.4,.62),h('#3a2a1a'),h('#7a5a38'));col=n.mix(n.mr(sx.outputs[2],.6,.85),r,n.mix(n.mr(n.noise(1.3,6,.7),.45,.6),t,n.mix(n.noise(14,4),h('#2c4416'),h('#74843a'))))
    col=n.mix(n.mr(n.attr('cav'),.4,.95,.9,0),col,h('#150d08'));col=n.mix(n.mr(geo.outputs['Pointiness'],.52,.6,0,.6),col,h('#c0a682'));return n.bsdf(col,.85,n.bump(n.noise(7,8,.7),.8,.05))
def runes(R,z,col,seed=0,pw=5):
    """faint ring of made-up scratch marks on the ground"""
    rg=np.random.default_rng(seed);P=[];r=[]
    for k in (R,R+.52): P.append([V(k*math.cos(a),k*math.sin(a),z(k*math.cos(a),k*math.sin(a))) for a in np.linspace(0,6.284,140)]);r.append(.02)
    n=int(R*6.283/.62);M=R+.26
    def at(a,x,y): u=V(math.cos(a),math.sin(a));t=V(-u[1],u[0]);q=u*(M+y)+t*x;return V(*q,z(*q))
    for i in range(n):   # abstract marks only: tusk curves, chevrons, dots, never letters
        a=i/n*6.283;k=i%4
        if k==0: P.append([at(a,.17*math.sin(q),.16-.25*math.cos(q)) for q in np.linspace(-1.5,1.5,9)]);r.append(.026)
        elif k==2: P+= [[at(a,-.15,-.1),at(a,0,.02),at(a,.15,-.1)],[at(a,-.15,.03),at(a,0,.15),at(a,.15,.03)]];r+=[.026]*2
        else: P.append([at(a,.055*math.cos(q),.055*math.sin(q)) for q in np.linspace(0,6.283,10)]);r.append(.03)
    return tubemesh('runes',P,r,emit(col,pw),6)

@memo
def pinemat():
    n=NT('pine');g=n.noise(5,6,.7);col=n.mix(n.mr(g,.35,.65),h('#16301c'),h('#4f7a34'));col=n.mix(n.mr(n.attr('cav'),.4,.95,.9,0),col,h('#0b150c'));col=n.mix(n.mr(n.attr('dirt'),.3,.7),col,h('#4a2e1a'));return n.bsdf(col,.8,n.bump(n.noise(16,5,.7),.9,.05),sheen=.2)
def pine(i=0):
    b=S(.035);rg=np.random.default_rng(i);b.cone((0,0,-.2),(0,0,1.),.17,.13,k=.02);b.mtube('dirt',[(0,0,-.3),(0,0,.75)],.25,.05)
    for t in range(5):
        z=.75+t*.62;R=1.15-.2*t;lean=rg.normal(size=2)*.04;b.cone((lean[0],lean[1],z),(lean[0]*2,lean[1]*2,z+.95),R*.62,.06,k=.03)
        for q in range(11): a=q/11*6.283+t*.5+rg.normal()*.1;u=V(math.cos(a),math.sin(a),0);b.tube([V(0,0,z+.45)+u*R*.35,V(0,0,z+.1)+u*R*.75,V(0,0,z-.14+rg.normal()*.05)+u*R*rg.uniform(.95,1.15)],[.2,.17,.04],7,k=.05)
    b.disp(lambda p:ridge(p,(4,4,7),3,i)*.07,'pn%d'%i);return b.mesh('pine%d'%i,pinemat(),(.06,.25))

def stand(r):   # STAND: neutral turf disc for the single pictures
    n=NT('stand');g=n.noise(5,7,.65);m=n.bsdf(n.mix(n.mr(g,.38,.62),h('#4a3d30'),h('#645441')),.85,n.bump(n.ma('ADD',g,n.noise(14,6,.7)),.6,.05))
    return mkmesh('floor',[(-80,-80,0),(80,-80,0),(80,80,0),(-80,80,0)],[(0,1,2,3)],m)
