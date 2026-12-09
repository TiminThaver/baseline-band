"""Author the real Baseline band. Outputs are staged until a build-safe swap.
Run: Blender --background --python design/band/create_band.py
Shape reference: design/band/reference-band-original.png; owner selected all-black finish.
No photograph is baked on geometry.
"""
import bpy, bmesh, math
from mathutils import Vector
from pathlib import Path
root=Path(__file__).resolve().parents[2]
out=root/'design/band/refined'; out.mkdir(parents=True,exist_ok=True)
bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False)
for m in list(bpy.data.materials): bpy.data.materials.remove(m)

def material(name, color, metallic, rough):
 m=bpy.data.materials.new(name); m.diffuse_color=(*color,1); m.use_nodes=True
 b=m.node_tree.nodes.get('Principled BSDF'); b.inputs['Base Color'].default_value=(*color,1); b.inputs['Metallic'].default_value=metallic; b.inputs['Roughness'].default_value=rough
 return m
cloth=material('woven_black_strap',(.01558,.01804,.02214),.0,.79)
lining=material('soft_charcoal_woven_lining',(.01312,.01558,.01968),.0,.82)
blue=material('charcoal_bound_edge',(.01968,.02296,.02870),.02,.56)
silver=material('domed_satin_black_sensor',(.02088,.02436,.03045),.38,.30)
chrome=material('soft_graphite_rounded_case',(.01740,.02088,.02697),.48,.28)
lens=material('underside_sensor',(.055,.071,.09),.18,.22)

def mesh_object(name, verts, faces, materials, indexes=None):
 mesh=bpy.data.meshes.new(name+'_mesh'); mesh.from_pydata(verts,[],faces); mesh.update()
 bm=bmesh.new(); bm.from_mesh(mesh); bmesh.ops.recalc_face_normals(bm,faces=bm.faces); bm.to_mesh(mesh); bm.free()
 obj=bpy.data.objects.new(name,mesh); bpy.context.collection.objects.link(obj)
 for mat in materials: mesh.materials.append(mat)
 for i,p in enumerate(mesh.polygons):p.use_smooth=True; p.material_index=indexes[i] if indexes else 0
 return obj

# Black woven ribbon: charcoal inside and outside. The subtle bound edge follows the
# inner lining. The actual interlaced relief survives a full 3D turn.
verts=[]; faces=[]; indexes=[]; rings=960; cross=48
for i in range(rings):
 t=2*math.pi*i/rings
 for j in range(cross):
  q=2*math.pi*j/cross
  radial=.041*math.copysign(abs(math.cos(q))**.42,math.cos(q))
  z=.25*math.copysign(abs(math.sin(q))**.35,math.sin(q))
  weave=.0030*math.sin(t*220+z*78)*math.cos(t*110-z*105)
  radial+=weave
  verts.append(((.73+radial)*math.cos(t),(1.04+radial)*math.sin(t),z))
for i in range(rings):
 for j in range(cross):
  faces.append((i*cross+j,((i+1)%rings)*cross+j,((i+1)%rings)*cross+(j+1)%cross,i*cross+(j+1)%cross))
  indexes.append(1 if math.cos((j+.5)*2*math.pi/cross)<-.4 else 0)
mesh_object('woven_oval_strap',verts,faces,[cloth,lining],indexes)

# A charcoal bound edge follows both sides; no blue remains in this owner-selected finish.
for side in [-1,1]:
 v=[];f=[];n=480;k=8
 for i in range(n):
  t=2*math.pi*i/n
  for j in range(k):
   q=2*math.pi*j/k; radial=.0055*math.cos(q)
   v.append(((.73+radial)*math.cos(t),(1.04+radial)*math.sin(t),side*.250+.0055*math.sin(q)))
 for i in range(n):
  for j in range(k):f.append((i*k+j,((i+1)%n)*k+j,((i+1)%n)*k+(j+1)%k,i*k+(j+1)%k))
 mesh_object('ice_blue_edge_'+str(side),v,f,[blue])

def profile(hy,hz,r,n=20):
 result=[]
 for quarter in range(4):
  for j in range(n):
   a=(quarter+j/n)*math.pi/2
   cy=(hy-r)*(1 if math.cos(a)>=0 else -1)
   cz=(hz-r)*(1 if math.sin(a)>=0 else -1)
   result.append((cy+r*math.cos(a),cz+r*math.sin(a)))
 return result

def rounded_pod(name,hy,hz,r,rings,mat):
 p=profile(hy,hz,r);v=[];f=[];n=len(p)
 for x,s in rings:
  for y,z in p:v.append((x,y*s,z*s))
 for i in range(len(rings)-1):
  for j in range(n):f.append((i*n+j,i*n+(j+1)%n,(i+1)*n+(j+1)%n,(i+1)*n+j))
 f.append(tuple(range(n-1,-1,-1)));f.append(tuple((len(rings)-1)*n+j for j in range(n)))
 return mesh_object(name,v,f,[mat])

# Rounded outline and shallow convex front are independent of thickness. A cube
# bevel constrained by its thin X dimension made v84's visible face too square.
rounded_pod('rounded_silver_case',.405,.291,.145,[(-.700,.88),(-.715,.97),(-.752,1),(-.825,1),(-.854,.975)],chrome)
# A dense rectilinear surface avoids the broad triangular interpolation creases
# produced by radial rings across the straight portions of a rounded rectangle.
def satin_front():
 hy,hz,r=.376,.270,.132
 ny,nz=80,64
 v=[]; f=[]; front_normals=[]
 for j in range(nz+1):
  z=-hz+2*hz*j/nz
  corner=max(0,abs(z)-(hz-r))
  ymax=hy-r+math.sqrt(max(0,r*r-corner*corner)) if corner>0 else hy
  for i in range(ny+1):
   y=ymax*(-1+2*i/ny)
   x=-.861-.048*(1-(y/hy)**2)*(1-(z/hz)**2)
   v.append((x,y,z))
   normal=Vector((-1, .096*y/(hy*hy)*(1-(z/hz)**2), .096*z/(hz*hz)*(1-(y/hy)**2))).normalized()
   front_normals.append(tuple(normal))
 for j in range(nz):
  for i in range(ny):
   k=j*(ny+1)+i; f.append((k,k+1,k+ny+2)); f.append((k,k+ny+2,k+ny+1))
 front_face_count=len(f)
 # Close the panel behind its front. The case hides this thin back/rim.
 border=[i for i in range(ny+1)]
 border += [j*(ny+1)+ny for j in range(1,nz+1)]
 border += [nz*(ny+1)+i for i in range(ny-1,-1,-1)]
 border += [j*(ny+1) for j in range(nz-1,0,-1)]
 for k in border:
  _,y,z=v[k];v.append((-.848,y,z))
 count=(ny+1)*(nz+1)
 for i,k in enumerate(border):
  nxt=(i+1)%len(border); f.append((k,border[nxt],count+nxt,count+i))
 center=len(v);v.append((-.848,0,0))
 for i in range(len(border)):f.append((count+i,center,count+(i+1)%len(border)))
 obj=mesh_object('convex_screenless_satin_pod',v,f,[silver])
 custom=[]
 for polygon in obj.data.polygons:
  for loop_index in polygon.loop_indices:
   idx=obj.data.loops[loop_index].vertex_index
   custom.append(front_normals[idx] if polygon.index<front_face_count else tuple(polygon.normal))
 obj.data.normals_split_custom_set(custom)
 obj.data.update()
 obj.active_material=silver
 return obj
satin_front()
rounded_pod('underside_lens',.19,.145,.07,[(-.678,.91),(-.670,1),(-.658,.96)],lens)
# Small seam-sized clasp, subordinate to the main sculpted pod.
rounded_pod('strap_clasp',.095,.275,.06,[(.765,.90),(.787,1),(.800,.94)],chrome)

all_mesh=[o for o in bpy.context.scene.objects if o.type=='MESH']
for o in bpy.context.scene.objects:o.select_set(o.type=='MESH')
bpy.context.view_layer.update()
bpy.ops.wm.usd_export(filepath=str(out/'band.usdz'),selected_objects_only=True,export_materials=True,generate_preview_surface=True,export_animation=False,convert_orientation=True,export_global_forward_selection='NEGATIVE_Z',export_global_up_selection='Y')
bpy.ops.export_scene.gltf(filepath=str(out/'band.glb'),export_format='GLB',use_selection=True)
bpy.ops.wm.save_as_mainfile(filepath=str(out/'band.blend'),compress=True)
print('REFINED_BAND_ASSET',out/'band.usdz','mesh_vertices',sum(len(o.data.vertices) for o in all_mesh),flush=True)
