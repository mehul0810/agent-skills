# Background reimport check for the exported asset, not its source scene.
import bpy, sys
path=sys.argv[sys.argv.index('--')+1]
bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False)
bpy.ops.wm.obj_import(filepath=path)
meshes=[o for o in bpy.context.scene.objects if o.type=='MESH']
assert meshes and all(len(o.data.uv_layers)>0 for o in meshes)
verts=sum(len(o.data.vertices) for o in meshes); faces=sum(len(o.data.polygons) for o in meshes)
assert faces>100 and all(len(p.vertices)==3 for o in meshes for p in o.data.polygons)
normals={tuple(round(v,2) for v in p.normal) for o in meshes for p in o.data.polygons}
assert len(normals)>20
coords=[o.matrix_world @ v.co for o in meshes for v in o.data.vertices]
size=tuple(round(max(v[i] for v in coords)-min(v[i] for v in coords),3) for i in range(3))
print('REIMPORTED',len(meshes),'objects',verts,'vertices',faces,'triangles',len(normals),'face normals','size m',size,'UV layers present')
