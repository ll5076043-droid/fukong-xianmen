const fs=require('fs'),vm=require('vm'),path=require('path');const [source,out]=process.argv.slice(2);let S={},a=7,rn=0;
function rnd(){a|=0;a=a+0x6D2B79F5|0;let t=Math.imul(a^a>>>15,1|a);t=t+Math.imul(t^t>>>7,61|t)^t;rn++;return((t^t>>>14)>>>0)/4294967296}
const math=Object.create(Math);math.random=rnd;const clone=x=>JSON.parse(JSON.stringify(x));
function make(seed){const sur='李王张刘陈杨赵黄周吴徐孙胡朱高林何郭马罗',giv='清玄云鹤松竹梅兰一无子道若灵虚长青白紫明安然宁远舟溪山风月',n=Math.floor(seed*1000);return {realm:0,xp:0,job:'idle',isl:0,seed,secl:0,comp:Math.floor(seed*37)%31,bone:Math.floor(seed*53)%21,name:sur[n%sur.length]+giv[(n*7+3)%giv.length]+(n%3?giv[(n*13+5)%giv.length]:''),rank:1,peak:-1,away:false}}
const G={get S(){return S},XP_NEED:[12,40,150,400,1000,2400],capOf(){return [0,6,8,10,12,15][S.level]+S.buildings.filter(b=>b.type==='dorm').reduce((n,b)=>n+4+2*(b.lvl-1),0)},paint(){},addDisciple(){const d=make(rnd()*10);S.disciples.push(d);return d}};
const ctx={window:{__game:G},console,Math:math,localStorage:{setItem(){}}};vm.createContext(ctx);vm.runInContext(fs.readFileSync(source,'utf8'),ctx);const X=ctx.window.__XWI;
class Dummy {makeTranslation(){return this}}
ctx.THREE=Object.fromEntries(['Matrix4','Quaternion','Euler','Vector3','Color'].map(k=>[k,Dummy]));
vm.runInContext(fs.readFileSync(path.join(path.dirname(source),'world-ext.js'),'utf8').replace('X.EXT={','window.__talent=TALENT;window.__ach=ACH.map(a=>a.slice(0,3));X.EXT={'),ctx);
vm.runInContext(fs.readFileSync(path.join(path.dirname(source),'world-war.js'),'utf8'),ctx);
fs.writeFileSync(path.join(out,'../data/world_ext_templates.json'),JSON.stringify({scripts:X.SCRIPTS,talent:ctx.window.__talent,ach:ctx.window.__ach}));
