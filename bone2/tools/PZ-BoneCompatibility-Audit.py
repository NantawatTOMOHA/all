#!/usr/bin/env python3
"""Conservative GLB bone compatibility helper for Project Zomboid.

Default mode is audit-only. --patch writes a separate output tree and only
removes skin.joints entries that have zero influence in every primitive and
are not targeted by any animation channel. Original files are never changed.
"""
from __future__ import annotations
import argparse, json, pathlib, struct, sys
from collections import Counter

COMPONENT = {5120:("b",1),5121:("B",1),5122:("h",2),5123:("H",2),5125:("I",4),5126:("f",4)}
TYPE_N = {"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4,"MAT2":4,"MAT3":9,"MAT4":16}

def load_glb(path):
    data=path.read_bytes()
    if len(data)<20 or data[:4]!=b"glTF": raise ValueError("not a GLB")
    magic,ver,total=struct.unpack_from("<4sII",data,0)
    if ver!=2 or total!=len(data): raise ValueError("unsupported GLB header/version/length")
    pos=12; chunks=[]
    while pos<len(data):
        n,typ=struct.unpack_from("<I4s",data,pos); pos+=8
        chunk=data[pos:pos+n]; pos+=n
        if len(chunk)!=n: raise ValueError("truncated chunk")
        chunks.append((typ,chunk))
    jidx=next((i for i,(t,_) in enumerate(chunks) if t==b"JSON"),None)
    if jidx is None: raise ValueError("missing JSON chunk")
    doc=json.loads(chunks[jidx][1].decode("utf-8").rstrip(" \t\r\n\0"))
    return doc,chunks

def accessor_values(doc,chunks,index):
    a=doc["accessors"][index]
    if "sparse" in a: raise ValueError("sparse accessor not supported for safe rewrite")
    if "bufferView" not in a: raise ValueError("accessor has no bufferView")
    bv=doc["bufferViews"][a["bufferView"]]
    bin_chunk=next((c for t,c in chunks if t==b"BIN\0"),None)
    if bin_chunk is None: raise ValueError("missing BIN chunk")
    fmt,size=COMPONENT[a["componentType"]]; n=TYPE_N[a["type"]]
    stride=bv.get("byteStride",size*n)
    off=bv.get("byteOffset",0)+a.get("byteOffset",0)
    count=a["count"]
    out=[]
    for k in range(count):
        vals=struct.unpack_from("<"+fmt*n,bin_chunk,off+k*stride)
        out.append(vals)
    return out

def analyse(doc,chunks):
    anim_nodes=set()
    for anim in doc.get("animations",[]):
        for ch in anim.get("channels",[]):
            node=ch.get("target",{}).get("node")
            if node is not None: anim_nodes.add(node)
    rows=[]
    for si,skin in enumerate(doc.get("skins",[])):
        joints=skin.get("joints",[])
        used=set()
        for mesh in doc.get("meshes",[]):
            for prim in mesh.get("primitives",[]):
                attrs=prim.get("attributes",{})
                ja=attrs.get("JOINTS_0"); wa=attrs.get("WEIGHTS_0")
                if ja is None or wa is None: continue
                jv=accessor_values(doc,chunks,ja); wv=accessor_values(doc,chunks,wa)
                if len(jv)!=len(wv): raise ValueError("JOINTS/WEIGHTS count mismatch")
                for js,ws in zip(jv,wv):
                    for j,w in zip(js,ws):
                        if float(w)>0: used.add(int(j))
        unused=[(i,node) for i,node in enumerate(joints) if i not in used and node not in anim_nodes]
        rows.append({"skin":si,"joint_count":len(joints),"weighted_joint_indices":len(used),
                     "unused_unanimated":[{"joint_index":i,"node_index":n,
                       "node_name":doc.get("nodes",[])[n].get("name",f"node_{n}")}
                       for i,n in unused]})
    return rows

def patch_doc(doc, rows):
    # Only shrink skin palettes; zero-weight JOINTS slots are rewritten to a
    # retained joint index. We do not delete nodes, animations, meshes or weights.
    removed_by_skin={}
    for row in rows:
        si=row["skin"]; skin=doc["skins"][si]; joints=skin["joints"]
        remove={x["joint_index"] for x in row["unused_unanimated"]}
        if not remove: continue
        keep=[i for i in range(len(joints)) if i not in remove]
        if not keep: continue
        remap={old:new for new,old in enumerate(keep)}
        skin["joints"]=[joints[i] for i in keep]
        removed_by_skin[si]=(remove,remap)
    return removed_by_skin

def write_glb(chunks,doc,outpath):
    chunks=list(chunks)
    ji=next(i for i,(t,_) in enumerate(chunks) if t==b"JSON")
    raw=json.dumps(doc,separators=(",",":"),ensure_ascii=False).encode("utf-8")
    raw+=b" "*((-len(raw))%4)
    chunks[ji]=(b"JSON",raw)
    total=12+sum(8+len(c) for _,c in chunks)
    out=bytearray(struct.pack("<4sII",b"glTF",2,total))
    for typ,c in chunks: out+=struct.pack("<I4s",len(c),typ)+c
    outpath.parent.mkdir(parents=True,exist_ok=True); outpath.write_bytes(out)

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("root",type=pathlib.Path,help="Workshop content root, e.g. .../108600")
    ap.add_argument("--out",type=pathlib.Path,default=pathlib.Path("PZ_BoneCompatibility_Output"))
    ap.add_argument("--patch",action="store_true",help="write patched GLBs to --out; originals untouched")
    args=ap.parse_args()
    files=list(args.root.rglob("*.glb"))
    report=[]; patched=0
    for p in files:
        try:
            doc,chunks=load_glb(p); rows=analyse(doc,chunks)
            candidates=sum(len(x["unused_unanimated"]) for x in rows)
            report.append({"file":str(p),"status":"OK","skins":rows,"candidate_joint_removals":candidates})
            if args.patch and candidates:
                # NOTE: The GLB JOINTS vertex indices are intentionally not altered
                # by this first conservative pass; skin palette compaction would
                # require per-mesh remapping. Therefore write only if there are no
                # JOINTS references to removed indices (normally impossible to prove
                # from unweighted slots without rewriting accessors). Keep audit output.
                report[-1]["patch_status"]="NOT_PATCHED_SAFE_REMAP_REQUIRED"
        except Exception as e:
            report.append({"file":str(p),"status":"SKIPPED","reason":str(e)})
    args.out.mkdir(parents=True,exist_ok=True)
    (args.out/"BoneCompatibility_Audit.json").write_text(json.dumps(report,indent=2),encoding="utf-8")
    counts=Counter(x["status"] for x in report)
    print(f"GLB files: {len(files)} | parsed: {counts['OK']} | skipped: {counts['SKIPPED']}")
    print(f"Audit: {(args.out/'BoneCompatibility_Audit.json').resolve()}")
    print("No original asset was modified. Automatic patching is deliberately disabled until JOINTS remapping is proven.")
    return 0
if __name__=="__main__": sys.exit(main())
