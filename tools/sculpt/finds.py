"""The gold mine and the things to find on the map. Metres of the game, front -Y, up Z, ground z = 0."""
from hcamp import *
import hcamp, units
from units import friar
from builds import catapult as whole_catapult, tg
T2 = 6.2832
C, SN = math.cos, math.sin


def paintm(name, a, b, rough=.7, dark='#1a120c', sc=3.):
    n = NT(name); c = n.mix(n.mr(n.noise(sc, 6, .65), .35, .68), h(b), h(a)); c = n.mix(n.mr(n.attr('cav'), .35, .95, .85, 0), c, h(dark)); c = n.mix(n.mr(n.new('ShaderNodeNewGeometry').outputs['Pointiness'], .52, .6, 0, .3), c, h('#f0e0c0')); return n.bsdf(c, rough, n.bump(n.noise(sc * 6, 5), .4, .015), spec=.35)


def stripem(name, a, b, k=9., patch='#c89a5a'):
    """canvas with painted stripes along u"""
    n = NT(name); u = n.attr('u'); s = n.ma('SINE', n.ma('MULTIPLY', u, k * T2)); c = n.mix(n.mr(s, -.12, .12), h(a), h(b)); c = n.mix(n.mr(n.noise(2.2, 6, .7), .5, .75, 0, .45), c, h('#8a6c48')); c = n.mix(n.mr(n.attr('t'), .8, 1.05, 0, .5), c, h('#4a3520'))
    return n.bsdf(c, .85, n.bump(n.noise(9, 5), .5, .015), spec=.2)


def sheet(name, P, mat, nu=60, nv=40, th=.03):
    """cloth over a surface P(u, t)"""
    U, W = np.meshgrid(np.linspace(0, 1, nu), np.linspace(0, 1, nv), indexing='ij'); X = np.array([P(u, t) for u, t in zip(U.ravel(), W.ravel())]); i, j = np.meshgrid(np.arange(nu - 1), np.arange(nv - 1), indexing='ij'); i = i.ravel(); j = j.ravel()
    o = mkmesh(name, X, np.stack([i * nv + j, (i + 1) * nv + j, (i + 1) * nv + j + 1, i * nv + j + 1], 1), mat, {'u': U.ravel(), 't': W.ravel()}); m = o.modifiers.new('s', 'SOLIDIFY'); m.thickness = th; m.offset = 0; return o


def coins(name, c, rx, ry, hh, n, seed=0, r=.075, flat_=0):
    """a heap: a smooth mound with coins lying all over it"""
    rg = np.random.default_rng(seed); c = V(c); b = S(.02); b.ell(c - V(0, 0, .04), (rx * .93, ry * .93, hh), k=0); b.op('i', lambda P: c[2] - .02 - P[..., 2], .0, sig='fl' + name); b.disp(lambda p: ridge(p, (7, 7, 7), 3, 3) * .03, 'cn'); it = []
    for i in range(n):
        a = rg.random() * T2; q = math.sqrt(rg.random()) * 1.08; z = hh * math.sqrt(max(0, 1 - q * q)); p = c + V(rx * q * C(a), ry * q * SN(a), z); N = nrm(V(C(a) * q / rx * hh, SN(a) * q / ry * hh, max(.35, z / hh)) + rg.normal(size=3) * .28); it.append((p, N))
    s = []
    for p, N in it: s.append((p, r * rg.uniform(.85, 1.15), N))
    VS = []; QS = []; k = 0; m = 12; an = np.arange(m) * T2 / m
    for p, r_, N in s:
        R = frame_to(N); ring = lambda q, z: p + (R @ np.stack([q * np.cos(an), q * np.sin(an), np.full(m, z)])).T
        for q, z in ((r_ * .02, -.014), (r_, -.014), (r_, .014), (r_ * .78, .014), (r_ * .74, .006), (r_ * .02, .006)): VS.append(ring(q, z))
        j = np.arange(m); j2 = (j + 1) % m
        for l in range(5): QS.append(k + np.stack([l * m + j, l * m + j2, (l + 1) * m + j2, (l + 1) * m + j], 1))
        k += 6 * m
    n_ = NT('coins'); g = n_.noise(9, 4); cm = n_.bsdf(n_.mix(g, h('#ffce3c'), h('#d8921c')), .3, metal=.8)
    return [b.mesh(name + '_heap', goldore(.5)), mkmesh(name + '_coin', np.vstack(VS), np.vstack(QS), cm, smooth=False)]


def box_chest(B, F, w=.55, d=.36, hh=.34, open_=70):
    """small iron-bound chest; the lid hangs open"""
    for q in (1, -1): B.bm.append((F(0, q * d, hh / 2), V(w, .045, hh / 2), F.R)); B.bm.append((F(q * w, 0, hh / 2), V(.045, d, hh / 2), F.R))
    B.bm.append((F(0, 0, .05), V(w, d, .04), F.R)); R = F.R @ rot('x', -open_); L = Fr(F(0, d, hh), R)
    for i in range(5): a = math.pi * (i + .5) / 5; B.bm.append((L(0, -d + d * C(a), .02 + .22 * SN(a)), V(w + .02, .13, .035), R @ rot('x', math.degrees(a) - 90)))
    for x in (-.32, .32):
        B.br.tube([L(x * w / .5, -d + (d + .03) * C(a), .02 + .27 * SN(a)) for a in np.linspace(0, math.pi, 12)], .04, raw=True, k=0)
        for q in (1, -1): B.br.box(F(x * w / .5, q * (d + .045), hh / 2), (.05, .02, hh / 2), F.R, rd=.01)
    B.br.box(F(0, -d - .06, hh - .06), (.09, .03, .09), F.R, rd=.02)


def wheel_(B, c, R, r, sp=8, gone=()):
    """cart wheel round the local x axis of R; `gone`: spokes that are missing"""
    F = Fr(c, R); k = 14
    for i in range(k): a = (i + .5) * T2 / k; B.bm.append((F(0, r * .88 * C(a), r * .88 * SN(a)), V(.055, math.pi * r * .9 / k * 1.05, .075), R @ rot('x', math.degrees(a) + 90)))
    for i in range(sp):
        if i in gone: continue
        a = i * T2 / sp; B.bm.append(beam(F(0, .06 * C(a), .06 * SN(a)), F(0, r * .84 * C(a), r * .84 * SN(a)), .075, .07, R[:, 0]))
    B.ir.cyl(F(-.06, 0, 0), F(.06, 0, 0), r + .02, .01, r - .035); B.ir.cyl(F(-.11, 0, 0), F(.13, 0, 0), .13 * max(r, .7) / .7, .03); B.br.ell(F(.14, 0, 0), .07, k=0)


# ------------------------------------------------------------------------------------------ the gold mine
def minerock():
    """no grass: the mine stands in five different lands"""
    n = NT('minerock'); g = n.noise(1.4, 8, .68); c = n.mix(n.mr(g, .35, .68), h('#5f564e'), h('#b09f86')); c = n.mix(n.mr(n.noise(.5, 4), .5, .7, 0, .6), c, h('#8f6c4a')); c = n.mix(n.ma('MULTIPLY', topmask(n, .55, .85), n.mr(n.noise(1.6, 6), .4, .6, 0, .75)), c, n.mix(n.noise(4, 5), h('#6c6236'), h('#8f8450'))); c = n.mix(n.mr(n.attr('cav'), .35, .95, .9, 0), c, h('#1c1512')); c = n.mix(n.mr(n.new('ShaderNodeNewGeometry').outputs['Pointiness'], .52, .6, 0, .5), c, h('#e2d4b4'))
    return n.bsdf(c, .85, n.bump(n.ma('ADD', n.noise(5, 8, .7), n.ma('MULTIPLY', n.noise(30, 5, .7), .4)), .7, .06), spec=.3)


def oreglow():
    n = NT('oreglow'); g = n.noise(5, 5, .6); c = n.mix(n.mr(g, .35, .65), h('#ffb218'), h('#ffe07a')); c = n.mix(n.mr(n.attr('cav'), .4, .95, .9, 0), c, h('#5a2c06')); return n.bsdf(c, .25, n.bump(g, .6, .03), metal=.8)


def gold_mine():
    import types, sys as _s
    if 'studio' not in _s.modules: m_ = types.ModuleType('studio'); m_.point = lambda *a, **k: None; _s.modules['studio'] = m_
    was = hcamp.earth, hcamp.grasson; hcamp.earth = minerock; hcamp.grasson = lambda *a, **k: mkmesh('mine_none', [(0, 2, 1), (.01, 2, 1), (0, 2, 1.01)], [(0, 1, 2)], minerock())
    try: o, i = hcamp.mine(light=False)
    finally: hcamp.earth, hcamp.grasson = was
    o = list({x.name: x for x in flat(o) if x.name not in ('mine_vein', 'mine_none')}.values()); [bpy.data.objects.remove(x) for x in list(bpy.data.objects) if x.name in ('mine_vein', 'mine_none')]; rk = next(x for x in o if x.name.startswith('mine_rock'))
    me = rk.data; N_ = len(me.vertices); X = np.zeros(N_ * 3, f32); me.vertices.foreach_get('co', X); X = X.reshape(-1, 3); Nn = X - V(0, 1.9, .3).astype(f32); Nn /= np.linalg.norm(Nn, axis=1)[:, None]
    rb = np.random.default_rng(17); cr = S(.03); own = lambda p: ((np.abs(p[:, 0]) > 1.75) | (p[:, 2] > 3.3) | (p[:, 1] > 1.7)) * 1.; at = []
    for p, n_ in zip(*scatter(rk, 2500, 31, own)):                        # angular boulders all over the hill, none in front of the door
        if len(at) >= 95: break
        if any(np.linalg.norm(p - q) < .58 for q in at): continue
        at.append(p); z = rb.uniform(.36, .72); cr.box(p - n_ * z * .12, V(z, z * rb.uniform(.6, .9), z * rb.uniform(.5, .75)), eul(rb.normal() * 16, rb.normal() * 16, rb.uniform(0, 180)), rd=.03, k=.0)
    cr.disp(lambda p: np.round(vn(p, (1.3, 1.3, 2.), 5) * 3) / 3 * .1 + fbm(p, 4, 5, 3) * .03 - .09 * np.clip(1 - np.abs(vn(p, (1.6, 1.6, 1.), 12)) / .07, 0, 1), 'crag'); cg = cr.mesh('mine_crag', rk.data.materials[0], (.06, .22)); o.append(cg)
    from mathutils.bvhtree import BVHTree
    dg = bpy.context.evaluated_depsgraph_get(); trees = [BVHTree.FromObject(x, dg) for x in (rk, cg)]; mid = V(0, 1.6, .5)
    def lay(p, up=0.):                                                   # from outside towards the middle of the hill: the first rock that is met
        d = nrm(V(p) - mid); h_ = [t.ray_cast(tuple(mid + d * 9), tuple(-d)) for t in trees]; h_ = [x for x in h_ if x[0] is not None]
        if not h_: return V(p)
        x = min(h_, key=lambda x: x[3]); return V(x[0]) + d * up
    # seams: fat crooked bands of gold that stand out of the rock, and crystals of it breaking through on top
    rg = np.random.default_rng(4); v = S(.017); P, N = scatter(rk, 400, 12, lambda p: ((np.abs(p[:, 0]) > 1.55) | (p[:, 2] > 3.1)) * (p[:, 2] > .35) * (p[:, 1] < 2.6) * 1.); used = []
    for p, n_ in zip(P, N):
        if len(used) >= 17: break
        if n_[1] > .35 or any(np.linalg.norm(p - q) < .95 for q in used): continue
        used.append(p); t = nrm(np.cross(n_, rg.normal(size=3))); L = rg.uniform(.35, .7); w = np.cross(n_, t); Q = [lay(p + t * L * k + w * rg.normal() * .16, -.02) for k in (-1, -.6, -.2, .2, .6, 1)]; v.tube(Q, [.04, .13, .16, .14, .15, .04], 16, k=.03)
        for k in range(4): z = rg.uniform(.15, .3); q = lay(p + t * rg.uniform(-.6, .6) * L + w * rg.normal() * .08); v.box(q + n_ * z * .35, V(z * .55, z * .55, z), frame_to(nrm(n_ + rg.normal(size=3) * .45)), rd=z * .08, k=.01)
    for k in range(26): z = rg.uniform(.08, .16); a = rg.uniform(-2.7, -.45); v.box((3.0 * C(a) * rg.uniform(.75, 1.05), -.7 + 1.7 * SN(a) * rg.uniform(.7, 1.1), z * .5), V(z, z * .8, z * .7), eul(*rg.uniform(0, 360, 3)), rd=z * .3)
    v.disp(lambda p: ridge(p, (6, 6, 6), 3, 3) * .02, 'seam'); o.append(v.mesh('mine_seam', oreglow(), (.03, .1)))
    [x.__setitem__('part', 'body') for x in o]; return place_(o, V(0, -.72, 0), .84), dict(lamp=V(0, .1, 1.5))


def place_(o, at, s): bpy.context.view_layer.update(); group(o, at, None, s); bpy.context.view_layer.update(); return o


# ------------------------------------------------------------------------------------------ merchant
def mule(at=(0, 0, 0), rt=0., s=1.):
    """sits down and will not move another step. parts mule, mulehead"""
    b = S(.013); z = V(0, .55, .42); b.ell(z, (.42, .44, .42), k=.1); b.cone(z + V(0, -.05, .15), (0, -.12, .95), .4, .33, k=.15); b.ell((0, -.2, .98), (.3, .3, .34), k=.12); b.cone((0, -.22, 1.1), (0, -.42, 1.52), .24, .19, k=.12)
    for q in (1, -1):
        b.cone((q * .2, -.3, .95), (q * .24, -.42, .5), .13, .085, k=.06); b.cone((q * .24, -.42, .5), (q * .24, -.46, .12), .085, .08, k=.03); b.ell((q * .36, .42, .32), (.17, .33, .25), rot('z', q * -14), k=.08); b.cone((q * .44, .2, .16), (q * .5, -.22, .13), .1, .08, k=.05)
    b.mask('muz', f_ell((0, -.2, .75), (.24, .3, .3)), .08); b.disp(lambda p: fbm(p, 5, 4, 3) * .02, 'mu')
    f = S(.011); H = Fr((0, -.5, 1.62), rot('x', 24)); f.ell(H(0, 0, .04), (.215, .25, .22), H.R, k=0); f.cone(H(0, -.1, 0), H(0, -.52, -.12), .19, .15, k=.08); f.ell(H(0, -.58, -.14), (.185, .15, .145), H.R, k=.06); f.ell(H(0, -.56, -.28), (.13, .13, .07), H.R, k=.04)
    for q in (1, -1):
        f.ell(H(q * .07, -.72, -.1), (.035, .03, .045), H.R, k=.015, m='s'); f.tube([H(q * .12, .1, .2), H(q * .2, .16, .5), H(q * (.27 if q > 0 else .44), .13, .78 if q > 0 else .56)], [.07, .115, .03], 14, k=.04); f.tube([H(q * .13, .05, .24), H(q * .21, .1, .5), H(q * (.27 if q > 0 else .42), .08, .72 if q > 0 else .54)], [.02, .06, .015], 12, k=.02, m='s'); f.tube([H(q * .13, -.17, .17), H(q * .19, -.13, .18), H(q * .21, -.04, .13)], .045, 8, k=.02)
    f.dent([H(-.15, -.62, -.23), H(0, -.73, -.22), H(.15, -.62, -.23)], .015, .03); f.mask('muz', f_ell(H(0, -.62, -.18), (.24, .2, .22)), .05); f.disp(lambda p: fbm(p, 6, 4, 3) * .012, 'mh')
    n = NT('mulehide'); c = n.mix(n.mr(n.noise(3, 6, .65), .35, .68), h('#6b5342'), h('#94785e')); c = n.mix(n.attr('muz'), c, h('#e6d6bc')); c = n.mix(n.mr(n.attr('cav'), .35, .95, .85, 0), c, h('#20150f')); hm = n.bsdf(c, .75, n.bump(n.noise(30, 5, .7), .6, .015), spec=.3, sheen=.4); o = [b.mesh('mu_body', hm)]; hd = [f.mesh('mu_headm', hm)]
    k = S(.012); [k.cone((q * .24, -.47, .0), (q * .24, -.46, .15), .115, .09, k=0) for q in (1, -1)]; [k.cone((q * .52, -.3, .14), (q * .5, -.16, .13), .12, .09, k=0) for q in (1, -1)]; o.append(k.mesh('mu_hoof', paintm('hoof', '#3c332c', '#1c1714')))
    m = S(.013); [m.ell(H(0, .12 - .02 * i, .22 - .1 * i) + V(0, .1 + .04 * i, -.02), (.05, .13, .12), rot('x', 30), k=.02) for i in range(5)]; m.tube([(0, .95, .4), (0, 1.15, .22), (.16, 1.28, .06)], [.05, .06, .1], 12); m.disp(lambda p: ridge(p, (16, 5, 5), 3, 2) * .02, 'mn'); o.append(m.mesh('mu_mane', paintm('mane', '#33251c', '#17100b')))
    e = S(.006); [e.ell(H(q * .155, -.135, .1), .062, k=0) for q in (1, -1)]; hd.append(e.mesh('mu_eyew', NT('ew').bsdf(h('#f4ecd8'), .25))); p_ = S(.005); [p_.ell(H(q * .185, -.185, .085), .032, k=0) for q in (1, -1)]; hd.append(p_.mesh('mu_eyeb', NT('eb').bsdf((.01, .008, .006), .12)))
    # collar, reins, and his master's old hat
    r = S(.014); r.tor((0, -.33, 1.2), nrm(V(0, -.55, .75)), .27, .075); o.append(r.mesh('mu_collar', leather('#8a2f24', '#4a1410', 1.))); bl = S(.01); bl.ell((0, -.62, .98), (.075, .06, .085), k=0); o.append(bl.mesh('mu_bell', hbrass())); hd += strawhat('mu', Fr(H(0, .02, .02), H.R @ rot('x', 12), .95))
    rp = tubemesh('mu_rein', [np.array(spl([H(q * .17, -.45, -.1), (q * .34, -.35, 1.2), (q * .4, .4, .85)], 14)) for q in (1, -1)], [.022] * 2, leather('#3a2216', '#1a0e08', 1.), 6); o.append(rp)
    tg(o, 'body'); tg(hd, 'mulehead'); o = flat(o + hd); place(o, at, rt, s); return o, V(at) + rot('z', rt) @ (H(0, .1, -.12) * s)


def merchant():
    B = Build('mer', 3); rg = B.rg; o = B.o; X0 = .75; Y0 = .75; cw, cl, z0 = .78, 1.55, .82         # wagon: half width (y), half length (x), floor
    B.bm.append((V(X0, Y0, z0), V(cl, cw, .06), None))
    for i in range(3): z = z0 + .13 + i * .21; B.bm.append((V(X0, Y0 + cw + .02 * i, z), V(cl, .035, .095), None)); [B.bm.append((V(X0 + q * (cl + .02 * i), Y0, z), V(.035, cw, .095), None)) for q in (1, -1)]
    B.bm.append((V(X0, Y0 - cw, z0 + .12), V(cl, .035, .09), None))
    for x in (-1, 1): [B.bm.append(beam((X0 + x * cl, Y0 + q * cw, z0 - .05), (X0 + x * cl * 1.02, Y0 + q * cw * 1.06, z0 + .9), .11, .11)) for q in (1, -1)]
    for x in (-.95, .95): B.bm.append(beam((X0 + x, Y0 - cw - .16, .52), (X0 + x, Y0 + cw + .16, .52), .13, .13)); [wheel_(B, V(X0 + x, Y0 + q * (cw + .2), .52), rot('z', 90 * (-q)) @ rot('x', x * 20), .52) for q in (1, -1)]
    # a canvas top, striped plum and cream, sagging between its hoops, rolled up on the shop side
    def P(u, t):
        x = -cl * 1.12 + 2 * cl * 1.12 * u; a = math.radians(-12 + 168 * t); sag = .07 * abs(SN(u * math.pi * 4)); k = 1 - .04 * abs(2 * u - 1) ** 3; return V(X0 + x * (1 + .03 * SN(a)), Y0 + (cw + .16 - sag) * C(a) * k, z0 + .52 + (1.18 - sag) * max(SN(a), -.3) * k + .05 * (2 * u - 1) ** 2)
    can = stripem('canvas', '#7a2458', '#efe0bd', 6.); o.append(sheet('mer_top', P, can, 80, 40, .05)); o.append(tubemesh('mer_roll', [np.array([P(u, 1.0) + V(0, -.02, -.02) for u in np.linspace(0, 1, 30)])], [.085], can, 10)); o.append(tubemesh('mer_hem', [np.array([P(e, t) for t in np.linspace(0, 1, 30)]) for e in (0, 1)], [.055] * 2, paintm('hem', '#e0a838', '#9a6a1c'), 8))
    # scalloped awning over the counter
    def A(u, t): x = -cl * .98 + 2 * cl * .98 * u; return V(X0 + x, Y0 - cw - .12 - .62 * t, z0 + 1.13 - .3 * t - .16 * max(0, t - .82) / .18 * (.55 + .45 * abs(SN(u * math.pi * 8))) - .04 * SN(t * 3.1))
    o.append(sheet('mer_awn', A, can, 90, 24, .04)); [B.bm.append(beam((X0 + q * cl * .95, Y0 - cw - .72, 0), (X0 + q * cl * .95, Y0 - cw - .66, z0 + .9), .07, .07)) for q in (1, -1)]
    # the counter: everything for the road, some of it stolen
    B.bm.append((V(X0, Y0 - cw - .2, z0 + .2), V(cl * .97, .24, .035), None)); pot = [('#3fae4a', '#1c5a22'), ('#c0392b', '#5a1210'), ('#3a7ad8', '#12306a'), ('#a050c8', '#43185a')]; cz = z0 + .235; cy = Y0 - cw - .24
    for i, x in enumerate((-1.25, -1.0, -.76)):
        b = S(.008); c = V(X0 + x, cy, cz); b.ell(c + V(0, 0, .12), (.1, .1, .12), k=0); b.cone(c + V(0, 0, .2), c + V(0, 0, .33), .045, .035, k=.03); b.tor(c + V(0, 0, .33), (0, 0, 1), .04, .016); n = NT('pot%d' % i); c_ = n.mix(n.mr(n.attr('cav'), .3, .95, .7, 0), h(pot[i][0]), h(pot[i][1])); o.append(b.mesh('mer_pot%d' % i, n.bsdf(c_, .15, em=c_, ems=.9))); B.bm.append((c + V(0, 0, .37), V(.03, .03, .04), None))
    ch = S(.012); ch.cyl((X0 - .35, cy, cz), (X0 - .35, cy, cz + .16), .21, .03); ch.op('s', f_box((X0 - .22, cy - .16, cz + .1), (.14, .14, .3), rot('z', 25), .01), .01, sig='cheese'); [ch.ell((X0 - .35 + .2 * C(a), cy + .2 * SN(a), cz + .08), .035, k=.01, m='s') for a in (2.2, 2.9, 3.7, 4.1)]; o.append(ch.mesh('mer_cheese', paintm('cheese', '#f0c040', '#d89a28', .6, '#8a4a10')))
    hl = S(.009); c = V(X0 + .2, cy, cz); hl.ell(c + V(0, 0, .1), (.18, .2, .2), k=0); hl.op('i', lambda P: c[2] + .02 - P[..., 2], 0, sig='hl'); hl.tor(c + V(0, 0, .04), (0, 0, 1), .2, .028); hl.tube([c + V(0, -.2, .08), c + V(0, 0, .31), c + V(0, .2, .08)], .025, 14); o.append(hl.mesh('mer_helm', steel()))
    for i, x in enumerate((.62, .86, 1.1)): B.st.append((V(X0 + x, cy, cz + .06), V(.1, .15, .05), rot('z', 12 * i))); B.bl.append((V(X0 + x, cy, cz + .15), V(.09, .14, .035), rot('z', -9 * i)))
    # pans and a lute under the roof edge, sacks and a barrel by the wheels
    for x, r in ((-1.3, .13), (1.28, .16)): B.ir.cyl((X0 + x, Y0 - cw - .7, z0 + .5), (X0 + x, Y0 - cw - .64, z0 + .5), r, .015); B.ir.tube([(X0 + x, Y0 - cw - .67, z0 + .6), (X0 + x, Y0 - cw - .67, z0 + .85)], .022, 4, k=0)
    sk = S(.014); [(sk.ell((x, y, .22), (.27, .24, .25), k=0), sk.cone((x, y, .4), (x + .03, y, .56), .09, .13, k=.05)) for x, y in ((2.55, .55), (2.62, 1.05))]; sk.disp(lambda p: fbm(p, 5, 4, 3) * .03, 'sk'); o.append(sk.mesh('mer_sack', burlap()))
    # his rug, with the three best pieces on it
    rugc = V(.95, -1.32, .02); n = NT('rug'); u, v_ = n.attr('u'), n.attr('t'); e = n.ma('MINIMUM', n.ma('MINIMUM', u, n.ma('SUBTRACT', 1, u)), n.ma('MINIMUM', v_, n.ma('SUBTRACT', 1, v_))); d = n.ma('ADD', n.ma('ABSOLUTE', n.ma('SUBTRACT', u, .5)), n.ma('MULTIPLY', n.ma('ABSOLUTE', n.ma('SUBTRACT', v_, .5)), .7)); c = n.mix(n.mr(n.ma('SINE', n.ma('MULTIPLY', d, 42)), -.2, .2), h('#b02c2c'), h('#1f4f7c')); c = n.mix(n.mr(d, .13, .12), c, h('#f0b83c')); c = n.mix(n.mr(e, .075, .07), c, h('#f0dfb4')); c = n.mix(n.mr(e, .035, .03), c, h('#7c1f2c'))
    o.append(sheet('mer_rug', lambda u, t: rugc + rot('z', -5) @ V(-1.05 + 2.1 * u, -.5 + 1.0 * t, .035 + .015 * SN(u * 9 + t * 5)), n.bsdf(c, .9, n.bump(n.noise(40, 4), .5, .01)), 60, 34, .04)); o.append(tubemesh('mer_tas', [np.array([rugc + rot('z', -5) @ V(q * 1.05, -.48 + .096 * i, .04), rugc + rot('z', -5) @ V(q * 1.2, -.48 + .096 * i + .02 * SN(i * 3), .02)]) for q in (1, -1) for i in range(11)], [.022] * 22, shirt(), 6))
    box_chest(B, Fr((.35, -1.3, .06), rot('z', 12)), .26, .18, .2, 75); gm = S(.008); gm.ell((1.0, -1.36, .22), .15, k=0); gn = NT('orb'); o.append(gm.mesh('mer_orb', gn.bsdf((.2, .5, .9), .08, em=(.12, .5, 1), ems=1.1))); B.br.tor((1.0, -1.36, .09), (0, 0, 1), .1, .03); B.bm.append((V(1.6, -1.35, .09), V(.2, .16, .035), rot('z', 20))); o += sword('mer_sw', V(1.42, -1.3, .16), nrm(V(1, -.12, .02)), V(0, 1, 0), .62)
    B.lantern((X0 - cl - .12, Y0 - cw - .55, z0 + .78)); B.br.ell((X0 - cl * 1.14, Y0, z0 + 1.72), .09, k=0); B.br.ell((X0 + cl * 1.14, Y0, z0 + 1.72), .09, k=0)
    # the shafts lie on the ground, the mule has other plans
    [B.bm.append(beam((X0 - cl, Y0 + q * .3, .55), (X0 - cl - 1.35, Y0 + q * .42, .2), .09, .09)) for q in (1, -1)]
    m, neck = mule((-2.05, .5, 0), 24., .98); o += m
    # the man himself: a friar's figure in better cloth
    units.P_[0] = 'body'; f, i = friar(); keep_ = []; plum = hcloth('#1f7a68', '#0c3a34', 1., None, .1); gold = hcloth('#e8b040', '#a8701c', 1., None, .1)
    for x in f:
        if 'weapon' in x['part'] or '_wpn' in x.name or '_fh' in x.name: bpy.data.objects.remove(x); continue
        if '_robe' in x.name: x.data.materials[0] = plum
        if '_sash' in x.name or '_knot' in x.name or '_end' in x.name or '_stole' in x.name: x.data.materials[0] = gold
        keep_.append(x)
    F = Fr(i['head'], np.eye(3), 1.34); keep_ += facehair('mer', F, 'ginger', 'curl', 'gruff', 3, 1.25); ht = S(.011); G = Fr(F(0, .06, .13), rot('x', -20) @ rot('y', -8), 1.34)
    ht.cyl(G(0, 0, -.015), G(0, 0, .015), .5, .015); ht.op('d', f_tube([G(.36 * C(a), .36 * SN(a), 0) for a in np.linspace(0, T2, 30)], .01), .05, .0, sig='x'); ht.cone(G(0, 0, 0), G(.05, .06, .3), .31, .2, k=.05); ht.ell(G(.1, .1, .36), (.17, .17, .1), G.R, k=.06); ht.disp(lambda p: fbm(p, 4, 4, 3) * .03, 'fh'); keep_.append(ht.mesh('mer_hat', hcloth('#7a2458', '#3c0f2a', 1., None, .1))); bd = S(.009); bd.tor(G(.01, .01, .07), G.R[:, 2], .3, .04); keep_.append(bd.mesh('mer_hatb', gold))
    fe = S(.009); fe.tube([G(-.28, .02, .1), G(-.42, .14, .38), G(-.36, .4, .55), G(-.2, .62, .5)], [.03, .1, .085, .02], 24); fe.disp(lambda p: ridge(p, (14, 14, 14), 3, 2) * .02, 'fe'); keep_.append(fe.mesh('mer_feather', paintm('feather', '#f4e8d0', '#e0b050')))
    keep_ = flat(keep_)
    for x in keep_: x['part'] = 'man'
    place(keep_, (-.75, -1.12, 0), 12., .72); tg(o, 'body'); o += keep_; B.done(1.8); tg(B.o, 'body'); o = list({x.name: x for x in flat(o + B.o)}.values()); [x.__setitem__('part', 'body') for x in o if 'part' not in x]
    return o, dict(man=V(-.75, -1.12, 0), neck=neck)


# ------------------------------------------------------------------------------------------ shrine
def shrine():
    B = Build('shr', 8); rg = B.rg; o = B.o; s = S(.02)
    s.ell((0, .35, 1.25), (1.28, .92, 1.35), k=0); s.ell((0, .3, 2.15), (1.05, .8, .72), k=.3); s.box((0, .3, .35), (1.42, .95, .42), rd=.2, k=.25)
    for q in (1, -1): s.ell((q * 1.22, .35, 1.75), (.24, .3, .42), rot('y', q * 12), k=.12); s.ell((q * .52, -.42, 1.35), (.36, .24, .3), k=.15); s.tube([(q * .95, -.32, 2.16), (q * .52, -.58, 2.36), (q * .1, -.56, 2.16)], [.13, .17, .13], 14, k=.08); s.ell((q * .5, -.48, 1.96), (.31, .22, .235), k=.03, m='s'); s.tor((q * 1.28, .1, 1.7), (1, -.3, 0), .15, .04, k=.05, m='s')
    s.tube([(0, -.45, 2.3), (0, -.72, 1.95), (0, -.84, 1.68)], [.14, .17, .23], 14, k=.1); [s.ell((q * .15, -.86, 1.6), .08, k=.03, m='s') for q in (1, -1)]
    s.ell((0, -.5, .93), (.8, .75, .47), k=.06, m='s'); s.tube([(-.86, -.35, .98), (-.55, -.62, 1.38), (0, -.68, 1.46), (.55, -.62, 1.38), (.86, -.35, .98), (.6, -.62, .5), (0, -.72, .42), (-.6, -.62, .5), (-.86, -.35, .98)], .1, 60, k=.08)
    for a, b_ in (((-.75, .1, 2.85), (.1, -.35, 2.62)), ((.9, -.25, 2.5), (.6, -.45, 1.2)), ((-.95, -.2, 1.4), (-.7, -.4, .3))): s.dent([a, (V(a) + V(b_)) / 2 + V(.12, -.1, .05), b_], .03, .05)
    s.disp(lambda p: (np.abs(vn(p, (2.2, 2.2, 2.2), 8)) * .12 - .05) + fbm(p, 4, 5, 3) * .035, 'shr'); st = rock('#8f8a92', '#55505c', .55, .1); o.append(s.mesh('shr_face', st, (.06, .25)))
    # teeth like gravestones, a tongue with the last offering, a hungry glow behind it
    for i, x in enumerate(np.linspace(-.6, .6, 7)): L = (.2, .27, .24, .3, .22, .28, .2)[i]; B.st.append((V(x, -.66 + .3 * x * x, 1.36 - .22 * x * x - L * .5), V(.085, .075, L * .62), rot('y', x * 12)))
    for i, x in enumerate(np.linspace(-.55, .55, 5)):
        if i != 1: B.st.append((V(x, -.7 + .3 * x * x, .56 + .2 * x * x), V(.1, .08, .13), rot('y', -x * 14)))
    g = S(.02); g.ell((0, .02, .95), (.74, .12, .42), k=0); n = NT('maw'); ge = n.noise(2.2, 4); o.append(g.mesh('shr_maw', n.bsdf((.1, .02, .1), .8, em=n.mix(ge, (.62, .16, .95), (1, .42, .7)), ems=1.4)))
    t = S(.014); t.tube([(0, -.1, .62), (0, -.6, .64), (0, -.98, .5), (0, -1.16, .3)], [.3, .33, .3, .2], 24, k=.02); t.dent([(0, -.3, .95), (0, -.8, .9), (0, -1.2, .52)], .05, .06); t.disp(lambda p: fbm(p, 7, 3, 2) * .012, 'to'); o.append(t.mesh('shr_tongue', paintm('tongue', '#c0587a', '#7a2a4a', .45, '#30101e'))); o += coins('shr_au', (0, -.72, .9), .24, .2, .1, 26, 2, .06)
    # eyes: the lids are a part of their own, so that one can open
    e = S(.01); [e.ell((q * .5, -.49, 1.96), (.235, .145, .175), k=0) for q in (1, -1)]; n = NT('shreye'); px = n.new('ShaderNodeSeparateXYZ'); n.put(px.inputs[0], n.obj()); ax = n.ma('ABSOLUTE', n.ma('SUBTRACT', n.ma('ABSOLUTE', px.outputs[0]), .47)); az = n.ma('SUBTRACT', px.outputs[2], 1.95); r_ = n.ma('SQRT', n.ma('ADD', n.ma('MULTIPLY', ax, ax), n.ma('MULTIPLY', az, az))); cc = n.mix(n.mr(r_, .1, .115), h('#120818'), (1, .72, .2)); o.append(e.mesh('shr_eyes', n.bsdf(cc, .2, em=cc, ems=1.1)))
    for q, nm in ((1, 'lidl'), (-1, 'lidr')):
        l = S(.011); l.ell((q * .5, -.5, 1.96), (.285, .215, .225), k=0); l.ell((q * .5, -.5, 1.96), (.245, .165, .185), k=0, m='s'); l.op('i', lambda P: P[..., 1] + .5, .01, sig='lid'); l.op('i', lambda P: 1.83 - P[..., 2], .01, sig='lidz'); l.disp(lambda p: fbm(p, 6, 4, 2) * .015, 'li'); x = l.mesh('shr_' + nm, rock('#a29ca6', '#625c6a', .2, .1)); x['part'] = nm; o.append(x)
    # napkin, spoon and fork
    nap = stripem('napkin', '#f2e8d2', '#c03a34', 5.); o.append(sheet('shr_nap', lambda u, t: V((-.62 + 1.24 * u) * (1 - .55 * t), -1.0 - .22 * SN(t * 1.5) - .05 * SN(u * 12) * t - .1 * (1 - (2 * u - 1) ** 2) * 1.2, .5 - .5 * t + .06 * (2 * u - 1) ** 2), nap, 50, 24, .03))
    w = S(.012); w.tube([(1.62, -.5, 0), (1.6, -.48, 1.55)], [.05, .06], 8); w.ell((1.6, -.48, 1.85), (.2, .07, .29), k=.05); w.ell((1.6, -.57, 1.87), (.15, .07, .23), k=.02, m='s'); w.tube([(-1.62, -.5, 0), (-1.6, -.48, 1.5)], [.05, .06], 8); w.box((-1.6, -.48, 1.62), (.2, .045, .07), rd=.03, k=.04); [w.cone((-1.6 + x, -.48, 1.62), (-1.6 + x, -.48, 2.1), .045, .02, k=.02) for x in (-.16, 0, .16)]; w.disp(lambda p: fbm(p, (12, 12, 3), 3, 1) * .01, 'spn'); o.append(w.mesh('shr_spoon', wood(2)))
    # candles on its head, and the boots of earlier guests
    cd = S(.011); fl = S(.01); wx = []
    for x, y, L, r in ((-.42, .1, .42, .1), (-.1, -.02, .3, .12), (.22, .18, .55, .09), (.55, .05, .28, .1), (-1.2, -.75, .3, .1), (1.18, -.85, .24, .11)):
        z = 0 if y < -.5 else 2.86 - .35 * x * x - .1 * y; z = z - .08; cd.cone((x, y, z), (x, y, z + L), r * 1.05, r, k=0); [cd.tube([(x + r * C(a), y + r * SN(a), z + L), (x + r * 1.1 * C(a), y + r * 1.1 * SN(a), z + L * .4)], [.03, .04], 5, k=.03) for a in (.4, 2.5, 4.4)]; fl.cone((x, y, z + L + .08), (x + .02, y, z + L + .3), .065, .008, k=0); wx.append((x, y, z))
    o.append(cd.mesh('shr_wax', paintm('wax', '#f0e2c0', '#cfb47c', .5, '#8a6a38'))); n = NT('cflame'); o.append(fl.mesh('shr_fl', n.bsdf((.2, .1, 0), .5, em=(1, .55, .1), ems=1.8)))
    bt = S(.011)
    for k, (x, y, a) in enumerate(((.95, -1.42, 8), (1.42, -1.3, 24), (-1.0, -1.45, -14))):
        for q in (1, -1): D = Fr((x + q * .11 * C(math.radians(a)), y + q * .11 * SN(math.radians(a)), 0), rot('z', a), 1.); bt.cone(D(0, .04, .06), D(0, .05, .36), .085, .095, k=0); bt.ell(D(0, -.06, .07), (.085, .17, .075), D.R, k=.04); bt.cyl(D(0, .05, .3), D(0, .05, .5), .072, .01, m='s'); bt.tor(D(0, .05, .37), (0, 0, 1), .085, .022)
    bt.op('i', lambda P: -P[..., 2] + .005, 0, sig='bz'); o.append(bt.mesh('shr_boots', leather('#6a4226', '#2e1a0e', 1.5)))
    for i in range(13): a = i * T2 / 13 + .1; B.st.append((V(1.75 * C(a), .1 + 1.45 * SN(a), .05), V(.3, .22, .09), rot('z', math.degrees(a) + 90 + rg.normal() * 9)))
    B.done(1.5); o = flat(o); tg(o, 'body'); return o, dict(lidl=V(.5, -.5, 1.96), lidr=V(-.5, -.5, 1.96))


# ------------------------------------------------------------------------------------------ cages
def lock_(B, p, s=1.):
    p = V(p); B.br.box(p, V(.15, .07, .15) * s, rd=.03 * s); B.ir.tube([p + V(-.09, 0, .12) * s, p + V(-.09, 0, .27) * s, p + V(0, 0, .34) * s, p + V(.09, 0, .27) * s, p + V(.09, 0, .12) * s], .03 * s, 14, k=0); B.ir.ell(p + V(0, -.075, .02) * s, V(.03, .02, .03) * s, k=0); B.ir.box(p + V(0, -.075, -.03) * s, V(.012, .02, .05) * s, rd=.005)


def cage_ogre():
    """timber and iron, far too small for its guest. The key hangs outside, just out of reach. Inside is free: 2.7 x 2.5 x 3.0"""
    B = Build('cgo', 12); rg = B.rg; o = B.o; X, Y, H = 1.55, 1.4, 3.05
    for i in range(9): B.bm.append((V(-X + (i + .5) * 2 * X / 9, 0, .16), V(X / 9 * .95, Y + .12, .07), rot('z', rg.normal() * .8)))
    for q in (1, -1): B.bm.append(beam((-X - .25, q * Y, .08), (X + .25, q * Y, .08), .2, .2, (0, 0, 1)))
    for x in (1, -1):
        for y in (1, -1): B.bm.append(beam((x * X, y * Y, 0), (x * (X - .04), y * (Y - .04), H + rg.uniform(.05, .35)), .25, .25)); B.ir.tor((x * X, y * Y, H - .1), (0, 0, 1), .19, .045, sq=1.6); B.ir.tor((x * X, y * Y, .5), (0, 0, 1), .19, .045, sq=1.6)
    for z in (.35, H - .02): [B.bm.append(beam((-X - .2, q * Y, z), (X + .2, q * Y, z + rg.normal() * .04), .19, .17, (0, 0, 1))) for q in (1, -1)]; [B.bm.append(beam((q * X, -Y - .2, z + .02), (q * X, Y + .2, z), .19, .17, (0, 0, 1))) for q in (1, -1)]
    # bars, the two in the middle bent apart: he has tried
    for q in (1, -1):
        for i in range(6): x = -X + (i + 1) * 2 * X / 7; k = (x / abs(x)) * .16 * max(0, 1 - abs(x) / .7) if q < 0 else 0; B.ir.tube([(x, q * Y, .35), (x + k, q * Y - (.08 if k else 0), 1.6), (x, q * Y, H)], .055, 16, k=0)
        for i in range(5): y = -Y + (i + 1) * 2 * Y / 6; B.ir.tube([(q * X, y, .35), (q * X, y, H)], .055, 4, k=0)
    for y in (-.75, 0, .75): B.bm.append(beam((-X, y, H + .08), (X, y, H + .1), .12, .1, (0, 0, 1)))
    for i in range(5): x = -X * .8 + i * X * .4; B.ir.tube([(x, -Y, H + .1), (x, Y, H + .1)], .045, 4, k=0)
    lock_(B, (.95, -Y - .2, 1.35), 1.9); B.ir.box((.95, -Y - .08, 1.4), (.45, .03, .07), rd=.01)
    B.bm.append(beam((2.25, -Y - .15, 0), (2.2, -Y - .1, 1.75), .17, .17)); B.ir.tube([(2.2, -Y - .2, 1.55), (2.2, -Y - .34, 1.52), (2.2, -Y - .34, 1.6)], .025, 6, k=0); kc = V(2.2, -Y - .33, 1.18); B.br.tor(kc + V(0, 0, .25), (0, 1, 0), .12, .032); B.br.tube([kc + V(0, 0, .14), kc - V(0, 0, .32)], .032, 4, k=0); B.br.box(kc + V(.09, 0, -.27), (.09, .02, .04), rd=.01); B.br.box(kc + V(.07, 0, -.15), (.07, .02, .035), rd=.01)
    # tally of days cut in a post board, bowl with a bone
    B.bm.append((V(-1.0, -Y - .13, .62), V(.4, .03, .24), rot('y', 5))); ty = [(-1.25 + .1 * i, i) for i in range(4)]; tl = [np.array([(x, -Y - .175, .5), (x + .02, -Y - .175, .74)]) for x, _ in ty] + [np.array([(-1.3, -Y - .175, .53), (-.88, -Y - .175, .71)])] + [np.array([(-.75 + .1 * i, -Y - .175, .5), (-.73 + .1 * i, -Y - .175, .74)]) for i in range(2)]; o.append(tubemesh('cgo_tally', tl, [.017] * len(tl), paintm('chalk', '#f2ead8', '#d8ccb0'), 6))
    bw = S(.012); c = V(-1.75, -1.75, .0); bw.cone(c, c + V(0, 0, .2), .2, .32, k=0); bw.cone(c + V(0, 0, .08), c + V(0, 0, .3), .15, .32, k=0, m='s'); o.append(bw.mesh('cgo_bowl', wood(2))); bn = S(.011); bn.tube([c + V(-.25, .05, .2), c + V(.22, -.05, .33)], .05, 6); [bn.ell(c + V(*p), .075, k=.02) for p in ((-.27, .1, .21), (-.27, 0, .18), (.25, 0, .36), (.24, -.1, .32))]; o.append(bn.mesh('cgo_bone', bone('#e8d8b0')))
    B.done(1.5); o = flat(o); tg(o, 'body'); return o, dict(inside=V(0, .1, .23))


def cage_knight():
    """an enormous bird cage with a swing, a water bottle and a cuttlebone. Inside is free: a circle of 0.95, 2 high"""
    B = Build('cgk', 14); rg = B.rg; o = B.o; r = 1.12; z1 = 1.75; b = S(.013); b.cyl((0, 0, .02), (0, 0, .24), r + .1, .04); b.tor((0, 0, .24), (0, 0, 1), r + .08, .05); o.append(b.mesh('cgk_tray', hbrass())); fl = S(.016); fl.cyl((0, 0, .2), (0, 0, .27), r - .02, .02); fl.disp(lambda p: ridge(p, (5, 5, 5), 3, 3) * .025, 'st'); o.append(fl.mesh('cgk_straw', straw()))
    w = S(.012); K = 14
    for i in range(K):
        a = (i + .5) * T2 / K; u = V(C(a), SN(a), 0)
        if abs(((a + math.pi / 2 + math.pi) % T2) - math.pi) < .5: w.tube([u * r + V(0, 0, 1.55), u * r + V(0, 0, z1), u * r * .8 + V(0, 0, z1 + .55), u * r * .4 + V(0, 0, z1 + .88), (0, 0, z1 + .98)], .036, 20, k=0); continue
        w.tube([u * r + V(0, 0, .22), u * r + V(0, 0, 1.), u * r + V(0, 0, z1), u * r * .8 + V(0, 0, z1 + .55), u * r * .4 + V(0, 0, z1 + .88), (0, 0, z1 + .98)], .036, 24, k=0)
    for z in (.95, z1): w.tube([(r * C(a), r * SN(a), z) for a in np.linspace(-1.05, 4.19 if z < 1 else T2 - 1.05, 50)], .042, raw=True, k=0)
    a0, a1 = -math.pi / 2 - .5, -math.pi / 2 + .5; w.tube([(r * C(a), r * SN(a), 1.55) for a in np.linspace(a0, a1, 12)], .045, raw=True, k=0)
    for i in range(5): a = a0 + (a1 - a0) * i / 4; w.tube([(r * 1.05 * C(a), r * 1.05 * SN(a), .28), (r * 1.05 * C(a), r * 1.05 * SN(a), 1.5)], .034, 4, k=0)
    for z in (.32, .9, 1.46): w.tube([(r * 1.05 * C(a), r * 1.05 * SN(a), z) for a in np.linspace(a0, a1, 12)], .036, raw=True, k=0)
    w.ell((0, 0, z1 + 1.0), .12, k=.02); w.tor((0, 0, z1 + 1.22), (0, 1, 0), .15, .04); o.append(w.mesh('cgk_wire', hbrass())); lock_(B, (.42, -r - .1, .85), 1.35)
    # the gallows it hung from, until the rope gave up
    B.bm.append(beam((1.75, .55, 0), (1.7, .5, 3.7), .24, .24)); B.bm.append(beam((1.95, .58, 3.5), (-.05, .0, 3.62), .2, .2, (0, 0, 1))); B.bm.append(beam((1.7, .5, 2.7), (.95, .28, 3.5), .15, .15)); [B.bm.append(beam((1.75 + .75 * C(a), .55 + .75 * SN(a), .07), (1.75, .55, .1), .16, .16, (0, 0, 1))) for a in (.3, 1.9, 3.9)]
    o.append(rope('cgk_rope', [np.array([(0, .02, 3.55), (0, .02, 3.3), (.03, .02, 3.08)]), np.array([(0, 0, z1 + 1.3), (.1, -.1, z1 + 1.45), (.3, -.3, z1 + 1.25)])], .05, ropem())); B.ir.tor((0, .02, 3.6), (1, .3, 0), .17, .035)
    # comforts: swing, seed bowl, bottle, bell
    o.append(tubemesh('cgk_swing', [np.array([(q * .34, .35, z1 + .72), (q * .36, .42, 1.35)]) for q in (1, -1)], [.02] * 2, ropem(), 6)); B.bm.append(beam((-.46, .42, 1.33), (.46, .42, 1.33), .08, .08)); bw = S(.012); bw.cone((-1.35, -.75, 0), (-1.35, -.75, .16), .16, .26, k=0); bw.cone((-1.35, -.75, .06), (-1.35, -.75, .26), .13, .26, k=0, m='s'); o.append(bw.mesh('cgk_bowl', paintm('bowl', '#3a6fd0', '#17377c', .4))); sd = S(.012); rs_ = np.random.default_rng(3); [sd.ell((-1.35 + rs_.normal() * .09, -.75 + rs_.normal() * .09, .13), .035, k=.01) for i in range(26)]; [sd.ell((-1.35 + rs_.normal() * .32, -.8 + rs_.normal() * .25, .02), .03, k=.01) for i in range(16)]; o.append(sd.mesh('cgk_seed', paintm('seed', '#e8b850', '#a87428')))
    B.done(1.5); o = flat(o); tg(o, 'body'); return o, dict(inside=V(0, 0, .27))


# ------------------------------------------------------------------------------------------ broken catapult
def broken_catapult():
    """the Catapult post of the humans, years later. A hen has moved into the cup"""
    B = Build('brk', 21); rg = B.rg; o, i = whole_catapult(runes=False, tight=True); keep_ = []
    for x in o:
        if x['part'] in ('arm', 'rock', 'flag') or '_pole' in x.name or '_knob' in x.name: bpy.data.objects.remove(x); continue
        keep_.append(x)
    hd = [x for x in keep_ if x['part'] == 'head']; bpy.context.view_layer.update(); R = rot('y', 13) @ rot('x', -7) @ rot('z', -8); group(hd, V(.12, .05, -.02), R); bpy.context.view_layer.update(); G = Fr((.12, .05, -.02), R)
    o = keep_; ax = V(0, -.05, 2.2)
    # the stump on its axle, splintered
    B.ir.cyl(G(*(ax - V(.55, 0, 0))), G(*(ax + V(.55, 0, 0))), .09, .01); B.bm.append(beam(G(0, -1.0, 1.75), G(0, .35, 2.4), .27, .3, (0, 0, 1))); [B.bm.append(beam(G(x, .25, 2.33 + z), G(x * 1.6, .25 + L, 2.33 + z + L * .55), .07, .06, (0, 0, 1))) for x, z, L in ((-.08, .05, .35), (.0, -.04, .5), (.08, .06, .28))]
    cw = S(.016); cw.box(G(0, -1.05, 1.62), (.4, .36, .4), R, rd=.07); cw.disp(lambda p: fbm(p, 4, 4, 2) * .03, 'cw'); o.append(cw.mesh('brk_cw', iron('#5f5a56', .8)))
    # the rest of the arm lies over the wall, cup up
    a, b = V(-.55, -.3, .75), V(-1.95, -1.95, .98); B.bm.append(beam(a, b, .27, .28, (0, 0, 1))); d = nrm(a - b); [B.bm.append(beam(a + V(x, -x, z), a + V(x, -x, z) + d * L, .07, .06, (0, 0, 1))) for x, z, L in ((-.07, .05, .4), (.02, -.03, .28), (.08, .05, .5))]; [B.ir.tube([V(p) + V(.17 * C(t) * .7, -.17 * C(t) * .7, .18 * SN(t)) for t in np.linspace(0, T2, 14)], .03, raw=True) for p in (a * .7 + b * .3, a * .25 + b * .75)]
    c = b + V(-.28, -.3, .02); k = S(.014); k.ell(c, (.52, .52, .36), k=0); k.ell(c + V(0, 0, .16), (.45, .45, .36), k=.01, m='s'); k.op('i', lambda P: P[..., 2] - float(c[2]) - .1, .02, sig='cp'); k.disp(lambda p: fbm(p, 6, 3, 2) * .015, 'cb'); o.append(k.mesh('brk_cup', iron('#6a6058', .7)))
    ns = np.random.default_rng(2); PS_ = []
    for q in range(90): t = ns.random() * T2; r = ns.uniform(.26, .45); e = ns.uniform(.5, 1.3); z = ns.uniform(-.02, .15); PS_.append(np.array([c + V(r * C(t + e * s), r * SN(t + e * s), z + .05 * SN(s * 3 + q)) for s in np.linspace(0, 1, 6)]))
    o.append(tubemesh('brk_nest', PS_, [.016] * len(PS_), straw(), 5)); he = hen((0, 0, 0), 0., 1.); [x.__setitem__('part', 'hen') for x in he]; place(he, c + V(.02, 0, -.12), 35., 1.75); o += he; eg = S(.009); eg.ell(c + V(.3, -.16, .12), (.09, .075, .075), k=0); o.append(eg.mesh('brk_egg', paintm('egg', '#fbf0dc', '#e6cfa8', .4)))
    # wall stones on the grass, a wheel, weeds, and a tool box that was opened once
    for x, y, s in ((1.35, -1.85, 1.), (1.85, -1.55, .8), (.65, -2.05, .9), (1.65, -1.1, .7), (2.3, .1, .9), (.2, -2.3, .6)): B.st.append((V(x, y, .14 * s), V(.27, .19, .16) * s, eul(rg.normal() * 12, rg.normal() * 12, rg.uniform(0, 180))))
    wheel_(B, V(2.05, -.7, .42), rot('z', 25) @ rot('y', 62), .5, 8, (2, 5)); gr = S(.013)
    for t in rg.uniform(0, T2, 30):
        p = V(2.0 * C(t), 2.0 * SN(t), 0) * rg.uniform(.85, 1.1)
        for j in range(4): v = rg.normal(size=2) * .16; gr.tube([p, p + V(v[0] * .5, v[1] * .5, .2), p + V(v[0] * 1.4, v[1] * 1.4, rg.uniform(.28, .5))], [.03, .028, .006], 6, k=0)
    o.append(gr.mesh('brk_weed', paintm('weed', '#8a9a3c', '#4c6420', .8, '#1c2a0c'))); F = Fr((1.0, -2.55, 0), rot('z', -18)); [B.bm.append((F(q * .32, 0, .13), V(.03, .2, .13), F.R)) for q in (1, -1)]; [B.bm.append((F(0, q * .2, .13), V(.32, .03, .13), F.R)) for q in (1, -1)]; B.bm.append((F(0, 0, .04), V(.3, .19, .03), F.R)); B.bm.append(beam(F(-.35, 0, .33), F(.35, 0, .33), .05, .05)); B.bm.append(beam(F(-.1, 0, .1), F(.2, .1, .55), .06, .05)); B.ir.box(F(.22, .1, .57), (.16, .055, .06), F.R @ rot('z', 20), rd=.015)
    B.done(1.5); o = flat(list(o) + [x for x in B.o if x not in o]); [x.__setitem__('part', 'body') for x in o if x.get('part') not in ('hen',)]; place_(o, V(.12, .1, 0), .76); return o, dict(hen=(c + V(.02, 0, -.12)) * .76 + V(.12, .1, 0))


# ------------------------------------------------------------------------------------------ bandit camp
def camp():
    B = Build('cmp', 31); rg = B.rg; o = B.o
    # a tent of whatever they had: hides, half a royal banner, somebody's trousers
    A, D = V(-2.35, .55, 0), V(-.15, 1.75, 0); ax = nrm(D - A); n_ = V(ax[1], -ax[0], 0); L = np.linalg.norm(D - A); H = 2.05
    def P(u, t):
        s = 2 * t - 1; z = H * (1 - abs(s) ** 1.15) * (1 - .1 * SN(math.pi * u)) + .02; w = 1.25 * s * (1 + .06 * SN(u * 7)); return A + ax * L * (-.06 + 1.12 * u) + n_ * w + V(0, 0, max(z, .02) - .1 * abs(SN(u * math.pi * 3)) * (1 - abs(s)) * abs(s) * 3)
    n = NT('hides'); vv = n.vor(1.15, 'F1', n.obj(), 1.); ed = n.vor(1.15, 'DISTANCE_TO_EDGE', n.obj(), 1.); c = n.ramp(n.ma('FRACT', n.ma('MULTIPLY', n.new('ShaderNodeSeparateColor').outputs[0], 1.)), [(0, h('#9a7148')), (1, h('#9a7148'))]); sc_ = n.new('ShaderNodeSeparateColor'); n.put(sc_.inputs[0], vv.outputs[1]); c = n.ramp(sc_.outputs[0], [(0, h('#a87a4c')), (.3, h('#64402a')), (.5, h('#cfae7c')), (.68, h('#8a3a28')), (.84, h('#5e6a44')), (1, h('#b08a5c'))]); c = n.mix(n.mr(n.noise(6, 6, .7), .5, .75, 0, .5), c, h('#4a3220')); c = n.mix(n.mr(ed.outputs[0], .035, .02), c, h('#2a1a10')); c = n.mix(n.mr(ed.outputs[0], .06, .045, 0, .22), c, h('#d8bc88')); hd = n.bsdf(c, .85, n.bump(n.ma('ADD', n.noise(10, 5), n.mr(ed.outputs[0], 0, .05)), .7, .03), spec=.25)
    o.append(sheet('cmp_tent', P, hd, 60, 60, .06)); [B.bm.append(beam(e + n_ * q * .95 + V(0, 0, -.05), e - n_ * q * .22 + V(0, 0, H + .42), .11, .11, ax)) for e in (A - ax * .04, D + ax * .04) for q in (1, -1)]; B.bm.append(beam(A - ax * .3 + V(0, 0, H + .02), D + ax * .3 + V(0, 0, H + .05), .12, .12, (0, 0, 1))); bk = S(.02); bk.ell((A + D) / 2 + V(0, 0, .5), (1., .8, .5), k=0); o.append(bk.mesh('cmp_in', darkm()))
    # their standard: a sausage rampant
    p = V(1.95, 1.35, 0); B.bm.append(beam(p, p + V(.05, 0, 3.15), .11, .11)); B.bm.append(beam(p + V(-.7, -.3, 2.95), p + V(.74, -.3, 3.0), .09, .09)); B.bm.append(beam(p + V(.04, .05, 2.97), p + V(.04, -.36, 2.97), .09, .09)); f = flap('cmp_std', [p + V(-.6 + 1.2 * u, -.34, 2.93) for u in np.linspace(0, 1, 6)], (0, 0, -1), 1.55, None, 60, 80, .05, 2, .12, .02, 4, (0, -1, 0)); me = f.data; N = len(me.vertices); co = np.zeros(N * 3, f32); me.vertices.foreach_get('co', co); co = co.reshape(-1, 3); x = co[:, 0] - p[0]; z = co[:, 2] - 2.2; t = np.linspace(-1, 1, 40); sx = .36 * t; sz = .2 * t ** 2 - .12 + .1 * t; d = np.min(np.hypot(x[:, None] - sx, z[:, None] - sz), 1); me.attributes.new('em', 'FLOAT', 'POINT').data.foreach_set('value', np.clip((.13 - d) / .02, 0, 1).astype(f32)); fk = np.minimum(np.hypot(x - .02 * 0, 0) + (np.abs(z + .02) > .5) * 9, 9); me.attributes.new('em2', 'FLOAT', 'POINT').data.foreach_set('value', (((np.abs(x - .02) < .025) & (z > -.02) & (z < .5)) | ((np.abs(np.abs(x - .02) - .09) < .022) & (z > .22) & (z < .5)) | ((np.abs(z - .22) < .025) & (np.abs(x - .02) < .1))).astype(f32))
    n = NT('std'); c = n.mix(n.mr(n.noise(3, 6), .35, .7), h('#c03422'), h('#8a1e14')); c = n.mix(n.attr('em2'), c, h('#e8dcc0')); c = n.mix(n.attr('em'), c, h('#ffb070')); c = n.mix(n.mr(n.noise(9, 6, .7), .55, .75, 0, .4), c, h('#2c1008')); me.materials.clear(); me.materials.append(n.bsdf(c, .85, n.bump(n.noise(12, 5), .5, .015))); f['part'] = 'flag'; o.append(f); sk = S(.012); q = p + V(.05, -.02, 3.32); sk.ell(q, (.17, .19, .18), k=0); sk.box(q + V(0, -.1, -.15), (.1, .08, .07), rd=.03, k=.05); [sk.ell(q + V(s * .07, -.17, .0), .05, k=.01, m='s') for s in (1, -1)]; [sk.tube([q + V(s * .13, 0, .1), q + V(s * .34, -.02, .16), q + V(s * .4, -.05, .38)], [.06, .05, .01], 12, k=.02) for s in (1, -1)]; o.append(sk.mesh('cmp_skull', bone('#e4d4ac')))
    # the fire, the pot, and the reason for it all, on a stick
    fc = V(.45, -.55, 0)
    for i in range(11): a = i * T2 / 11; B.st.append((fc + V(.56 * C(a), .56 * SN(a), .09), V(.16, .12, .12), rot('z', math.degrees(a) + 90 + rg.normal() * 9)))
    for i in range(6): a = i * T2 / 6 + .2; B.bm.append(beam(fc + V(.42 * C(a), .42 * SN(a), .08), fc + V(.05 * C(a), .05 * SN(a), .42), .11, .11))
    f = S(.017); rf = np.random.default_rng(5)
    for i in range(8): a = i * 2.4; r = .27 * math.sqrt(i / 8); x, y = fc[0] + r * C(a), fc[1] + r * SN(a); HH = 1.05 - 1.4 * r + rf.uniform(-.1, .15); f.tube([(x, y, .12), (x + .04 * SN(i), y, .12 + HH * .4), (x * .85 + fc[0] * .15 - .05 * SN(i), y, .12 + HH * .75), (x * .7 + fc[0] * .3, y, .12 + HH)], [.1, .13, .07, .01], 12, k=.02)
    n = NT('cmpfire'); z_ = n.new('ShaderNodeSeparateXYZ'); n.put(z_.inputs[0], n.obj()); lw = n.new('ShaderNodeLayerWeight'); g = n.ma('ADD', n.mr(z_.outputs[2], .1, 1.15, 0, .75), n.ma('MULTIPLY', lw.outputs['Facing'], .3)); cc = n.ramp(g, [(0, (1, .62, .1)), (.35, (1, .33, .015)), (.75, (1, .1, .0)), (1, (.7, .03, 0))]); x = f.mesh('cmp_flame', n.bsdf(cc, .9, em=cc, ems=1.7)); x['part'] = 'flame'; o.append(x)
    for q in (1, -1): b0 = fc + V(q * 1.0, 0, 0); B.bm.append(beam(b0, b0 + V(0, 0, 1.3), .1, .1)); B.bm.append(beam(b0 + V(0, 0, 1.2), b0 + V(.12, 0, 1.5), .07, .07)); B.bm.append(beam(b0 + V(0, 0, 1.2), b0 + V(-.12, 0, 1.5), .07, .07))
    sp = V(fc) + V(0, 0, 1.34); w = [solid('cmp_spit', [beam(sp - V(1.25, 0, 0), sp + V(1.25, 0, 0), .07, .07, (0, 0, 1))], beamm())]; s = S(.013); s.tube([sp + V(x_, .03, .0 + .03 * SN(x_ * 5)) for x_ in np.linspace(-.72, .72, 9)], [.09, .19, .22, .22, .21, .22, .22, .19, .09], 40); [s.dent([sp + V(x_, -.3, .1), sp + V(x_ + .1, -.1, .24), sp + V(x_ + .16, .15, .2)], .022, .035) for x_ in np.linspace(-.55, .4, 6)]; [s.tube([sp + V(q * .74, .03, -.02), sp + V(q * .86, .03, .06)], [.03, .055], 5, k=.02) for q in (1, -1)]; w.append(s.mesh('cmp_saus', paintm('saus', '#c8643a', '#8a3418', .35, '#2e0c04'))); [x.__setitem__('part', 'spit') for x in w]; o += w
    # seats, barrels, stolen goods
    lg = S(.018); [lg.cone(a, b, r, r * .93, k=0) for a, b, r in (((1.3, -1.65, .22), (2.55, -.95, .22), .23), ((-1.35, -1.7, .2), (-.35, -2.05, .2), .21))]; lg.disp(lambda p: ridge(p, (3, 3, 9), 4, 2) * .035, 'log'); o.append(lg.mesh('cmp_logs', wood(0, '#6a4a30', '#2e1c10')))
    for j, (x, y) in enumerate(((2.35, .35), (2.75, .85))):
        br = S(.015); br.cone((x, y, -.2), (x, y, .42), .27, .36, k=0); br.cone((x, y, .42), (x, y, 1.), .36, .27, k=0); br.op('i', lambda P: P[..., 2] - .84, .0, sig='lid'); br.cyl((x, y, .8), (x, y, 1.), .25, .01, m='s'); br.disp(lambda p, x=x, y=y: -.02 * (np.abs(((np.arctan2(p[..., 1] - y, p[..., 0] - x) * 2.55) % 1) - .5) > .43), 'brl%d' % j); o.append(br.mesh('cmp_brl%d' % j, wood(2)))
    [B.ir.tor((x, y, z), (0, 0, 1), r, .028) for x, y in ((2.35, .35), (2.75, .85)) for z, r in ((.12, .325), (.72, .325), (.42, .37))]
    sh = S(.012); G = Fr((1.62, .95, .62), rot('z', 20) @ rot('x', -16)); o += [shield('cmp_shield', G(0, -.05, 0), np.stack([G.R[:, 0], G.R[:, 2], -G.R[:, 1]], 1) * 1., False, 2)] if False else []
    for i in range(4): B.ir.cone((-1.9 + i * .22, -.95 + .1 * i, 0), (-1.75 + i * .12, -.75, 1.35), .034, .03, k=0)
    pt = S(.012); c = V(-1.15, -.75, .0); pt.ell(c + V(0, 0, .3), (.36, .36, .31), k=0); pt.ell(c + V(0, 0, .42), (.3, .3, .31), k=0, m='s'); pt.op('i', lambda P: P[..., 2] - .5, .01, sig='pt'); pt.tor(c + V(0, 0, .5), (0, 0, 1), .31, .035); [pt.cone(c + V(.22 * C(a), .22 * SN(a), .12), c + V(.3 * C(a), .3 * SN(a), 0), .04, .03, k=.02) for a in (.5, 2.6, 4.7)]; o.append(pt.mesh('cmp_pot', iron())); so = S(.012); so.cyl(c + V(0, 0, .38), c + V(0, 0, .43), .3, .01); [so.ell(c + V(.17 * C(a), .17 * SN(a), .43), .06, k=.02) for a in (0, 1.3, 2.9, 4.4)]; o.append(so.mesh('cmp_soup', paintm('soup', '#a8b04a', '#66702a', .3)))
    B.done(1.5); o = flat(o); tg(o, 'body'); return o, dict(fire=fc, spit=sp, flag=p + V(0, 0, 2.95))


# ------------------------------------------------------------------------------------------ treasure cart
def treasure_cart():
    B = Build('trs', 41); rg = B.rg; o = B.o; F = Fr((.35, .55, .62), rot('z', -16) @ rot('y', 15) @ rot('x', 5)); w, l = .78, 1.3
    B.bm.append((F(0, 0, 0), V(l, w, .055), F.R)); B.bm += [beam(F(-l * 1.0, q * .42, -.1), F(l * 1.05, q * .42, -.1), .13, .14, F.R[:, 2]) for q in (1, -1)]
    for i in range(3):
        z = .14 + i * .2; [B.bm.append((F(0, q * (w + .025 * i), z), V(l, .035, .09), F.R)) for q in (1, -1)]; B.bm.append((F(-l - .02 * i, 0, z), V(.035, w, .09), F.R))
        if i < 1: B.bm.append((F(l + .02, 0, z), V(.035, w, .09), F.R))
    [B.bm.append(beam(F(x * l, q * (w + .05), -.1), F(x * l, q * (w + .1), .78), .11, .1, F.R[:, 1])) for x in (-1, 0, 1) for q in (1, -1)]; [B.br.ell(F(x * l, q * (w + .1), .82), .08, k=0) for x in (-1, 0, 1) for q in (1, -1)]
    [B.ir.box(F(x, q * (w + .1), .34), (.045, .02, .33), F.R, rd=.01) for x in (-.65, .65) for q in (1, -1)]
    B.bm.append(beam(F(-.1, -w - .3, -.16), F(-.1, w + .3, -.16), .14, .14)); wheel_(B, F(-.1, w + .22, -.12), F.R @ rot('z', 90), .62); wheel_(B, V(1.35, -1.3, .1), rot('z', 30) @ rot('y', 86), .6, 8, (1, 4)); wheel_(B, F(-.1, -w - .22, -.12), F.R @ rot('z', -90) @ rot('y', 9), .0001) if False else None
    [B.bm.append(beam(F(-l, q * .4, -.1), F(-l - 1.25, q * .46, .12), .1, .1)) for q in (1, -1)]
    # gold in it, over it and in front of it; the owner's boots stick out
    o += coins('trs_a', F(.05, 0, .2), 1.1, .68, .46, 330, 3, .085); o += coins('trs_b', (1.75, -.25, .0), 1.0, .85, .5, 360, 5, .085); o += coins('trs_c', (.55, -1.35, .0), .55, .45, .2, 110, 6, .085); rs_ = np.random.default_rng(9); o += coins('trs_d', (.9, -.9, -.06), 1.7, 1.1, .07, 90, 8, .08)
    bt = S(.011); lg = []; n = NT('stocking'); z_ = n.new('ShaderNodeSeparateXYZ'); n.put(z_.inputs[0], n.obj()); sm = n.bsdf(n.mix(n.mr(n.ma('SINE', n.ma('MULTIPLY', z_.outputs[2], 62)), -.2, .2), h('#c23a34'), h('#f0e4c8')), .85, n.bump(n.noise(30, 4), .4, .01))
    sl = S(.011)
    for q in (1, -1):                                                    # on his back under it all, soles to the camera
        D = Fr(V(1.95 + q * .2, -.62, .3), rot('z', 8 + q * 13) @ rot('x', -12), 1.); lg.append(np.array([D(0, .3, 0), D(0, -.35, 0)])); bt.cone(D(0, -.22, 0), D(0, -.55, 0), .13, .115, k=0); bt.tor(D(0, -.22, 0), D.R[:, 1], .125, .035); bt.ell(D(0, -.6, .14), (.13, .12, .27), D.R, k=.06); sl.box(D(0, -.7, .13), (.115, .03, .26), D.R, rd=.03); sl.box(D(0, -.74, -.07), (.1, .035, .08), D.R, rd=.02, k=.01)
    o.append(sl.mesh('trs_soles', leather('#c89a62', '#7a5230', 1.2)))
    o.append(tubemesh('trs_legs', lg, [.09, .09], sm, 12)); o.append(bt.mesh('trs_boots', leather('#7a4a2a', '#341c0e', 1.5)))
    box_chest(B, Fr((-.95, -.85, 0), rot('z', 24)), .5, .33, .36, 78); o += coins('trs_e', (-.95, -.85, .3), .42, .26, .16, 60, 11, .075); box_chest(B, Fr(F(-.75, .1, .48), F.R @ rot('z', 60) @ rot('x', 14)), .42, .3, .3, 60)
    # crown, goblet, gems, and a painting nobody wanted
    c = F(l + .02, -w - .1, .74); R = F.R @ rot('x', 14) @ rot('y', 10); cr = S(.009); cr.cyl(c, c + R[:, 2] * .13, .23, .015, .195); [cr.cone(c + R @ V(.215 * C(a), .215 * SN(a), .12), c + R @ V(.25 * C(a), .25 * SN(a), .33), .055, .015, k=.02) for a in np.arange(7) * T2 / 7]; [cr.ell(c + R @ V(.25 * C(a), .25 * SN(a), .35), .035, k=0) for a in np.arange(7) * T2 / 7]; o.append(cr.mesh('trs_crown', hbrass())); vl = S(.01); vl.ell(c + R[:, 2] * .06, (.2, .2, .14), R, k=0); o.append(vl.mesh('trs_velvet', hcloth('#b02040', '#5a0c20', 1., None, .1)))
    for i, (p, k) in enumerate((((2.35, -.55, .2), '#e02c3c'), ((1.25, -.75, .24), '#28c060'), ((.4, -1.2, .27), '#3a80f0'), ((1.6, -.75, .42), '#b050e0'), ((-.75, -.95, .5), '#e02c3c'), (F(.4, -.2, .62), '#28c060'))):
        g = S(.009); g.box(p, (.1, .1, .12), eul(30 + 20 * i, 40, 25 * i), rd=.02); g.box(p, (.1, .1, .1), eul(70 + 20 * i, 10, 25 * i), rd=.02, k=0, m='i'); n = NT('gem%d' % i); o.append(g.mesh('trs_gem%d' % i, n.bsdf(h(k), .08, em=h(k), ems=.45, coat=.5)))
    B.done(1.5); o = flat(o); tg(o, 'body'); return place_(o, V(-.45, .1, 0), .95), dict()


FINDS = dict(gold_mine=gold_mine, merchant=merchant, shrine=shrine, cage_ogre=cage_ogre, cage_knight=cage_knight, catapult=broken_catapult, camp=camp, cart=treasure_cart)
