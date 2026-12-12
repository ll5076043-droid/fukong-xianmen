// Executes the original, unmodified world-core.js in Node VM; no browser or network.
const fs=require('fs'),vm=require('vm'),path=require('path');
const [source,outdir]=process.argv.slice(2),src=fs.readFileSync(source,'utf8');
let state={day:5,t:.3,res:{stone:1234}},a=7,rn=0;
const math=Object.create(Math);math.random=()=>{a|=0;a=a+0x6D2B79F5|0;let t=Math.imul(a^a>>>15,1|a);t=t+Math.imul(t^t>>>7,61|t)^t;rn++;return((t^t>>>14)>>>0)/4294967296};
const ctx={window:{__game:{get S(){return state}}},console,Math:math,localStorage:{setItem(){}}};vm.createContext(ctx);vm.runInContext(src,ctx);const X=ctx.window.__XWI;
const clone=v=>JSON.parse(JSON.stringify(v));const cases=[];
function add(name,raw,seed=7){cases.push({name,op:'sanitize',raw:clone(raw),seed,state:clone(state)})}
for(const seed of [7,2024,99991,0,4294967295])cases.push({name:'new_'+seed,op:'new',seed,state:clone(state)});
a=11;rn=0;const base=X.newWorld();
add('roundtrip',base);add('version_null',null);add('version_string',{...base,v:'1'});add('version_bool',{...base,v:true});add('version_unknown',{...base,v:2});add('no_fac',{v:1,regions:base.regions});add('short_regions',{...base,regions:[]});add('short_fac',{...base,fac:[]});
add('minimal',{v:1,fac:Array.from({length:8},()=>({})),regions:Array.from({length:9},()=>({}))});
for(const v of [null,'bad',false,{},[]]){const w=clone(base);for(const k of ['wars','treaties','contracts','missions','evq','chain','chron','alog','offers'])w[k]=v;add('repair_lists_'+JSON.stringify(v),w)}
for(const v of [null,'bad',false]){const w=clone(base);w.d=v;w.buffs=v;w.inv=v;w.auc=v;w.stats=v;w.ai=v;add('repair_objects_'+JSON.stringify(v),w)}
let w=clone(base);for(const r of w.regions){delete r.stock;delete r.shock}for(const f of w.fac){delete f.rel;delete f.pow;f.wealth=-20}add('missing_region_faction_fields',w);
w=clone(base);for(const r of w.regions){for(const g of X.GK){r.stock[g]=0;r.shock[g]=-1}}for(const f of w.fac){f.rel={P:null};f.pow='bad';f.wealth=-1}add('invalid_numeric_fields',w);
w=clone(base);for(const f of w.fac){f.pow=null;f.wealth='12'}for(const r of w.regions){r.stock.herb='5';r.shock.herb='2'}add('legacy_numeric_coercions',w);
w=clone(base);w.ai={persona:'bad',td:null,sg:5,reports:Array.from({length:30},(_,i)=>i),annals:Array.from({length:50},(_,i)=>i),npc:[]};add('ai_repair_and_history_caps',w);
w=clone(base);w.ai={persona:'cibei',td:{last:10},sg:{last:4},reports:[{d:1,t:'报告'}],annals:['历史'],npc:{npc1:{memory:'保留'}},unknown:'preserve'};w.provider='rules';w.x={br:{4:{lvl:3}},ww:{wr:[{txt:'历史战报'}]}};w.custom={deep:['不能丢']};add('preserve_extensions_unknowns',w);
for(const key of ['regions','fac']){w=clone(base);w[key][0]=null;add('reject_nested_null_'+key,w)}
w=clone(base);w.regions[0].stock='broken';add('reject_string_stock',w);
const expected=[];
for(const c of cases){state=clone(c.state);a=c.seed;rn=0;let world=null,throws=false;try{world=c.op==='new'?X.newWorld():X.sanitize(clone(c.raw))}catch(e){throws=true}expected.push({name:c.name,world:clone(world),rn,throws})}
fs.writeFileSync(path.join(outdir,'world_state_cases.json'),JSON.stringify(cases));fs.writeFileSync(path.join(outdir,'world_state_js.json'),JSON.stringify(expected));console.log('WORLD_ORACLE_DONE',cases.length);
