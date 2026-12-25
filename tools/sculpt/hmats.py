import sys,os
_H=os.path.dirname(os.path.abspath(__file__))
for _p in (_H,_H+'/lib'):
    if _p not in sys.path: sys.path.append(_p)
from mats import *
from mats import _c
BLUE='#1c55c8';BLUE2='#0c2a78';CREAM='#e6dcc0'
@memo
def hskin(a='#dfa580',b='#cc7f62',c='#b06a4e'):
    n=NT('hskin');col=n.mix(n.mr(n.noise(2.5,5,.6),.4,.66),h(a),h(b));col=n.mix(n.mr(n.noise(11,5,.65),.52,.74,0,.5),col,h(c));col=n.mix(n.ma('MULTIPLY',n.attr('warm'),.7),col,h('#cc4630'))
    cv=n.attr('cav');col=n.mix(n.mr(cv,.3,.95,.85,0),col,h('#5a2416'));col=n.mix(n.mr(n.new('ShaderNodeNewGeometry').outputs['Pointiness'],.51,.6,0,.3),col,h('#f2cda8'));col=n.mix(n.mr(n.attr('dirt'),.2,.8,0,.6),col,h('#4a3020'))
    hh=n.ma('ADD',n.noise(60,4,.6),n.ma('MULTIPLY',n.noise(16,4),1.6))
    return n.bsdf(col,n.mr(n.noise(12,4),.3,.7,.36,.55),n.bump(hh,.3,.01),spec=.5,sss=.18,sssr=(1,.35,.2),ssss=.04,coat=.12,coatr=.35)
@memo
def hcloth(a=BLUE,b=BLUE2,s=1.,dev=None,wear=.35):
    n=NT('hcloth');o=n.obj();col=n.mix(n.mr(n.noise(3*s,6,.6),.3,.7),h(b),h(a));w=n.ma('ADD',n.noise(1,1,.5,n.scl(o,(150*s,150*s,14*s))),n.noise(1,1,.5,n.scl(o,(14*s,150*s,150*s))))
    if dev: col=n.mix(n.ma('MULTIPLY',n.attr('em'),n.mr(n.noise(20*s,5,.7),.28,.4)),col,h(dev))
    if dev: col=n.mix(n.ma('MULTIPLY',n.attr('em2'),n.mr(n.noise(20*s,5,.7),.28,.4)),col,h(CREAM))
    col=n.mix(n.mr(n.noise(11*s,6,.7),.55,.75,0,wear),col,h('#8fa0c0'))
    col=n.mix(n.mr(n.attr('cav'),.35,.95,.7,0),col,h('#0a0d1c')) if not dev else col
    t=n.attr('t');col=n.mix(n.ma('MULTIPLY',n.mr(n.ma('ADD',t,n.ma('MULTIPLY',n.noise(6*s,5),.6)),1.0,1.45),.7),col,h('#2a2018'))
    return n.bsdf(col,.82,n.bump(n.ma('ADD',w,n.ma('MULTIPLY',n.noise(9*s,5),2.5)),.5,.012),spec=.25,sheen=.35)
@memo
def steel(base='#a3a9b2',rust=.12,paint=BLUE,sc=9.):
    n=NT('steel');v=n.vor(sc,'SMOOTH_F1');nn=n.noise(5,7,.7);cv=n.attr('cav');pt=n.new('ShaderNodeNewGeometry').outputs['Pointiness'];ed=n.mr(pt,.512,.56)
    rm=n.ma('ADD',n.mr(nn,.68-.3*rust,.8-.3*rust),n.mr(cv,.4,.95,.6,0),cl=True);rm=n.ma('MULTIPLY',rm,n.ma('SUBTRACT',1,ed))
    c=n.mix(n.mr(v.outputs[0],.1,.7),h(base),n.mix(.45,h(base),h('#3c434e')));c=n.mix(n.mr(n.noise(14,6,.7),.45,.7,0,.5),c,h('#58606c'));sx=n.noise(3,5,.7,n.scl(n.obj(),(30,3,3)));c=n.mix(n.mr(sx,.6,.68,0,.5),c,h('#dfe4ea'))
    c=n.mix(ed,c,h('#f0ece0'));col=n.mix(n.ma('MULTIPLY',rm,.85),c,h('#3a2a20'))
    chip=n.ma('MULTIPLY',n.mr(n.noise(13,6,.72),.62,.56),n.mr(pt,.545,.52));pm=n.ma('MULTIPLY',n.mr(n.attr('paint'),.4,.6),chip)
    pc=n.mix(n.mr(n.noise(4,5),.35,.65),h(BLUE2),h(paint));pc=n.mix(n.mr(cv,.4,.95,.7,0),pc,h('#060a1a'));col=n.mix(pm,col,pc)
    hh=n.ma('ADD',v.outputs[0],n.ma('MULTIPLY',n.noise(55,5,.7),n.ma('ADD',n.ma('MULTIPLY',rm,.5),n.ma('MULTIPLY',pm,.35))))
    return n.bsdf(col,n.ma('ADD',n.mr(n.noise(18,5),.3,.7,.26,.42),n.ma('MULTIPLY',rm,.35)),n.bump(hh,.55,.016),metal=n.ma('MULTIPLY',n.ma('SUBTRACT',.96,n.ma('MULTIPLY',rm,.8)),n.ma('SUBTRACT',1,pm)),coat=n.ma('MULTIPLY',pm,.4))
@memo
def hbrass(): 
    n=NT('hbrass');nn=n.noise(6,6,.7);cv=n.attr('cav');pt=n.new('ShaderNodeNewGeometry').outputs['Pointiness'];ed=n.mr(pt,.512,.57)
    c=n.mix(n.mr(nn,.35,.7),h('#e0a53c'),h('#a86c20'));c=n.mix(ed,c,h('#ffe6a0'));d=n.mr(cv,.35,.95,.9,0);c=n.mix(d,c,h('#3a220c'))
    return n.bsdf(c,n.mr(n.noise(20,5),.3,.7,.22,.42),n.bump(n.noise(30,5,.6),.35,.012),metal=n.ma('SUBTRACT',.97,n.ma('MULTIPLY',d,.6)))
@memo
def mail():
    n=NT('mail');o=n.obj();v=n.vor(34,'F1',o,0);r=n.ma('ABSOLUTE',n.ma('SUBTRACT',v.outputs[0],.36));ring=n.mr(r,.2,.05);c=n.mix(ring,h('#14161a'),n.mix(n.mr(n.noise(5,5),.35,.65),h('#7d848e'),h('#aab0b8')));c=n.mix(n.mr(n.attr('cav'),.3,.95,.8,0),c,h('#0c0d10'))
    return n.bsdf(c,.38,n.bump(ring,.9,.02),metal=.9)
@memo
def heye(col='#3f86c8'):
    n=NT('heye');c=n.ramp(n.attr('r'),[(0,(0,0,0)),(.25,(0,0,0)),(.29,h(col)),(.46,h(col)),(.52,h('#1a2430')),(.57,h('#f2ece0')),(.9,h('#e8d8c8')),(1,h('#c88070'))]);return n.bsdf(c,.08,spec=.7,coat=1,coatr=.03,em=c,ems=.08)
@memo
def straw():
    n=NT('straw');g=n.noise(40,5,.7);c=n.mix(n.mr(g,.35,.65),h('#b98a35'),h('#f0cf78'));c=n.mix(n.mr(n.noise(4,5),.5,.75,0,.6),c,h('#8e6a2c'));return n.bsdf(c,.65,n.bump(g,.8,.01),spec=.3,sss=.05,ssss=.02)
@memo
def shieldm():
    n=NT('shieldm');o=n.obj();g=n.noise(2.2,6,.65,n.scl(o,(9,9,1.5)),.8);g2=n.noise(12,6,.72);pt=n.new('ShaderNodeNewGeometry').outputs['Pointiness'];cv=n.attr('cav')
    wd=n.mix(n.mr(g,.35,.65),h('#3a2413'),h('#80572f'));p=n.mix(n.mr(n.noise(3,5),.35,.65),h(BLUE2),h(BLUE));p=n.mix(n.mr(n.attr('pale'),.45,.55),p,n.mix(n.mr(g,.4,.6),h('#cfc3a4'),h('#efe7d0')))
    chip=n.ma('MULTIPLY',n.mr(g2,.66,.6),n.mr(pt,.56,.53));c=n.mix(chip,wd,p);c=n.mix(n.mr(cv,.35,.95,.8,0),c,h('#0a0a10'))
    return n.bsdf(c,n.mr(g2,.3,.7,.4,.7),n.bump(n.ma('ADD',n.ma('MULTIPLY',g,.5),chip),.5,.012),spec=.45,coat=.1)
@memo
def burlap(a='#b8935a',b='#6e4d28'): return hcloth(a,b,1.,None,.2)
@memo
def shirt(): return hcloth('#efe3c6','#b59f78',1.,None,.0)
@memo
def goldore(e=1.6):
    n=NT('ore');g=n.noise(6,6,.7);m=n.mr(g,.42,.5);c=n.mix(m,h('#6a4a1c'),h('#ffb51c'));return n.bsdf(c,n.mr(g,.4,.6,.5,.2),n.bump(g,.6,.03),metal=m,em=(1,.40,.01),ems=n.ma('MULTIPLY',m,e*.22) if e else 0)
