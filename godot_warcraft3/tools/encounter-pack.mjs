// Build a private art pack from the local installation using the upstream importer.
import fs from 'node:fs';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {spawnSync} from 'node:child_process';
import {CascSource} from './mpq-extract/src/casc-source.js';
import {REPLACEABLE_DEFAULTS} from './asset-convert/src/mdx-materials.js';
import {prepareSourceImport} from './asset-convert/src/runtime-source-import.mjs';
import {blpBufferToPng} from './asset-convert/src/convert-blp.js';

const root = fileURLToPath(new URL('../',import.meta.url));
const app = path.join(root,'apps/game');
const outDir = path.join(root,'.local/encounter');
const [gameDir,engine] = process.argv.slice(2);
if (!engine || !gameDir) throw Error('Expected installation path and Godot .NET executable');
REPLACEABLE_DEFAULTS[31]='ReplaceableTextures/LordaeronTree/LordaeronSummerTree.blp';
const models = {
  unit_footman:'units/human/footman/footman',
  unit_grunt:'units/orc/grunt/grunt',
  unit_heropaladin:'units/human/heropaladin/heropaladin',
  unit_priest:'units/human/priest/priest',
  unit_sorceress:'units/human/sorceress/sorceress',
  unit_herolich:'units/undead/herolich/herolich',
  unit_herodemonhunter:'units/nightelf/herodemonhunter/herodemonhunter',
  unit_heroblademaster:'units/orc/heroblademaster/heroblademaster',
  unit_bandit:'units/creeps/bandit/bandit',
  king:'units/human/heromountainking/heromountainking',
  mage:'units/human/heroarchmage/heroarchmage',
  rogue:'units/nightelf/herowarden/herowarden',
  water:'units/human/waterelemental/waterelemental',
  tree:'doodads/terrain/lordaerontree/lordaerontree0',
  rock:'doodads/lordaeronsummer/rocks/lords_rock/lords_rock0',
  clap:'abilities/spells/human/thunderclap/thunderclapcaster',
  ice:'abilities/spells/human/blizzard/blizzardtarget',
  fan:'abilities/spells/nightelf/fanofknives/fanofknivescaster',
  teleport:'abilities/spells/nightelf/blink/blinktarget',
  hammer:'abilities/spells/human/stormbolt/stormboltmissile',
  net_fx:'abilities/spells/orc/ensnare/ensnaretarget',
  net_flight:'abilities/spells/orc/ensnare/ensnaremissile',
  dart_fx:'abilities/spells/nightelf/shadowstrike/shadowstrikemissile',
  heal_fx:'abilities/spells/human/holybolt/holyboltspecialart',
  splash:'abilities/weapons/waterelementalmissile/waterelementalmissile'
};
const textures = {grass:'terrainart/lordaeronsummer/lords_grass', dirt:'terrainart/lordaeronsummer/lords_dirt'};
for (const key of Object.keys(models).filter(k=>k.startsWith('unit_'))) {
  const icon = key.slice(5);
  textures[icon] = 'replaceabletextures/commandbuttons/btn'+icon;
}
for (const icon of ['heromountainking','heroarchmage','herowarden','summonwaterelemental','stormbolt','thunderclap','blizzard','fanofknives','blink',
  'cleavingattack','unholystrength','healingsalve','berserk','innerfire','acidbomb','firebolt','bloodlust','sleep','ensnare','poisonarrow','holybolt']) {
  textures[icon] = 'replaceabletextures/commandbuttons/btn'+icon;
}
fs.mkdirSync(outDir,{recursive:true});
const reader = new CascSource(gameDir);
let prep;
try {
  for(const [key,src] of Object.entries(textures))
    fs.writeFileSync(path.join(outDir,key+'.png'),blpBufferToPng(reader.read(src+'.blp').bytes));
  prep = await prepareSourceImport({gameDir,outDir,source:reader,
    request:{request_version:1, models:Object.values(models).map(s=>s+'.mdx')}});
} finally { reader.close(); }
const batch = path.join(outDir,'batch.json'), result=path.join(outDir,'result.json');
const tasks=JSON.parse(fs.readFileSync(prep.manifest_path)).tasks;
const compiled={results:[]};
for(let offset=0;offset<tasks.length;offset+=16) {
fs.writeFileSync(batch,JSON.stringify(tasks.slice(offset,offset+16)));
const worker=spawnSync(engine,['--headless','--path',app,'--log-file',path.join(outDir,'compile.log'),
  'res://boot.tscn','--','--asset-worker-batch',batch,'--asset-worker-result',result],{stdio:'inherit'});
if(worker.status!==0) throw worker.error ?? Error('Compile failed, check '+result);
compiled.results.push(...JSON.parse(fs.readFileSync(result)).results);
}
fs.writeFileSync(result,JSON.stringify(compiled));
const pack={};
for(const [key,id] of Object.entries(models)) {
  const row=compiled.results.find(r=>r.asset_id===id);
  if(!row?.ok || !fs.existsSync(row.output_scene)) throw Error('Missing scene '+id);
  pack[key]=path.relative(outDir,row.output_scene).replaceAll('\\','/');
}
for(const key of Object.keys(textures)) pack[key]=key+'.png';
fs.writeFileSync(path.join(outDir,'index.json'),JSON.stringify(pack,null,2));
console.log('Local encounter art ready',Object.keys(pack).length);
