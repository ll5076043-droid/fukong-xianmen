// Extract static tables from the owner's original source, without modifying it.
// node tools/export_world_data.cjs <world-core.js> <data/world_data.json>
const fs=require('fs'),vm=require('vm');const [source,out]=process.argv.slice(2);
const src=fs.readFileSync(source,'utf8');if(!src.includes('X.newAI=newAI;'))throw Error('Source layout changed');
const ctx={window:{__game:{S:{day:1,t:.3,res:{stone:0}}}},console,Math,localStorage:{setItem(){}}};vm.createContext(ctx);
vm.runInContext(src.replace('X.newAI=newAI;','X.CAMP_REL=CAMP_REL;X.PREL0=PREL0;X.newAI=newAI;'),ctx);
const defs={};for(const k of ['GOODS','GK','SITE','REG','FAC','CAMP','TRAIT','MKIND','AUC_ITEMS','CAMP_REL','PREL0'])defs[k]=ctx.window.__XWI[k];
fs.writeFileSync(out,JSON.stringify(defs));console.log('WORLD_DATA_EXPORTED',Object.keys(defs).length,'tables');
