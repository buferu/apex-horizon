"""Inspect the actual LOD0 GLB data, including the moving nodes and paint maps."""
import sys
from pathlib import Path
import tomllib
import numpy as np
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"asset_pipeline"))
from normalize_car import read, array


def check(path):
    doc,buf=read(path)
    nodes={n["name"]:n for n in doc["nodes"]}
    required="chassis cockpit steering_wheel door_fl door_fr hood trunk bumper_f bumper_r plate_front plate_rear".split()
    required.extend(prefix+pos for prefix in ("wheel_","caliper_") for pos in ("fl","fr","rl","rr"))
    if path.stem=="saloon68":required.extend(["door_rl","door_rr"])
    assert "vehicle" in nodes
    tri={}
    for name in required:
        mesh=doc["meshes"][nodes[name]["mesh"]]
        tri[name]=0
        for p in mesh["primitives"]:
            pos,norm,uv=[array(doc,buf,p["attributes"][k]) for k in ("POSITION","NORMAL","TEXCOORD_0")]
            assert len(pos)==len(norm)==len(uv) and all(np.isfinite(a).all() for a in (pos,norm,uv)),name
            assert np.allclose(np.linalg.norm(norm,axis=1),1,atol=.01),name
            indices=array(doc,buf,p["indices"])
            assert indices.max()<len(pos) and len(indices)%3==0,name
            tri[name]+=len(indices)//3
        assert tri[name]>0
    assert tri["chassis"]>60000 and tri["cockpit"]>10000 and sum(tri.values())>150000
    for pos in ["fl","fr","rl","rr"]:
        wheel=nodes["wheel_"+pos]
        pivot=nodes["steer_"+pos] if pos[0]=="f" else wheel
        center=pivot["translation"]
        assert len(wheel["extensions"]["MSFT_lod"]["ids"])==3
        assert tri["wheel_"+pos]>2000 and 0.6<abs(center[0])<1.1 and .25<center[1]<.5
        points=np.vstack([array(doc,buf,p["attributes"]["POSITION"]) for p in doc["meshes"][wheel["mesh"]]["primitives"]])
        assert abs(np.linalg.norm(points[:,1:],axis=1).max()-center[1])<.02
    paint=next(m for m in doc["materials"] if m["name"].endswith(".paint"))
    pbr=paint["pbrMetallicRoughness"]
    for binding in [pbr["baseColorTexture"],pbr["metallicRoughnessTexture"],paint["normalTexture"],
                    paint["occlusionTexture"],paint["extensions"]["KHR_materials_clearcoat"]["clearcoatTexture"]]:
        source=doc["textures"][binding["index"]]["source"]
        view=doc["bufferViews"][doc["images"][source]["bufferView"]]
        assert view["byteLength"]>1024 and view["byteOffset"]+view["byteLength"]<=len(buf)
    print(path,sum(tri.values()),"triangles on required parts")


def check_engines(path):
    doc,buf=read(path)
    nodes={n["name"]:n for n in doc["nodes"]}
    for name in ("bay","v8","sport","six"):
        mesh=doc["meshes"][nodes[name]["mesh"]]
        assert len(mesh["primitives"])>=4
        triangles=0
        for p in mesh["primitives"]:
            pos,norm,uv=[array(doc,buf,p["attributes"][k]) for k in ("POSITION","NORMAL","TEXCOORD_0")]
            assert len(pos)==len(norm)==len(uv) and all(np.isfinite(a).all() for a in (pos,norm,uv))
            assert np.allclose(np.linalg.norm(norm,axis=1),1,atol=.01),name
            assert np.max(np.abs(pos))<1.1
            indices=array(doc,buf,p["indices"])
            assert indices.max()<len(pos) and len(indices)%3==0
            triangles+=len(indices)//3
        assert triangles>10000
        print(name, triangles, "triangles")


if __name__=="__main__":
    folder=Path(sys.argv[1]) if len(sys.argv)>1 else Path("assets/vehicles")
    catalog=tomllib.loads(Path("assets/vehicles/catalog.toml").read_text())["vehicle"]
    assert catalog
    check_engines(folder/'engines.glb')
    for car in catalog:check(folder/car["model"])
