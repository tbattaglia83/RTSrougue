"""The people of 0.4.0: a wizard for the Barracks and the three heroes. Same rules as units.py: every object has obj['part']."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from units import *
import units as _u
import hum as _h
from units import _crossbow


def with_(mod, new, f):
    """runs f while some names of a module mean something else"""
    old = {k: getattr(mod, k) for k in new}
    try: [setattr(mod, k, v) for k, v in new.items()]; return f()
    finally: [setattr(mod, k, v) for k, v in old.items()]


@memo
def crystal(c='#7fd0ff', e=1.1, em=(.08, .42, 1)):
    n = NT('crys'); g = n.noise(5, 5, .6); return n.bsdf(n.mix(n.mr(g, .35, .65), h(c), h('#ffffff')), .15, em=em, ems=e)


def star(b, O, R, r, t):
    P = [(math.cos(a) * r * k, math.sin(a) * r * k) for a, k in ((1.5708 + i * .62832, 1 if i % 2 == 0 else .45) for i in range(10))]; poly(b, P, O, R, t, .004, .02)


def beard(n, F, hs, mat, L=.62, w=1., seed=0):
    P = []; rg = np.random.default_rng(seed)
    for k, x in enumerate(np.linspace(-.17, .17, 9)):
        a = abs(x) / .17; l = L * (1 - .55 * a ** 1.5); P.append(strands(F.pts([(x, -.2 + a * .12, -.13 - .02 * (1 - a)), (x * 1.15 * w, -.3 + a * .14, -.27), (x * .95 * w, -.33 + a * .16, -.27 - l * .5), (x * .35, -.27 + a * .1, -.2 - l)]), V(.05, .065, .05, .006) * hs, 210, k + seed))
    for s in (1, -1):
        P.append(strands(F.pts([(s * .01, -.29, -.105), (s * .08, -.31, -.12), (s * .16, -.27, -.19), (s * .19, -.24, -.33)]), V(.02, .042, .034, .005) * hs, 260, s + 20 + seed)); P.append(strands(F.pts([(s * .03, -.25, .055), (s * .1, -.255, .1), (s * .2, -.17, .09)]), V(.018, .032, .008) * hs, 170, s + 30 + seed))
        P.append(strands(F.pts([(s * .2, .0, .1), (s * .235, .03, -.05), (s * .23, .06, -.24), (s * .2, .05, -.4)]), V(.04, .06, .06, .01) * hs, 260, s + 40 + seed))
    P.append(strands(F.pts([(0, .22, .1), (0, .28, -.1), (0, .28, -.4)]), V(.12, .15, .03) * hs, 420, 51 + seed)); return curves(n + '_fh', np.concatenate(P), .0055, mat)


WHITE = lambda: fur('#8a8c94', '#f6f4ee', '#d8d8dc')


def _wizard(pos=(0, 0, 0), rt=0., pose='rest', sc=1., kind='wizard'):
    """tall hat, long beard, staff with a floating crystal. kind 'wizard' (blue) | 'archmage' (violet and gold, older, grander)"""
    n = 'wz'; big = kind == 'archmage'; hs = 1.26; A_, B_ = (('#5a2c9c', '#28104e') if big else (BLUE, BLUE2)); G = '#e8b040'
    J = dict(pel=(0, .04, .62), che=(0, .02, 1.08), hd=(0, -.15, 1.55), hr=eul(0), shL=(.31, .0, 1.27), shR=(-.31, .0, 1.27), elL=(.58, .0, 1.03), haL=(.66, -.36, .98), elR=(-.6, .02, 1.02), haR=(-.76, -.32, 1.04), hpL=(.15, .03, .55), hpR=(-.15, .03, .55), knL=(.19, .0, .31), knR=(-.19, .0, .31), ftL=(.2, -.1, .08), ftR=(-.2, -.1, .08))
    j, P, C, up, X, Y, Z, B, F = skel(J, hs); f = -Y; q = lambda x, y, z: C + B @ V(x, y, z); o = []; P_[0] = 'body'; b = PS(.0062); tee = PS(.005); rb = PS(.0085); ov = PS(.0085); br = PS(.006); le = PS(.0075); nl = PS(.0055)
    # robe: narrow at the belt, wide at the hem; a lighter coat over it, open in front
    rb.ell(q(0, 0, -.02), (.29, .22, .3), B, k=.1); rb.cone((0, .03, .82), (0, .03, .12), .24, .44, k=.1); rb.op('i', lambda p: -p[..., 2] + .12, .03, sig='whem'); rb.op('s', f_ell((0, .03, .04), (.38, .38, .16)), .02, sig='whem2')
    for a in np.arange(9) * .698 + .2: rb.dent([(.25 * math.cos(a), .03 + .24 * math.sin(a), .7), (.45 * math.cos(a + .08), .03 + .45 * math.sin(a + .08), .12)], .035, .035)
    ov.ell(q(0, .03, .04), (.33, .25, .27), B, k=.1); ov.cone((0, .06, .86), (0, .09, .2), .3, .5, k=.08); ov.op('i', lambda p: -p[..., 2] + .2, .02, sig='chem'); ov.op('s', f_ell((0, .03, .1), (.44, .44, .2)), .02, sig='chem2')
    ov.op('s', f_box((0, -.55, .6), (.13, .5, .7), eul(0), .02), .03, sig='copen'); ov.tube([q(.21 * math.cos(a), .03 + .19 * math.sin(a), .23 + .07 * math.sin(a)) for a in np.linspace(-.9, 4.04, 30)], .065, raw=True, k=.04)
    for a in np.arange(7) * .6 - .25: ov.dent([(.33 * math.cos(a), .08 + .3 * math.sin(a), .75), (.53 * math.cos(a), .1 + .5 * math.sin(a), .2)], .04, .03)
    for s in (1, -1): br.tube([q(s * .13, -.25, .2), q(s * .14, -.27, -.05), (s * .15, -.3, .72), (s * .2, -.42, .24)], .022, 40, k=0)
    P_[0] = 'head'; b.cone(q(0, 0, .15), F(0, .02, -.12), .12, .12, k=.05)
    for s, k in ((1, 'L'), (-1, 'R')):
        P_[0] = 'arm_' + k.lower(); a, e, hd = j['sh' + k], j['el' + k], j['ha' + k]; ud = nrm(e - a); fd = nrm(hd - e); w = hd - fd * .13; ov.ell(a, (.17, .16, .15), k=.06); ov.cone(a, e, .14, .14, k=.05)
        ov.cone(e, w + fd * .0, .13, .23, k=.05); ov.ell(w - fd * .04 - V(0, 0, .15), (.11, .15, .17), frame_to(V(0, 0, 1)), k=.07); ov.op('s', f_cone(w - fd * .1, w + fd * .16, .1, .215), .015, sig='wcu%s' % w.round(3)); ov.dent([a * .6 + e * .4 + V(0, -.15, 0), a * .5 + e * .5 + V(0, .15, 0)], .018, .02)
        Rf = frame_to(fd); br.tube([w + fd * .0 + Rf @ V(math.cos(x) * .225, math.sin(x) * .225, 0) for x in np.linspace(0, 6.283, 40)], .02, raw=True); b.cone(e + fd * .06, w, .085, .075, k=.04)
        if k == 'R': grip(b, nl, hd, (0, 0, 1), (-1, .25, 0), .034, side=-1, s=1.0 * _h.HANDS, wr=w)
        else: openhand(b, nl, hd, (.15, -1, .3), (.05, .3, 1), side=-1, s=1.0 * _h.HANDS, curl=.6)
        b.cone(w, hd - fd * .05, .08, .085, k=.05); P_[0] = 'leg_' + k.lower(); ft = j['ft' + k]; to = nrm(j['to' + k]); le.cone(j['hp' + k], ft + V(0, 0, .06), .11, .1, k=.04); boot(le, ft, to, .95, .1); le.tube([ft + to * .28, ft + to * .4 + V(0, 0, .03), ft + to * .44 + V(0, 0, .12)], [.075, .05, .025], 10, k=.03)
    rb.disp(lambda p: fbm(p, (6, 6, 8), 3, 7) * .012, 'rb'); ov.disp(lambda p: fbm(p, (6, 6, 8), 3, 5) * .013, 'ov'); le.disp(lambda p: fbm(p, 8, 2, 4) * .005, 'sd')
    o += [rb.mesh(n + '_robe', hcloth('#d8cba8', '#8f7e5c', 1., None, 0) if not big else hcloth('#2c2f52', '#14162c', 1., None, .1)), ov.mesh(n + '_coat', hcloth(A_, B_, 1., None, .15)), br.mesh(n + '_trim', hbrass()), le.mesh(n + '_boot', leather('#6a4224', '#2f1a0c', 2.))]
    P_[0] = 'head'; ey = face(b, tee, F, 'gruff', 1., (0, -1, 0), 1.35, ears=False); finish(n, o, b, tee, ey, F, (0, -1, 0), '#3f9ad0', hs, hskin('#ecb896', '#d89678', '#c07c60')); o.append(beard(n, F, hs, WHITE(), .72 if big else .5, 1.1, 3))
    # the hat: wide wavy brim, tall and bent
    H = PS(.0085); T0 = F.R @ rot('x', -9); G_ = Fr(F(0, .05, .16), T0, hs); R0 = T0.astype(f32); O0 = V(G_.o).astype(f32); W_ = .53 if big else .47
    def brim(p):
        l = ((p - O0) @ R0) / hs; x, y, z = l[..., 0], l[..., 1], l[..., 2]; r = np.hypot(x, y); an = np.arctan2(y, x); z = z - .1 * np.clip(r / W_, 0, 1) ** 2 * np.sin(2 * an + 1.9) + .05 * (r / W_) ** 2; d = r - W_ * (1 + .04 * np.sin(5 * an)); return (np.sqrt(np.maximum(d + .015, 0) ** 2 + np.maximum(np.abs(z) - .013, 0) ** 2) - .013) * hs * .8
    H._p('u', brim, 0, [G_(0, 0, 0)], .62 * hs, ('wbrim', tuple(V(G_.o).round(3)), big)); t_ = 1.18 if big else 1.
    H.tube(G_.pts([(0, 0, -.02), (0, .01, .16), (.0, .06, .36 * t_), (.04, .17, .55 * t_), (.1, .34, .62 * t_), (.13, .46, .52 * t_)]), V(.262, .235, .16, .11, .065, .015) * hs, 30, k=.03)
    for z, a0 in ((.2, .3), (.3, 2.4), (.42, 1.2), (.5, 4.)): H.dent([G_(math.cos(a0 + x) * .25, .05 + math.sin(a0 + x) * .25, z + .03 * math.sin(3 * x)) for x in np.linspace(0, 2.4, 9)], .03, .035, 20)
    H.disp(lambda p: fbm(p, 6, 3, 9) * .014, 'hat'); o.append(H.mesh(n + '_hat', hcloth(A_, B_, 1., None, .12))); gb = PS(.006); gb.tube([G_(.262 * math.cos(a), .012 + .262 * math.sin(a), .05) for a in np.linspace(0, 6.2832, 50)], .034 * hs, raw=True); star(gb, G_(0, -.285, .075), np.stack([T0[:, 0], T0[:, 2], -T0[:, 1]], 1), .1 * hs, .02)
    for a, z, r in ((.9, .27, .05), (2.6, .2, .06), (4.4, .36, .045), (5.6, .22, .055)): u = T0 @ V(math.cos(a), math.sin(a), .35); sd = nrm(np.cross(V(0, 0, 1), u)); star(gb, G_(.225 * math.cos(a) * (1.05 - z), .02 + .3 * z * z + .225 * math.sin(a) * (1.05 - z), z), np.stack([sd, np.cross(u, sd), nrm(u)], 1), r * hs, .05)
    o.append(gb.mesh(n + '_hband', hbrass()))
    P_[0] = 'body'; t = np.linspace(0, 6.283, 17)[:-1]; o.append(strap(n + '_belt', ov, [V(.7 * math.cos(a), .03 + .7 * math.sin(a), .8 + .03 * math.sin(a)) for a in t], .1, .026, leather('#5a3218', '#2a160a'), off=.01)[0])
    bk = PS(.007); c = V(.36, -.12, .66); Rb = eul(0, 8, -20); bk.box(c, (.06, .13, .16), Rb, rd=.02); bk.disp(lambda p: fbm(p, 9, 2, 3) * .004, 'bk'); o.append(bk.mesh(n + '_book', leather('#8a2f24', '#3a100c'))); pg = PS(.006); pg.box(c + Rb @ V(.0, -.015, 0), (.042, .13, .148), Rb, rd=.008); o.append(pg.mesh(n + '_page', bone('#efe6cc', '#b09870')))
    hd = j['haR']; w = S(.0085); zt = 2.05 if big else 1.86; x, y = hd[0], hd[1]
    w.tube([(x, y, .02), (x + .015, y, .6), (x - .01, y, 1.2), (x, y, zt)], [.045, .04, .042, .06], 30); [w.tube([(x, y, zt - .06), (x + math.cos(a) * .15, y + math.sin(a) * .15, zt + .1), (x + math.cos(a + .5) * .17, y + math.sin(a + .5) * .17, zt + .3), (x + math.cos(a + 1.) * .06, y + math.sin(a + 1.) * .06, zt + .44)], [.045, .04, .03, .01], 16, k=.02) for a in (.4, 2.5, 4.6)]
    w.disp(lambda p: fbm(p, (9, 9, 3), 3, 1) * .012, 'stf'); o.append(w.mesh(n + '_wpn_staff', wood(2, '#8a5c34', '#4a2a14') if not big else wood(2, '#4a3a44', '#1e161e')))
    c = V(x, y, zt + .2); k = S(.007); k.cone(c, c + V(0, 0, .2), .105, .004, k=0); k.cone(c, c - V(0, 0, .15), .105, .004, k=0); o.append(k.mesh(n + '_wpn_crystal', crystal() if not big else crystal('#ffd860', 1.1, (1, .5, .05)))); g = S(.007); [g.tor(V(x, y, z), (0, 0, 1), .056, .014) for z in (zt - .1, zt - .2, 1.3)]; o.append(g.mesh(n + '_wpn_ring', hbrass()))
    o = flat(o); tagparts(o); T = place(o, pos, rt, sc); return o, dict(lamp=T(c), head=T(F.o), pivot=pivots(j, F, T))


wizard = split(lambda *a, **k: _wizard(*a, kind='wizard', **k))
archmage = split(lambda *a, **k: _wizard(*a, kind='archmage', **k))


def _marshal(pos=(0, 0, 0), rt=0., pose='rest', sc=1.):
    """Brannoc: crown, red beard, fur collar, long cloak, a hammer in one hand and breakfast in the other"""
    n = 'ms'; hs = 1.24; hL = V(.8, -.42, .98); hR = V(-.86, -.28, .92); ax = nrm(V(-.3, -.42, .84))
    J = dict(pel=(0, .04, .74), che=(0, .0, 1.19), hd=(0, -.12, 1.68), hr=eul(0), shL=(.46, 0, 1.39), shR=(-.46, 0, 1.39), elL=(.76, .02, 1.08), haL=hL, elR=(-.78, .06, 1.08), haR=hR, hpL=(.18, .05, .66), hpR=(-.18, .05, .66), knL=(.26, -.08, .4), knR=(-.26, -.08, .4), ftL=(.3, .0, .09), ftR=(-.3, .0, .09), toL=(.14, -1, 0), toR=(-.14, -1, 0))
    def crown(name, F, plume=True, cheek=True, nasal=False, visor=False, seed=0):
        g = PS(.006); s = F.s; R = F.R @ rot('x', -5); K = Fr(F(0, .05, .15), R, s); ring = lambda z, r: [K(.235 * r * math.cos(a), .262 * r * math.sin(a), z) for a in np.linspace(0, 6.2832, 60)]
        for z, r in ((0, 1.), (.03, 1.0), (.06, 1.01), (.09, 1.02)): g.tube(ring(z, r), .026 * s, raw=True, k=.01)
        for i in range(8):
            a = i * .7854 - 1.5708; c = lambda z, r: K(.235 * r * math.cos(a), .262 * r * math.sin(a), z); g.tube([c(.08, 1.02), c(.17, 1.07), c(.27 if i % 2 == 0 else .21, 1.13)], V(.055, .04, .012) * s, 8, k=.02); g.ell(c(.285 if i % 2 == 0 else .225, 1.14), .026 * s, k=.004)
        g.disp(lambda p: fbm(p, 12, 3, 1) * .003, 'cr'); o = [g.mesh(name + '_helm', hbrass())]; je = PS(.006)
        for i in range(8): a = i * .7854 - 1.5708 + .3927; je.ell(K(.262 * math.cos(a), .29 * math.sin(a), .045), .032 * s, k=0)
        je.ell(K(0, -.292, .06), V(.045, .03, .055) * s, R, k=0); o.append(je.mesh(name + '_hband', crystal('#4aa0ff', .5, (.05, .3, 1)))); return o
    P = []
    def hairy(name, F, col, kind='stache', mood='gruff', seed=0, big=1.):
        o = [beard(name, F, F.s, fur('#5a1c08', '#e06a24', '#a83c12'), .3, 1.25, 5)]; Q = []
        for k, a in enumerate(np.linspace(.0, 3.1416, 9)): Q.append(strands(F.pts([(.14 * math.cos(a), .05 + .1 * math.sin(a), .29), (.235 * math.cos(a), .05 + .27 * math.sin(a), .14), (.25 * math.cos(a), .06 + .28 * math.sin(a), -.08), (.24 * math.cos(a), .08 + .28 * math.sin(a), -.3)]), V(.06, .075, .07, .012) * F.s, 260, k + 70))
        for x in (-.12, 0, .12): Q.append(strands(F.pts([(x, -.13, .25), (x, .02, .325), (x, .2, .27)]), V(.05, .07, .06) * F.s, 220, int(x * 50) + 90))
        o.append(curves(name + '_top_fh', np.concatenate(Q), .0055, fur('#5a1c08', '#d8622a', '#9a3810'))); return o
    gold = lambda *a, **k: hbrass()
    H = {'L': ('grip', (0, 0, 1), (0, 1, 0), .045), 'R': ('grip', ax, (-.6, .5, 0), .04)}
    o, d = with_(_h, dict(helm=crown, facehair=hairy), lambda: soldier_(n, J, 'gruff', H, 'ginger', 'beard', hs=hs, look=(0, -1, -.05), eyec='#3f86c8', nose=1.2, seed=4)); F = d['F']; q = d['q']; j = d['j']; B = d['B']
    for x in o:
        if '_paul' in x.name: x.data.materials[0] = hbrass()
        if x.name.startswith(n + '_tab'): x.data.materials[0] = hcloth('#e8dcc0', '#b8a880', 1., '#1c55c8')
    # cloak and collar
    c = flap(n + '_cape', [q(x_, .3 - .25 * abs(x_) ** 1.5, .27 - .12 * abs(x_)) for x_ in np.linspace(-.52, .52, 9)], (0, .24, -1), 1.32, hcloth(BLUE, BLUE2, .9, None, .1), 60, 60, .045, 3, .08, .018, 7, out=(0, 1, 0), curl=.06, taper=-.3); c['part'] = 'cape'; o.append(c)
    Q = []; rg = np.random.default_rng(3)
    for k, a in enumerate(np.linspace(-.95, 4.09, 26)): p = q(.36 * math.cos(a), .03 + .3 * math.sin(a), .29 + .03 * math.sin(a)); u = B @ nrm(V(math.cos(a), math.sin(a), .25)); Q.append(strands([p - u * .06 + V(0, 0, .03), p + u * .06 + V(0, 0, .04), p + u * .14 - V(0, 0, .05), p + u * .15 - V(0, 0, .17)], [.07, .09, .07, .012], 200, k + 200))
    m = curves(n + '_collar_fh', np.concatenate(Q), .0055, fur('#a8a090', '#fffaf0', '#e4dccc')); m['part'] = 'body'; o.append(m)
    cl = S(.007); cl.ell(q(0, -.37, .19), (.075, .035, .075), B, k=0); [cl.tube([q(s * .06, -.37, .2), q(s * .2, -.33, .24), q(s * .33, -.2, .27)], .02, 14) for s in (1, -1)]; m = cl.mesh(n + '_clasp', hbrass()); m['part'] = 'body'; o.append(m)
    # the hammer
    e = nrm(V(0, -1, 0) - ax * -ax[1]); sd = np.cross(ax, e); R = np.stack([e, ax, sd], 1); A = lambda x, y, z=0: hR + R @ V(x, y, z); w = S(.0085); w.tube([A(0, -.5), A(.0, .3), A(0, 1.0)], [.045, .04, .042], 20); w.disp(lambda p: fbm(p, 9, 3, 1) * .006, 'hs'); W = [w.mesh(n + 'w_hl', wood(2, '#7a4a28', '#3a2010'))]
    m = S(.0085); m.box(A(0, 1.02), (.33, .15, .15), R, rd=.03); [m.box(A(s * .3, 1.02), (.07, .19, .19), R, rd=.03, k=.02) for s in (1, -1)]; [m.dent([A(s * .2, 1.02 + y, z) for y, z in ((.2, .2), (.2, -.2), (-.2, -.2), (-.2, .2), (.2, .2))], .016, .02) for s in (1, -1)]; m.disp(lambda p: fbm(p, 6, 4, 2) * .012, 'hm'); W.append(m.mesh(n + 'w_bl', steel('#b4bac4', .06)))
    g = S(.0075); g.ell(A(0, -.52), .07, k=.01); [g.tor(A(0, y), ax, .05, .018) for y in (.16, .8, .84)]; g.box(A(0, 1.02), (.09, .175, .175), R, rd=.02); g.cone(A(0, 1.16), A(0, 1.36), .06, .008, k=.01); star(g, A(0, 1.02, .19), R, .1, .02); star(g, A(0, 1.02, -.19), R, .1, .02); W.append(g.mesh(n + 'w_gr', hbrass())); l = S(.006); l.cyl(A(0, -.18), A(0, .14), .05, .008); [l.tor(A(0, y), ax, .05, .008) for y in np.arange(-.16, .13, .035)]; W.append(l.mesh(n + 'w_grl', leather()))
    # and the breakfast
    c = hL + V(.0, -.2, .02); t = S(.007); t.cyl(c - V(0, 0, .17), c + V(0, 0, .16), .15, .015); t.cyl(c - V(0, 0, .1), c + V(0, 0, .3), .118, .01, m='s'); [t.dent([c + V(.155 * math.cos(a), .155 * math.sin(a), z) for z in (-.17, .17)], .008, .014) for a in np.arange(10) * .6283]; M_ = [t.mesh(n + 'm_mug', wood(2, '#a06a38', '#5a3418'))]
    g = S(.0065); [g.tor(c + V(0, 0, z), (0, 0, 1), .152, .02, sq=1.4) for z in (-.13, .12)]; g.tube([c + V(0, .14, .1), c + V(0, .25, .09), c + V(0, .25, -.08), c + V(0, .14, -.1)], .026, 20); M_.append(g.mesh(n + 'm_hoop', steel('#8a9099', .2))); fo = S(.009); rg = np.random.default_rng(5); [fo.ell(c + V(.08 * math.cos(a), .08 * math.sin(a), .17 + .03 * rg.random()), .06 + .02 * rg.random(), k=.02) for a in np.arange(7) * .9]; fo.ell(c + V(0, 0, .19), .08, k=.03); fo.ell(c + V(.13, -.07, .11), .045, k=.02); M_.append(fo.mesh(n + 'm_foam', shirt()))
    for x in W: x['part'] = 'weapon'
    for x in M_: x['part'] = 'mug'
    o = flat(o); tagparts(o); o += W + M_; T = place(o, pos, rt, sc); return o, dict(head=T(F.o), pivot=pivots(j, F, T))


marshal = split(_marshal)


def _ranger(pos=(0, 0, 0), rt=0., pose='rest', sc=1.):
    """Wren: the lanky build of the crossbowman in a sea-green cloak, a gilded bow and one enormous feather"""
    hc = _u.hcloth; gold = lambda: hbrass(); sea = lambda *a, **k: hc(*a, **k) if a or k else hc('#1f8f86', '#0d4a4c', 1., None, .1)
    o, i = with_(_u, dict(hcloth=sea, leather=lambda a='#1c4a9a', b='#0c2250', s=1.: leather('#2a5ab8', '#10265e', 1.6) if a in ('#a06a38',) else leather(a, b, s)), lambda: with_(_h, dict(blade=gold, hairm=lambda c: fur('#5a1c08', '#d8622a', '#9a3810')), lambda: _crossbow((0, 0, 0), 0., 'rest', 1.)))
    F = Fr((0, -.13, 1.86), eul(0), 1.2); L = 44; T = np.linspace(0, 1, L); mid = spl(F.pts([(.2, -.02, .26), (.3, .2, .5), (.3, .5, .62), (.24, .78, .5), (.2, .92, .3)]), L); D = np.gradient(mid, axis=0); D /= np.linalg.norm(D, axis=1)[:, None]; sd = np.cross(D, V(1, 0, .15)); sd /= np.linalg.norm(sd, axis=1)[:, None]
    wd = .15 * np.sin(np.pi * np.clip(T * .95 + .05, 0, 1)) ** .6; wd[T > .15] *= 1 + .12 * np.sin(T[T > .15] * 40); wd[T < .1] = .012; X = np.stack([mid - sd * wd[:, None], mid + V(.02, 0, .0), mid + sd * wd[:, None]], 1).reshape(-1, 3); fc = [(k * 3 + a, k * 3 + a + 1, k * 3 + a + 4, k * 3 + a + 3) for k in range(L - 1) for a in (0, 1)]
    x = mkmesh('rg_feather_hat', X, fc, hc('#ffc83c', '#e88a1c', 1., None, 0)); m = x.modifiers.new('s', 'SOLIDIFY'); m.thickness = .03; x['part'] = 'head'; s = S(.006); s.tube(mid, .016, raw=True); y = s.mesh('rg_quill_hat', hc('#f6efe0', '#d8c8a0', 1., None, 0)); y['part'] = 'head'; g = S(.006); g.ell(F(.21, -.05, .24), .05, k=0); z = g.mesh('rg_pin_hat', hbrass()); z['part'] = 'head'
    o = flat(o) + [x, y, z]; T_ = place(o, pos, rt, sc); return o, dict(head=T_(i['head']), pivot={k: T_(v) for k, v in i['pivot'].items()})


ranger = split(_ranger)
if __name__ == '__main__':
    _H = os.path.dirname(os.path.abspath(__file__)); import studio_min; studio_min.reset()
    sys.path.append(_H + '/../orcs'); import importlib.util as iu; sp = iu.spec_from_file_location('st', _H + '/../orcs/studio.py'); st = iu.module_from_spec(sp); sp.loader.exec_module(st)
    a = sys.argv[sys.argv.index('--') + 1:]; _h.HANDS = 1.25; out = a[0]
    for i, w in enumerate(a[1:]): globals()[w]((i * 2.1, 0, 0), 18.); print('MADE', w, flush=True)
    m = (len(a) - 2) * 1.05; st.studio((m, 0, 1.2), 3.2); st.cam((m, 0, 1.15), 9 + 2.4 * len(a), 22, 0, 60); st.HERE = os.path.dirname(out); st.shot(os.path.basename(out), 520 * (len(a) - 1), 760, 40)
