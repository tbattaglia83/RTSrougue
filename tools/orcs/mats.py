from sk import *
def h(x): x=x.lstrip('#'); return tuple((int(x[i:i+2],16)/255)**2.2 for i in (0,2,4))
_c={}
def memo(f):
    def g(*a,**k):
        key=(f.__name__,a,tuple(sorted(k.items())))
        if key not in _c:_c[key]=f(*a,**k)
        return _c[key]
    return g
@memo
def skin(a='#5b6350',b='#8a4e30',c='#33352c',paint='#c9bfa6',warm='#8c3f2a',bump=1.):
    n=NT('skin');big=n.noise(2.2,5,.6);col=n.mix(n.mr(big,.42,.66),h(a),h(b))
    col=n.mix(n.mr(n.noise(9,5,.65),.5,.72,0,.55),col,h(c))
    v=n.vor(26,'F1');col=n.mix(n.mr(v.outputs[0],.32,.12,0,.35),col,n.mix(.5,h(b),h(c)))
    col=n.mix(n.ma('MULTIPLY',n.attr('warm'),.62),col,h(warm))
    cv=n.attr('cav');col=n.mix(n.mr(cv,.35,.92,.9,0),col,h('#1b120d'))
    col=n.mix(n.mr(n.new('ShaderNodeNewGeometry').outputs['Pointiness'],.51,.6,0,.35),col,h('#b9ab88'))
    col=n.mix(n.mr(n.attr('dirt'),.2,.8,0,.75),col,h('#2a1c12'))
    pk=n.noise(16,6,.7);pm=n.ma('MULTIPLY',n.mr(n.attr('paint'),.3,.6),n.mr(pk,.36,.5));pm=n.ma('MULTIPLY',pm,n.mr(cv,.3,.8,.35,1));col=n.mix(pm,col,h(paint))
    pr=n.ma('MULTIPLY',n.mr(n.attr('red'),.3,.6),n.mr(pk,.36,.5));col=n.mix(pr,col,h('#7c1c10'))
    f=n.noise(70,4,.6);dn=n.new('ShaderNodeVectorMath',operation='ADD');n.put(dn.inputs[0],n.obj());nx=n.new('ShaderNodeTexNoise');nx.inputs['Scale'].default_value=9;n.put(nx.inputs['Vector'],n.obj());n.put(dn.inputs[1],n.scl(nx.outputs[1],(.12,.12,.12)));cr=n.vor(75,'DISTANCE_TO_EDGE',dn.outputs[0]);hh=n.ma('ADD',n.ma('MULTIPLY',f,.9),n.ma('MULTIPLY',n.mr(cr.outputs[0],0,.25),n.mr(n.noise(5,3),.4,.65,.03,.3)));hh=n.ma('ADD',hh,n.ma('MULTIPLY',n.noise(18,4),1.2))
    return n.bsdf(col,n.mr(n.noise(12,4),.3,.7,.38,.62),n.bump(hh,.55*bump,.012),spec=.5,sss=.12,sssr=(1,.35,.2),ssss=.04,coat=.12,coatr=.35)
@memo
def pale():
    n=NT('pale');col=n.mix(n.mr(n.noise(3,6,.65),.38,.66),h('#b9bdb6'),h('#7f7f8c'))
    dn=n.new('ShaderNodeVectorMath',operation='ADD');n.put(dn.inputs[0],n.obj());nx=n.new('ShaderNodeTexNoise');nx.inputs['Scale'].default_value=6;n.put(nx.inputs['Vector'],n.obj());n.put(dn.inputs[1],n.scl(nx.outputs[1],(.35,.35,.35)))
    vv=n.vor(4.5,'DISTANCE_TO_EDGE',dn.outputs[0]);col=n.mix(n.ma('MULTIPLY',n.mr(vv.outputs[0],.0,.05,.6,0),n.mr(n.noise(4,3),.4,.6)),col,h('#4a4468'))
    col=n.mix(n.mr(n.noise(8,6,.75),.52,.72,0,.6),col,h('#6d5a5c'));col=n.mix(n.mr(n.attr('warm'),.1,.9,0,.85),col,h('#6e2430'));col=n.mix(n.mr(n.attr('cav'),.3,.97,1,0),col,h('#231820'))
    col=n.mix(n.mr(n.attr('cav2'),.3,1,.6,0),col,h('#2c2430'));col=n.mix(n.mr(n.attr('dirt'),.2,.8,0,.9),col,h('#1f1916'))
    hh=n.ma('ADD',n.noise(40,5,.6),n.ma('MULTIPLY',n.noise(11,3),1.5))
    return n.bsdf(col,n.mr(n.noise(9,4),.35,.65,.2,.5),n.bump(hh,.6,.014),spec=.55,sss=.18,sssr=(1,.4,.35),ssss=.04,coat=.35,coatr=.2)
@memo
def bone(tint='#cdb98d',dark='#4a2f1a'):
    n=NT('bone');col=n.mix(n.mr(n.noise(6,5,.65),.4,.7),h(tint),h('#8f7447'));g=n.noise(9,5,.6,n.scl(n.obj(),(6,6,1)));col=n.mix(n.mr(g,.5,.7,0,.6),col,h(dark))
    col=n.mix(n.mr(n.attr('cav'),.35,.95,.9,0),col,h('#2a170c'));return n.bsdf(col,.42,n.bump(g,.35,.01),sss=.1,ssss=.03,coat=.2)
@memo
def iron(base='#5a5550',rust=.5,sc=14.,gold=0):
    n=NT('iron');v=n.vor(sc,'SMOOTH_F1');nn=n.noise(5,7,.7);cv=n.attr('cav')
    pt=n.new('ShaderNodeNewGeometry').outputs['Pointiness'];rm=n.ma('ADD',n.mr(nn,.62-.3*rust,.78-.3*rust),n.mr(cv,.4,.95,.7,0),cl=True);ed=n.mr(pt,.515,.58)
    rm=n.ma('MULTIPLY',rm,n.ma('SUBTRACT',1,ed));rc=n.mix(n.mr(n.noise(24,5,.7),.4,.65),h('#4a2412'),h('#8d4a1f'))
    if gold: rc=n.mix(.5,h('#2c2413'),h('#3f5a46'))
    c=n.mix(ed,n.mix(n.mr(v.outputs[0],.1,.6),h(base),n.mix(.4,h(base),(0.01,.01,.01))),h('#d8cfc0') if not gold else h('#ffd98a'));col=n.mix(rm,c,rc)
    hh=n.ma('ADD',n.ma('MULTIPLY',v.outputs[0],1.),n.ma('MULTIPLY',n.noise(60,5,.7),n.ma('MULTIPLY',rm,.5)))
    return n.bsdf(col,n.ma('ADD',n.mr(n.noise(20,5),.3,.7,.28,.45),n.ma('MULTIPLY',rm,.4)),n.bump(hh,.6,.02),metal=n.ma('SUBTRACT',.95,n.ma('MULTIPLY',rm,.85)))
@memo
def brass(): return iron(base='#b07a2c',rust=.28,sc=9.,gold=1)
@memo
def wood(ax=2,a='#6e4a2c',b='#38220f',paint=None):
    n=NT('wood');s=[7,7,7];s[ax]=.7;o=n.scl(n.obj(),tuple(s));g=n.noise(2.2,6,.65,o,.8);g2=n.noise(9,4,.7,o)
    col=n.mix(n.mr(g,.38,.64),h(b),h(a));col=n.mix(n.mr(g2,.55,.7,0,.6),col,h('#1c0f06'));col=n.mix(n.mr(n.noise(1.7,4),.5,.75,0,.5),col,h('#7d7462'))
    if paint: col=n.mix(n.ma('MULTIPLY',n.mr(n.attr('paint'),.3,.6),n.mr(g2,.62,.45)),col,h(paint))
    col=n.mix(n.mr(n.attr('cav'),.4,.95,.95,0),col,h('#0e0703'));col=n.mix(n.mr(n.new('ShaderNodeNewGeometry').outputs['Pointiness'],.52,.6,0,.7),col,h('#b08a5c'))
    return n.bsdf(col,n.mr(g,.3,.7,.5,.8),n.bump(n.ma('ADD',g,n.ma('MULTIPLY',g2,.6)),.7,.02),spec=.35)
@memo
def leather(a='#5e3820',b='#2a160b',s=1.):
    n=NT('leather');col=n.mix(n.mr(n.noise(5*s,6,.65),.35,.68),h(b),h(a));v=n.vor(42*s,'DISTANCE_TO_EDGE');col=n.mix(n.mr(n.noise(22*s,5,.7),.55,.72,0,.6),col,h('#a07a4c'))
    col=n.mix(n.ma('MULTIPLY',n.attr('e'),.45),col,h('#a07c50'))
    return n.bsdf(col,n.mr(n.noise(12*s,4),.3,.7,.42,.75),n.bump(n.ma('ADD',n.mr(v.outputs[0],0,.12),n.ma('MULTIPLY',n.noise(9*s,5,.6),1.5)),.6,.012),spec=.4)
@memo
def cloth(a='#7a2a1a',b='#3a120c',s=1.,emblem=0,trans=0):
    n=NT('cloth');o=n.obj();col=n.mix(n.mr(n.noise(3*s,6,.65),.35,.68),h(b),h(a));w=n.ma('ADD',n.noise(1,1,.5,n.scl(o,(160*s,160*s,14*s))),n.noise(1,1,.5,n.scl(o,(14*s,160*s,160*s))))
    col=n.mix(n.mr(n.noise(12*s,6,.7),.5,.75,0,.6),col,n.mix(.5,h(a),h('#a08860')))
    t=n.attr('t');col=n.mix(n.ma('MULTIPLY',n.mr(n.ma('ADD',t,n.ma('MULTIPLY',n.noise(6*s,5),.6)),.95,1.4),.8),col,h('#1d130c'))
    if emblem: col=n.mix(n.ma('MULTIPLY',n.mr(n.attr('em'),.35,.6),n.mr(n.noise(14*s,6,.7),.3,.5)),col,h('#d6c6a0'))
    return n.bsdf(col,.85,n.bump(n.ma('ADD',w,n.ma('MULTIPLY',n.noise(10*s,5),2)),.5,.01),spec=.2,sheen=.3)
@memo
def ropem(): 
    n=NT('rope');g=n.noise(60,4,.7);return n.bsdf(n.mix(n.mr(g,.35,.7),h('#4a3420'),h('#b39464')),.85,n.bump(g,.8,.01),spec=.2)
@memo
def fur(root='#1d130c',tip='#8a5e38',alt='#4d4a42',rough=.45):
    n=NT('fur');t=n.attr('ht');r=n.attr('rnd');c=n.mix(n.mr(r,.35,.9),h(tip),h(alt));col=n.mix(n.mr(t,0,.75),h(root),c)
    b=n.new('ShaderNodeBsdfHairPrincipled',model='CHIANG',parametrization='COLOR');n.put(b.inputs['Color'],col);b.inputs['Roughness'].default_value=rough;b.inputs['Radial Roughness'].default_value=.6
    n.t.links.new(b.outputs[0],n.out.inputs[0]);return n.m
@memo
def grass(a='#2b3018',b='#6b6a38'):
    n=NT('grass');col=n.mix(n.mr(n.attr('ht'),0,1),h('#17140c'),n.mix(n.attr('rnd'),h(a),h(b)));return n.bsdf(col,.55,spec=.4)
@memo
def eye(col='#ffb02a',e=1.2):
    n=NT('eye');r=n.attr('r');c=n.ramp(r,[(0,(0,0,0)),(.24,(0,0,0)),(.3,h('#ffcf50')),(.55,h(col)),(.68,h('#7c2c08')),(.76,h('#c9a27a')),(1,h('#a0604a'))])
    return n.bsdf(c,.06,spec=.8,coat=1,coatr=.03,em=c,ems=e)
@memo
def flesh(c='#6e1f1c'):
    n=NT('flesh');g=n.noise(20,4);return n.bsdf(n.mix(g,h(c),h('#2a0a0a')),.2,n.bump(g,.5,.01),sss=.2,coat=.6,coatr=.1)
@memo
def emit(c,s):
    n=NT('emit');e=n.new('ShaderNodeEmission');n.put(e.inputs[0],c);e.inputs[1].default_value=s;n.t.links.new(e.outputs[0],n.out.inputs[0]);return n.m
@memo
def rock(a='#5a5c5e',b='#2c2e30',moss=.5,wet=.35):
    n=NT('rock');g=n.noise(1.3,8,.65);col=n.mix(n.mr(g,.35,.68),h(b),h(a));col=n.mix(n.mr(n.noise(6,6,.7),.5,.7,0,.5),col,h('#80735f'))
    geo=n.new('ShaderNodeNewGeometry');sx=n.new('ShaderNodeSeparateXYZ');n.put(sx.inputs[0],geo.outputs['Normal'])
    mm=n.ma('MULTIPLY',n.mr(sx.outputs[2],.45,.85),n.mr(n.noise(2.4,6,.7),.62-.3*moss,.72-.2*moss));col=n.mix(mm,col,n.mix(n.noise(9,4),h('#3f4420'),h('#6b6630')))
    col=n.mix(n.mr(n.attr('cav'),.4,.95,.9,0),col,h('#0f0d0c'));col=n.mix(n.mr(geo.outputs['Pointiness'],.52,.6,0,.6),col,h('#a39f95'))
    r=n.mr(n.noise(2.1,5),.35,.65,.25+wet*.0,.8);return n.bsdf(col,r,n.bump(n.ma('ADD',n.noise(7,8,.7),n.ma('MULTIPLY',n.noise(38,5,.7),.35)),.7,.05),spec=.5)

@memo
def blade(c='#dfe3e6'):
    n=NT('blade');v=n.noise(3,4,.55);col=n.mix(n.mr(v,.5,.8),h(c),h('#8b8f94'));col=n.mix(n.mr(n.noise(13,6,.75),.6,.72,0,.7),col,h('#7a4a2a'));col=n.mix(n.mr(n.new('ShaderNodeNewGeometry').outputs['Pointiness'],.52,.58),col,h('#ffffff'))
    return n.bsdf(col,n.mr(v,.35,.7,.3,.5),n.bump(n.vor(12,'SMOOTH_F1').outputs[0],.5,.02),metal=.45)
@memo
def stripes(cols):
    n=NT('stripes');pt=n.attr('pat');k=len(cols);c=n.ramp(pt,[(i/k,h(q)) for i,q in enumerate(cols)]);n.n[-1] if 0 else None
    for q in n.n:
        if q.type=='VALTORGB':q.color_ramp.interpolation='CONSTANT'
    c=n.mix(n.mr(n.noise(3,7,.7),.42,.72,0,.65),c,h('#2a1810'));c=n.mix(n.mr(n.attr('seam'),.06,.0),c,h('#170d07'));return n.bsdf(c,.7,n.bump(n.ma('ADD',n.noise(14,6,.7),n.ma('MULTIPLY',n.noise(5,5),2)),.7,.03),spec=.3,sss=.12,sssr=(1,.4,.15),ssss=.1)
