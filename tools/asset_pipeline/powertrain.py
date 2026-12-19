"""Original engine library. Run with headless Blender. Coordinates below are X right, Y up, Z aft."""
from math import cos, sin, tau, copysign
from pathlib import Path
import sys
import bpy
from mathutils import Vector

bpy.ops.wm.read_factory_settings(use_empty=True)
materials = {}
for name, color, metal, rough in [
    ("iron", (.075,.088,.10), .78,.34), ("alloy", (.55,.59,.63), .92,.24),
    ("enamel", (.55,.032,.011), .49,.24), ("bronze", (.55,.29,.12), .82,.28),
    ("rubber", (.014,.017,.021), .04,.61), ("filter", (.43,.16,.038), .26,.41),
    ("blue", (.016,.086,.20), .41,.27), ("yellow", (.99,.54,.04), .28,.32),
]:
    mat=bpy.data.materials.new(name)
    mat.use_nodes=True
    shader=mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value=(*color,1)
    shader.inputs["Metallic"].default_value=metal
    shader.inputs["Roughness"].default_value=rough
    materials[name]=mat


def signed(v,k):
    return copysign(abs(v)**k,v)


class Assembly:
    def __init__(self):
        self.vertices,self.uv,self.faces,self.slots=[],[],[],[]

    def skin(self,mat,rings):
        n=len(rings[0])
        for j,ring in enumerate(rings):
            for i,pt in enumerate(ring):
                a=len(self.vertices)
                self.vertices.append((pt[0],-pt[2],pt[1]))
                self.uv.append((i/n,j/(len(rings)-1)))
                if j:
                    b=a+1 if i+1<n else a+1-n
                    self.faces.append((a-n,b-n,b,a))
                    self.slots.append(mat)

    def casting(self,mat,x,y,z,w,h,d,k=.19,n=32,tilt=0,front=False):
        # Rolled edges on cast covers and flanged pulleys.
        rings=[]
        for ry,r in [(-1,.03),(-1,.87),(-.96,.965),(-.81,1),(.81,1),(.96,.965),(1,.87),(1,.03)]:
            ring=[]
            for i in range(n):
                u=tau*i/n
                a=w*.5*r*signed(cos(u),k)
                b=h*.5*ry
                c=-d*.5*r*signed(sin(u),k)
                if front:b,c=c,-b
                ring.append((x+a*cos(tilt)-b*sin(tilt),y+a*sin(tilt)+b*cos(tilt),z+c))
            rings.append(ring)
        self.skin(mat,rings)
        for end in (0,-1):
            start=len(self.vertices)-len(rings)*n if end==0 else len(self.vertices)-n
            face=tuple(range(start,start+n))
            self.faces.append(face[::-1] if end==0 else face)
            self.slots.append(mat)

    def hose(self,mat,r,points,n=12):
        points=list(map(Vector,points))
        # Two rounds of corner cutting keep ferrules aligned with the hose ends.
        for _ in range(2):
            points=[points[0]]+[p.lerp(q,f) for p,q in zip(points,points[1:]) for f in (.25,.75)]+[points[-1]]
        rings=[]
        axis=Vector((.12,.97,.18))
        for i,p in enumerate(points):
            tangent=(points[min(i+1,len(points)-1)]-points[max(i-1,0)]).normalized()
            across=axis.cross(tangent).normalized()
            axis=tangent.cross(across).normalized()
            rings.append([p+r*(across*cos(tau*j/n)+axis*sin(tau*j/n)) for j in range(n)])
        self.skin(mat,rings)

    def finish(self,name):
        mesh=bpy.data.meshes.new(name)
        mesh.from_pydata(self.vertices,[],self.faces)
        mesh.update()
        for m in materials.values():mesh.materials.append(m)
        uv=mesh.uv_layers.new()
        for face,slot in zip(mesh.polygons,self.slots):
            face.material_index=list(materials).index(slot)
            face.use_smooth=True
            for i in face.loop_indices:uv.data[i].uv=self.uv[mesh.loops[i].vertex_index]
        obj=bpy.data.objects.new(name,mesh)
        bpy.context.scene.collection.objects.link(obj)


def bay():
    a=Assembly()
    cast=a.casting
    cast("iron",0,.305,0,1.08,.055,1.28)
    cast("rubber",0,.54,.575,1.08,.52,.082)
    for s in (-1,1):
        cast("iron",s*.493,.56,0,.115,.48,1.18)
        cast("iron",s*.44,.65,.115,.236,.34,.30,.68)
        cast("alloy",s*.44,.83,.115,.148,.018,.148,1)
        cast("rubber",s*.44,.845,.115,.10,.018,.10,1)
        for i in range(3):
            cast("alloy",s*.44+.058*cos(i*tau/3),.851,.115+.058*sin(i*tau/3),.021,.02,.021,1,6)
        a.hose("alloy",.015,[(s*.44,.86,.115),(s*.36,.864,.36),(s*.25,.86,.48),(0,.86,.48)])
        a.hose("rubber",.023,[(s*.38,.7,-.49),(s*.345,.78,-.31),(s*.38,.72,-.09)])
    cast("rubber",.39,.7,-.28,.208,.18,.27)
    cast("iron",.39,.792,-.28,.213,.023,.274)
    for side in (-1,1):
        cast("enamel" if side==1 else "alloy",.39,.815,-.28+side*.085,.039,.025,.039,1)
    cast("iron",0,.56,-.52,.90,.49,.078)
    cast("alloy",0,.805,-.52,.91,.032,.09)
    for i in range(43):
        cast("alloy",i*.019-.40,.578,-.564,.006,.374,.01,1,6)
    cast("yellow",-.31,.837,-.52,.067,.034,.067,1,12)
    a.finish("bay")


def engine(name,cylinders,color):
    a=Assembly()
    cast=a.casting
    v=cylinders==8
    count=4 if v else cylinders
    length=.71 if count==6 else .565
    cast("iron",0,.49,.015,.39,.33,length+.025)
    for s in ((-1,1) if v else (1,)):
        x=s*.20 if v else 0
        tilt=-s*.51 if v else 0.
        for mat,y,w,h in [("iron",.642,.267,.165),("alloy",.726,.225,.053),(color,.782,.216,.090)]:
            cast(mat,x+(y-.78)*(-tilt),y,.015,w,h,length,.265,40,tilt)
        for i in range(-3,4):
            cast("alloy",x+.016*i,.831+.016*i*tilt,.02,.006,.009,length*.8,1,8,tilt)
        for i in range(count):
            z=.015+(i-(count-1)*.5)*length/count
            for sign in (-1,1):
                cast("alloy",x+sign*.076,.826+sign*.076*tilt,z,.017,.015,.017,1,6)
            a.hose("bronze",.024,[(x+s*.083,.68,z),(x+s*.171,.68,z),(x+s*.19,.56,z),(s*.265,.375,.31)])
            a.hose("rubber",.007,[(x+s*.076,.793,z),(x+s*.109,.861,z),(s*.23,.865,.32),(s*.19,.74,.39)])
            if not v:
                a.hose("alloy",.031,[(-.07,.715,z),(-.157,.783,z),(-.217,.737,z),(-.233,.636,z)])
    if v:
        cast("alloy",0,.736,0,.19,.16,.42)
        for y,w,h,mat in [(.822,.35,.026,"iron"),(.865,.346,.075,"filter"),(.906,.36,.025,"alloy"),(.921,.299,.014,"iron"),(.93,.21,.012,"enamel"),(.944,.046,.024,"alloy")]:
            cast(mat,0,y,0,w,h,w,1,64)
        for i in range(52):
            cast("bronze",.172*cos(i*tau/52),.866,.172*sin(i*tau/52),.008,.062,.008,1,6)
    else:
        cast("iron",-.215,.631,0,.193,.14,length)
        cast(color,-.24,.759,.035,.149,.106,length*.91,.38)
        cast("yellow",0,.856,-.18,.065,.044,.065,1,12)
    for x,y,d in [(0,.466,.174),(.173,.64,.117),(-.16,.65,.132)]:
        for i,mat in enumerate(["iron","rubber","alloy"]):
            cast(mat,x,y,-length*.5-.025-i*.016,d-i*.015,.019,d-i*.015,1,32,0,True)
    a.hose("rubber",.013,[(x,y,-length*.5-.042) for x,y in [(-.22,.665),(-.22,.715),(.21,.695),(.239,.609),(.032,.373),(-.065,.375),(-.22,.665)]])
    a.hose("rubber",.028,[(-.11,.7,-.18),(-.19,.836,-.275),(-.245,.77,-.386),(-.2,.755,-.51)])
    a.finish(name)


bay()
engine("v8",8,"enamel")
engine("six",6,"blue")
engine("sport",4,"enamel")
bpy.ops.export_scene.gltf(filepath=str(Path(sys.argv[-1])/"engines.glb"),export_format="GLB",
                          export_yup=True,export_normals=True,export_texcoords=True)
