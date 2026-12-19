"""Normalize CC0 coachwork after Blender's four-level export. Run in Blender or CPython + numpy."""
import json
import struct
import sys
import zlib
from pathlib import Path
import numpy as np


def read(path):
    data = path.read_bytes()
    magic, version, size, length, kind = struct.unpack_from("<5I", data)
    if (magic, version, size, kind) != (0x46546C67, 2, len(data), 0x4E4F534A):
        raise ValueError("Invalid GLB header")
    return json.loads(data[20:20+length]), bytearray(data[28+length:])


def array(doc, blob, index):
    a = doc["accessors"][index]
    view = doc["bufferViews"][a["bufferView"]]
    dtype = {5123:"<u2",5125:"<u4",5126:"<f4"}[a["componentType"]]
    return np.frombuffer(blob, dtype, view["byteLength"] // np.dtype(dtype).itemsize,
                         view.get("byteOffset", 0)).reshape(a["count"], -1).copy()


def png(rgb):
    def chunk(tag, data):
        return struct.pack(">I",len(data))+tag+data+struct.pack(">I",zlib.crc32(tag+data))
    raw = b"".join(b"\0"+row.tobytes() for row in rgb.astype("uint8"))
    header = struct.pack(">IIBBBBB",rgb.shape[1],rgb.shape[0],8,2,0,0,0)
    return b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",header)+chunk(b"IDAT",zlib.compress(raw))+chunk(b"IEND",b"")


def split_lid(attrs,faces,width,lo,hi):
    """Clip the boundary triangles, interpolating normals and UVs on both sides of each cut."""
    xyz=attrs["POSITION"][faces]
    low,high=xyz.min(axis=1),xyz.max(axis=1)
    possible=(low[:,0]<width)&(high[:,0]>-width)&(high[:,2]>lo)&(low[:,2]<hi)&(high[:,1]>.79)
    inside=possible&(high[:,0]<=width)&(low[:,0]>=-width)&(low[:,2]>=lo)&(high[:,2]<=hi)&(low[:,1]>=.79)
    added={k:[] for k in attrs}
    lid,rest=[],[]
    def coord(i,key):
        return attrs[key][i] if i<len(attrs[key]) else added[key][i-len(attrs[key])]
    def triangulate(poly,tris):
        for i in range(1,len(poly)-1):
            a,b,c=poly[0],poly[i],poly[i+1]
            point=lambda v:coord(v,"POSITION")
            if np.linalg.norm(np.cross(point(b)-point(a),point(c)-point(a)))>1e-10:
                tris.append((a,b,c))
    for tri in faces[possible&~inside]:
        polygon=tri.tolist()
        for axis,limit,direction in [(0,width,-1),(0,-width,1),(2,lo,1),(2,hi,-1),(1,.79,1)]:
            if not polygon:break
            outer,inner=[],[]
            for i,j in zip(polygon,polygon[1:]+polygon[:1]):
                a,b=[(coord(index,"POSITION")[axis]-limit)*direction for index in (i,j)]
                (inner if a>=0 else outer).append(i)
                if (a>=0)!=(b>=0):
                    idx=len(attrs["POSITION"])+len(added["POSITION"])
                    for key in attrs:
                        p,q=coord(i,key),coord(j,key)
                        val=p+(q-p)*(a/(a-b))
                        if key=="NORMAL":val/=np.linalg.norm(val)
                        added[key].append(val)
                    outer.append(idx)
                    inner.append(idx)
            triangulate(outer,rest)
            polygon=inner
        triangulate(polygon,lid)
    for k,data in added.items():
        if data:attrs[k]=np.vstack([attrs[k],data])
    return (np.vstack([faces[inside],np.asarray(lid,dtype=np.uint32).reshape(-1,3)]),
            np.vstack([faces[~possible],np.asarray(rest,dtype=np.uint32).reshape(-1,3)]))


def normalize(source, destination):
    doc, blob = read(source)
    if doc["asset"].get("copyright") != "CC0-1.0":
        raise ValueError("Unexpected source")
    nodes = doc["nodes"]
    named = {n["name"]:n for n in nodes}
    prefix = source.stem[:-2]
    root = named[prefix]
    body = named[prefix+".body"]
    # Per-body panel limits measured in the exported metre coordinate system.
    width, nose, cowl, crown, deck, tail, sill, bumper = {
        "muscle68": (.68,-2.23,-.39,1.03,1.96,2.33,1.07,2.18),
        "saloon68": (.62,-2.16,-.95,1.09,1.74,2.23,1.10,2.08),
        "roadster66": (.46,-1.47,-.34,1.065,1.22,1.63,1.0,1.46),
    }[source.stem]
    def append(key, obj):
        doc[key].append(obj)
        return len(doc[key])-1

    def view(data):
        blob.extend(bytes(-len(blob)%4))
        index = append("bufferViews",dict(buffer=0,byteOffset=len(blob),byteLength=len(data)))
        blob.extend(data)
        return index

    def accessor(data, kind):
        ints = kind=="SCALAR"
        data = np.asarray(data, dtype="<u4" if ints else "<f4")
        return append("accessors",dict(bufferView=view(data.tobytes()),type=kind,
            count=len(data),componentType=5125 if ints else 5126,
            min=data.min(axis=0).reshape(-1).tolist(),max=data.max(axis=0).reshape(-1).tolist()))

    def part(name, attrs, faces, material, pivot):
        attrs["POSITION"] = attrs["POSITION"] - np.array(pivot)
        bindings = {k:accessor(v,"VEC2" if k=="TEXCOORD_0" else "VEC3") for k,v in attrs.items()}
        primitive = dict(attributes=bindings,indices=accessor(faces.flatten(),"SCALAR"),material=material)
        mesh = append("meshes",dict(name=name,primitives=[primitive]))
        root["children"].append(append("nodes",dict(name=name,mesh=mesh,translation=pivot)))

    for mesh in doc["meshes"]:
        for primitive in mesh["primitives"]:
            attributes=primitive["attributes"]
            if "TEXCOORD_0" not in attributes:
                points=array(doc,blob,attributes["POSITION"])
                axes=np.argsort(np.ptp(points,axis=0))[-2:]
                attributes["TEXCOORD_0"]=accessor(points[:,axes],"VEC2")

    # Split the actual painted panels along the factory shut lines, retaining the exported normals.
    for p in doc["meshes"][body["mesh"]]["primitives"]:
        mat = doc["materials"][p["material"]]["name"]
        mat = mat.removeprefix(prefix+".")
        if mat not in ("paint","chrome","whitewall"):
            continue
        attrs = {k:array(doc,blob,i) for k,i in p["attributes"].items()}
        faces = array(doc,blob,p["indices"]).reshape(-1,3)
        x,y,z = attrs["POSITION"][faces].mean(axis=1).T
        if mat=="paint":
            for name,lo,hi,pivot in [("hood",nose,cowl,[0,crown,cowl]),("trunk",deck,tail,[0,sill,deck])]:
                lid,faces=split_lid(attrs,faces,width,lo,hi)
                indices,local=np.unique(lid.flatten(),return_inverse=True)
                part(name,{k:v[indices] for k,v in attrs.items()},local,p["material"],pivot)
            p["attributes"]={k:accessor(v,"VEC2" if k=="TEXCOORD_0" else "VEC3") for k,v in attrs.items()}
            p["indices"]=accessor(faces.flatten(),"SCALAR")
            continue
        elif mat=="chrome":
            masks = [("bumper_f",(z<-bumper)&(y<.56),[0,.43,nose]),
                     ("bumper_r",(z>bumper)&(y<.60),[0,.44,tail])]
        else:
            if prefix=="roadster":
                attrs["POSITION"][attrs["POSITION"][:,2]<0]+=np.array([0,.17,-1.06])
            masks = [("plate_front",z<0,[0,.45,nose]),("plate_rear",z>0,[0,.60,tail])]
        keep = np.ones(len(faces),bool)
        for name, mask, pivot in masks:
            indices, local = np.unique(faces[mask].flatten(),return_inverse=True)
            part(name,{k:v[indices] for k,v in attrs.items()},local,p["material"],pivot)
            keep &= ~mask
        if keep.any():
            p["indices"]=accessor(faces[keep].flatten(),"SCALAR")
        else:
            p["remove"]=True
    mesh=doc["meshes"][body["mesh"]]
    mesh["primitives"]=[p for p in mesh["primitives"] if "remove" not in p]

    # Fixed calipers follow the disc radius. The wheel spin pivots stay independent.
    caliper = append("materials",dict(name="caliper",pbrMetallicRoughness=dict(
        baseColorFactor=[.52,.025,.01,1],metallicFactor=.65,roughnessFactor=.28)))
    rename={prefix+suffix:name for suffix,name in {
        "":"vehicle", ".body":"chassis",".door.left":"door_fl",".door.right":"door_fr",
        ".door.rear_left":"door_rl",".door.rear_right":"door_rr",
        ".steering":"steering_wheel",".interior":"cockpit"}.items()}
    for axle in ("front","rear"):
        for side,s in [("left",-1),("right",1)]:
            pos = axle[0]+side[0]
            key = prefix+".wheel."+axle+"."+side
            x,h,z = named[key+(".steer" if axle=="front" else "")]["translation"]
            x-=s*.04
            rename[key]="wheel_"+pos
            rename[key+".steer"]="steer_"+pos
            verts, normals, uv, faces = [],[],[],[]
            for i,t in enumerate(np.linspace(-.57,.57,33)):
                for j,u in enumerate(np.linspace(0,2*np.pi,17)):
                    r=.139+.028*np.cos(u)
                    verts.append([x+.036*np.sin(u),h+r*np.sin(t),z+r*np.cos(t)])
                    normals.append([np.sin(u),np.cos(u)*np.sin(t),np.cos(u)*np.cos(t)])
                    uv.append([i/32,j/16])
                    a=i*17+j
                    if i*j:
                        faces.extend([a-18,a-1,a,a-18,a,a-17])
            part("caliper_"+pos,{"POSITION":np.array(verts),"NORMAL":normals,"TEXCOORD_0":uv},
                 np.array(faces),caliper,[x,h,z])
    for n in nodes:
        n["name"]=rename.get(n["name"],n["name"])
    root.pop("extras",None)

    # Tileable microflake finish, normal and packed AO/roughness/metallic maps.
    def texture(rgb):
        image = append("images",dict(bufferView=view(png(rgb)),mimeType="image/png"))
        return dict(index=append("textures",dict(source=image)))

    noise=np.random.default_rng(68).normal(size=(256,256,3)).clip(-2,2)
    paint=doc["materials"][0]
    pbr=paint["pbrMetallicRoughness"]
    pbr.update(baseColorTexture=texture(244+noise*5),roughnessFactor=1,metallicFactor=1)
    pbr["metallicRoughnessTexture"]=texture([246,60,172]+noise*[4,6,9])
    paint["occlusionTexture"]=pbr["metallicRoughnessTexture"]
    paint["normalTexture"]=texture([128,128,254]+noise*[5,5,.25])
    paint["extensions"]["KHR_materials_clearcoat"]["clearcoatTexture"]=texture(248+noise*3)
    # Repack only referenced accessors after splitting, retaining the shared LOD buffers.
    references=[]
    for mesh in doc["meshes"]:
        for primitive in mesh["primitives"]:
            references.append((primitive,"indices"))
            references.extend((primitive["attributes"],key) for key in primitive["attributes"])
    used=sorted({obj[key] for obj,key in references})
    remap={old:new for new,old in enumerate(used)}
    doc["accessors"]=[doc["accessors"][i] for i in used]
    for obj,key in references:obj[key]=remap[obj[key]]
    sources=doc["accessors"]+doc["images"]
    old_views,old_blob=doc["bufferViews"],blob
    doc["bufferViews"],blob=[],bytearray()
    remap={}
    for source_view in sources:
        key=source_view["bufferView"]
        if key not in remap:
            info=old_views[key]
            start=info.get("byteOffset",0)
            remap[key]=view(old_blob[start:start+info["byteLength"]])
        source_view["bufferView"]=remap[key]
    blob.extend(bytes(-len(blob)%4))
    doc["buffers"][0]["byteLength"]=len(blob)
    data=json.dumps(doc,separators=(",",":")).encode()
    data+=b" "*(-len(data)%4)
    destination.mkdir(exist_ok=True,parents=True)
    (destination/source.name).write_bytes(struct.pack("<5I",0x46546C67,2,28+len(data)+len(blob),len(data),0x4E4F534A)
        +data+struct.pack("<II",len(blob),0x004E4942)+blob)


if __name__=="__main__":
    import tomllib
    for vehicle in tomllib.loads(Path("assets/vehicles/catalog.toml").read_text())["vehicle"]:
        normalize(Path(".local/coach/out")/vehicle["id"]/vehicle["model"],Path(sys.argv[-1]))
