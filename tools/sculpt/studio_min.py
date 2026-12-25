from sk import *
from mathutils import Matrix
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True);sc=bpy.context.scene;sc.render.engine='CYCLES';p=bpy.context.preferences.addons['cycles'].preferences;p.compute_device_type='OPTIX';p.get_devices()
    for d in p.devices:d.use=d.type=='OPTIX'
    c=sc.cycles;c.device='GPU';c.use_denoising=True;c.denoiser='OPENIMAGEDENOISE';c.denoising_use_gpu=True;c.max_bounces=6;c.diffuse_bounces=3;c.glossy_bounces=3;c.transparent_max_bounces=12;c.use_adaptive_sampling=True;c.sample_clamp_indirect=4;c.caustics_reflective=False;c.caustics_refractive=False
    sc.view_settings.view_transform='AgX';sc.view_settings.look='AgX - Medium High Contrast';w=bpy.data.worlds.new('w');sc.world=w;w.use_nodes=True;return sc
