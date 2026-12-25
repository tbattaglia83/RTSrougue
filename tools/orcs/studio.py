from sk import *
from mathutils import Matrix
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True);sc=bpy.context.scene;sc.render.engine='CYCLES';p=bpy.context.preferences.addons['cycles'].preferences;p.compute_device_type='OPTIX';p.get_devices()
    for d in p.devices:d.use=d.type=='OPTIX'
    c=sc.cycles;c.device='GPU';c.use_denoising=True;c.denoiser='OPENIMAGEDENOISE';c.denoising_use_gpu=True;c.max_bounces=6;c.diffuse_bounces=3;c.glossy_bounces=3;c.transparent_max_bounces=12;c.use_adaptive_sampling=True;c.sample_clamp_indirect=4;c.caustics_reflective=False;c.caustics_refractive=False
    sc.view_settings.view_transform='AgX';sc.view_settings.look='AgX - Medium High Contrast';w=bpy.data.worlds.new('w');sc.world=w;w.use_nodes=True;return sc
def look(ob,e,t):
    e=V(e);z=nrm(e-V(t));x=nrm(np.cross(V(0,0,1),z));y=np.cross(z,x);M=np.eye(4);M[:3,:3]=np.stack([x,y,z],1);M[:3,3]=e;ob.matrix_world=Matrix(M.tolist())
def cam(t,dist,pitch,yaw,lens=85):
    c=bpy.data.cameras.new('c');o=bpy.data.objects.new('c',c);bpy.context.scene.collection.objects.link(o);bpy.context.scene.camera=o;c.lens=lens;c.clip_end=2000;p,y=math.radians(pitch),math.radians(yaw)
    look(o,V(t)+dist*V(math.sin(y)*math.cos(p),-math.cos(y)*math.cos(p),math.sin(p)),t);return o
def area(e,t,size,pw,col):
    l=bpy.data.lights.new('a','AREA');l.energy=pw;l.size=size;l.color=col;o=bpy.data.objects.new('a',l);bpy.context.scene.collection.objects.link(o);look(o,e,t);return o
def point(e,pw,col,r=.1):
    l=bpy.data.lights.new('p','POINT');l.energy=pw;l.shadow_soft_size=r;l.color=col;o=bpy.data.objects.new('p',l);o.location=tuple(e);bpy.context.scene.collection.objects.link(o);return o
def studio(t,size,warm=1.):
    sc=bpy.context.scene;sc.world.node_tree.nodes['Background'].inputs[0].default_value=(.12,.17,.26,1);sc.world.node_tree.nodes['Background'].inputs[1].default_value=.5;t=V(t);s=size
    area(t+V(-1.3,-1.6,1.6)*s,t,s*1.,120*s*s,(1,.78,.55));area(t+V(1.8,1.6,1.3)*s,t,s*.8,260*s*s,(1,.55,.25));area(t+V(1.8,-1.,.6)*s,t,s*1.4,40*s*s,(.45,.65,1))
    n=NT('gr');n.bsdf(n.mix(n.noise(3,6),(.06,.045,.03),(.02,.017,.014)),.7,n.bump(n.noise(5,8),1,.05));g=mkmesh('ground',[(-30,-30,0),(30,-30,0),(30,30,0),(-30,30,0)],[(0,1,2,3)],n.m)
def shot(fn,w,h,spp):
    sc=bpy.context.scene;sc.render.resolution_x=w;sc.render.resolution_y=h;sc.cycles.samples=spp;sc.cycles.adaptive_threshold=.03;sc.render.filepath=HERE+'/'+fn;t=time.time();bpy.ops.render.render(write_still=True);print('RENDER',fn,round(time.time()-t,1),flush=True)
