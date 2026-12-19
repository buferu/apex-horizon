"""Normalize the CC0 muscle68 after Blender's four-level export. Run in Blender or CPython + numpy."""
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


def normalize(source, destination):
    doc, blob = read(source)
    if doc["asset"].get("copyright") != "CC0-1.0":
        raise ValueError("Unexpected source")
    nodes = doc["nodes"]
    named = {n["name"]:n for n in nodes}
    root = named["muscle"]
    body = named["muscle.body"]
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
        if mat not in ("muscle.paint","muscle.chrome","muscle.whitewall"):
            continue
        attrs = {k:array(doc,blob,i) for k,i in p["attributes"].items()}
        faces = array(doc,blob,p["indices"]).reshape(-1,3)
        x,y,z = attrs["POSITION"][faces].mean(axis=1).T
        if mat=="muscle.paint":
            masks = [("hood",(abs(x)<.68)&(z<-.39)&(z>-2.23)&(y>.85),[0,1,-.39]),
                     ("trunk",(abs(x)<.67)&(z>1.96)&(z<2.33)&(y>.96),[0,1,1.96])]
        elif mat=="muscle.chrome":
            masks = [("bumper_f",(z<-2.18)&(y<.56),[0,.43,-2.36]),
                     ("bumper_r",(z>2.18)&(y<.60),[0,.44,2.38])]
        else:
            masks = [("plate_front",z<0,[0,.45,-2.45]),("plate_rear",z>0,[0,.60,2.4])]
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
    rename={"muscle.body":"chassis","muscle.door.left":"door_fl","muscle.door.right":"door_fr",
            "muscle.steering":"steering_wheel","muscle.interior":"cockpit"}
    for axle,z in [("front",-1.41),("rear",1.33)]:
        for side,s in [("left",-1),("right",1)]:
            pos = axle[0]+side[0]
            key = "muscle.wheel."+axle+"."+side
            rename[key]="wheel_"+pos
            rename[key+".steer"]="steer_"+pos
            verts, normals, uv, faces = [],[],[],[]
            for i,t in enumerate(np.linspace(-.57,.57,33)):
                for j,u in enumerate(np.linspace(0,2*np.pi,17)):
                    r=.139+.028*np.cos(u)
                    verts.append([s*.72+.036*np.sin(u),.33+r*np.sin(t),z+r*np.cos(t)])
                    normals.append([np.sin(u),np.cos(u)*np.sin(t),np.cos(u)*np.cos(t)])
                    uv.append([i/32,j/16])
                    a=i*17+j
                    if i*j:
                        faces.extend([a-18,a-1,a,a-18,a,a-17])
            part("caliper_"+pos,{"POSITION":np.array(verts),"NORMAL":normals,"TEXCOORD_0":uv},
                 np.array(faces),caliper,[s*.72,.33,z])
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
    blob.extend(bytes(-len(blob)%4))
    doc["buffers"][0]["byteLength"]=len(blob)
    data=json.dumps(doc,separators=(",",":")).encode()
    data+=b" "*(-len(data)%4)
    destination.mkdir(exist_ok=True,parents=True)
    (destination/"muscle68.glb").write_bytes(struct.pack("<5I",0x46546C67,2,28+len(data)+len(blob),len(data),0x4E4F534A)
        +data+struct.pack("<II",len(blob),0x004E4942)+blob)


if __name__=="__main__":
    normalize(Path(".local/coach/out/muscle68/muscle68.glb"),Path(sys.argv[-1]))
