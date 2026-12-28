// node tools/prepare_akali.mjs D:/download/akali.glb
// Drop facial, prop and FX tracks before Godot import. Keep the source skin and
// bind transforms intact. Output is local, never placed inside res://.
import fs from 'node:fs';
import {fileURLToPath} from 'node:url';
const input=fs.readFileSync(process.argv[2]);
if (input.toString('ascii',0,4)!=='glTF'||input.readUInt32LE(4)!==2) throw Error('Expected a GLB 2.0 file');
const end=20+input.readUInt32LE(12);
const doc=JSON.parse(input.toString('utf8',20,end));
const raw=input.subarray(end);
const required=/^(Root|Pelvis|Spine[12]|Neck|Head|[LR]_(Clavicle|Shoulder|Elbow|Hand|Hip|KneeUpper|KneeLower|Foot|Toe))$/;
const keep=new Set(doc.nodes.flatMap((n,i)=>required.test(n.name)?[i]:[]));
if(keep.size!==24)throw Error('Unexpected Akali rig');
const old=doc.accessors;
const table=new Map();
doc.accessors=[];
function use(i){
 if(!table.has(i)){table.set(i,doc.accessors.length);doc.accessors.push(old[i]);}
 return table.get(i);
}
for(const skin of doc.skins)skin.inverseBindMatrices=use(skin.inverseBindMatrices);
for(const m of doc.meshes)for(const prim of m.primitives){
 prim.indices=use(prim.indices);
 for(const attr in prim.attributes)prim.attributes[attr]=use(prim.attributes[attr]);
}
// Two zero-duration poses and five repeated body tracks in this export.
const skip=new Set(['Spell4','Spell4_Out','passive_activate','passive_activateunderlay','Passive_Run_-180','Passive_Run_-45','Recall_Winddown']);
doc.animations=doc.animations.filter(a=>!skip.has(a.name));
for(const anim of doc.animations){
 const samplers=anim.samplers;
 anim.samplers=[];
 anim.channels=anim.channels.filter(c=>keep.has(c.target.node));
 for(const c of anim.channels){
  const s=samplers[c.sampler];
  c.sampler=anim.samplers.length;
  anim.samplers.push({...s,input:use(s.input),output:use(s.output)});
 }
}
const json=Buffer.from(JSON.stringify(doc));
const pad=Buffer.alloc((4-json.length%4)%4,32);
const head=Buffer.from(input.subarray(0,20));
head.writeUInt32LE(json.length+pad.length,12);
head.writeUInt32LE(20+json.length+pad.length+raw.length,8);
const out=fileURLToPath(new URL('../.local/motion/akali-source.glb',import.meta.url));
fs.writeFileSync(out,Buffer.concat([head,json,pad,raw]));
console.log(doc.animations.length,'clips,',keep.size,'body joints,',doc.accessors.length,'accessors');
