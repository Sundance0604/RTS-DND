// Offline storage provider for the local 1.30.x installation.
// Use the TFT root, not the smaller melee_v0 or custom_v0 override tables.
import koffi from 'koffi';
import {fileURLToPath} from 'node:url';
import path from 'node:path';

export class CascSource {
  constructor(gameDir) {
    const dll=fileURLToPath(new URL('../vendor/stormlib/CascLib.dll',import.meta.url));
    const lib=koffi.load(dll);
    this.api=Object.fromEntries([
      'bool CascOpenStorage(str path, uint32 locale, _Out_ void ** storage)',
      'bool CascCloseStorage(void * storage)',
      'void * CascFindFirstFile(void * storage, str mask, void * result, str list)',
      'bool CascFindNextFile(void * search, void * result)',
      'bool CascFindClose(void * search)',
      'bool CascOpenFile(void * storage, str name, uint32 locale, uint32 flags, _Out_ void ** file)',
      'bool CascCloseFile(void * file)',
      'uint32 CascGetFileSize(void * file, void * high)',
      'bool CascReadFile(void * file, void * output, uint32 count, _Out_ uint32 * actual)',
    ].map(sig=>[sig.match(/Casc\w+/)[0],lib.func(sig)]));
    const holder=[null];
    if(!this.api.CascOpenStorage(path.resolve(gameDir),0x40,holder)) throw Error('Cannot open offline CASC storage');
    this.storage=holder[0];
    this.index=new Map();
    try { this.indexFiles(); } catch(e) {this.close();throw e;}
  }
  indexFiles() {
    const result=Buffer.alloc(4096);
    const h=this.api.CascFindFirstFile(this.storage,'*',result,null);
    if(!h || koffi.address(h)===0xffffffffffffffffn) throw Error('CASC directory unavailable');
    try {
      do {
        const filename=result.toString('utf8',0,result.indexOf(0));
        const m=/^(war3\.mpq|zhcn-war3local\.mpq):([^:]+)$/i.exec(filename);
        if(!m) continue;
        const key=m[2].replaceAll('\\','/').toLowerCase();
        if(/^(?:custom_v\d|melee_v\d)\//.test(key) || key.includes('..')) continue;
        const priority=m[1].toLowerCase().startsWith('zhcn')?1:0;
        const candidates=this.index.get(key)||[];
        candidates[priority]={filename,pkg:m[1],priority};
        this.index.set(key,candidates);
      } while(this.api.CascFindNextFile(h,result));
    } finally {this.api.CascFindClose(h);}
  }
  list() {return Array.from(this.index.keys()).sort();}
  read(logical) {
    const choices=this.index.get(logical.replaceAll('\\','/').toLowerCase())||[];
    for (const candidate of [choices[1],choices[0]]) {
      const out=[null];
      if(!candidate || !this.api.CascOpenFile(this.storage,candidate.filename,0,0,out)) continue;
      try {
        const size=this.api.CascGetFileSize(out[0],null);
        if(size>128*1024*1024) throw Error('Unexpected CASC entry size: '+logical);
        const bytes=Buffer.alloc(size), got=[0];
        if(size && (!this.api.CascReadFile(out[0],bytes,size,got) || got[0]!==size)) continue;
        return {logical_path:logical,bytes,source_package:'CASC/'+candidate.pkg,overlay_priority:candidate.priority};
      } finally {this.api.CascCloseFile(out[0]);}
    }
    throw Error('source_dependency_missing: '+logical);
  }
  close(){if(this.storage) this.api.CascCloseStorage(this.storage);this.storage=null;}
}
