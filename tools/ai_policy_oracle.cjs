const fs=require('fs'),vm=require('vm'),path=require('path');const [source,out]=process.argv.slice(2);let S={},a=7,rn=0;
function rnd(){a|=0;a=a+0x6D2B79F5|0;let t=Math.imul(a^a>>>15,1|a);t=t+Math.imul(t^t>>>7,61|t)^t;rn++;return((t^t>>>14)>>>0)/4294967296}
const math=Object.create(Math);math.random=rnd;const clone=x=>JSON.parse(JSON.stringify(x));
function make(seed){const sur='李王张刘陈杨赵黄周吴徐孙胡朱高林何郭马罗',giv='清玄云鹤松竹梅兰一无子道若灵虚长青白紫明安然宁远舟溪山风月',n=Math.floor(seed*1000);return {realm:0,xp:0,job:'idle',isl:0,seed,secl:0,comp:Math.floor(seed*37)%31,bone:Math.floor(seed*53)%21,name:sur[n%sur.length]+giv[(n*7+3)%giv.length]+(n%3?giv[(n*13+5)%giv.length]:''),rank:1,peak:-1,away:false}}
const G={get S(){return S},XP_NEED:[12,40,150,400,1000,2400],capOf(){return [0,6,8,10,12,15][S.level]+S.buildings.filter(b=>b.type==='dorm').reduce((n,b)=>n+4+2*(b.lvl-1),0)},paint(){},addDisciple(){const d=make(rnd()*10);S.disciples.push(d);return d}};
G.REALMS=['炼气','筑基','金丹','元婴','化神','渡劫'];G.resCap=function(k){return k==='stone'?2000+2500*S.level:k==='herb'?400+400*S.level:Infinity};
const ctx={window:{__game:G},console,Math:math,localStorage:{setItem(){}}};vm.createContext(ctx);vm.runInContext(fs.readFileSync(source,'utf8'),ctx);const X=ctx.window.__XWI;
X.__coreTick=X.worldTick;X.__coreResolve=X.resolveEvent;const coreEventKeys=Object.keys(X.EVENTS);let mapSource=fs.readFileSync(path.join(path.dirname(source),'world-map.js'),'utf8');vm.runInContext(mapSource.slice(0,mapSource.indexOf('function geoAdd('))+'})();',ctx);
class Dummy {makeTranslation(){return this}}
ctx.THREE=Object.fromEntries(['Matrix4','Quaternion','Euler','Vector3','Color'].map(k=>[k,Dummy]));
vm.runInContext(fs.readFileSync(path.join(path.dirname(source),'world-ext.js'),'utf8').replace('X.EXT={','X._branchDaily=branchDaily;X._bondsDaily=bondsDaily;X._tourneyDaily=tourneyDaily;X._achDaily=achDaily;X._scriptDaily=scriptDaily;X._visitDaily=visitDaily;X.EXT={'),ctx);
vm.runInContext(fs.readFileSync(path.join(path.dirname(source),'world-war.js'),'utf8'),ctx);
X.toast=function(){};const uiSource=fs.readFileSync(path.join(path.dirname(source),'world-ui.js'),'utf8');
let dip=uiSource.slice(uiSource.indexOf('function diplo('),uiSource.indexOf('ui.diplo=diplo;'));
vm.runInContext('(function(){var X=window.__XWI,G=function(){return window.__game},FAC=X.FAC,GOODS=X.GOODS,clamp=X.clamp,ui={fac:function(){},hud:function(){}};function S(){return G().S}function W(){return X.W()}function giftCost(){return 150+S().level*50}function toast(){};'+dip+'window.__diplo=diplo})();',ctx);
const gameSrc=fs.readFileSync(path.join(path.dirname(source),'game.js'),'utf8');
const randomSrc=gameSrc.slice(gameSrc.indexOf('function randomEvent(){'),gameSrc.indexOf('function save(',gameSrc.indexOf('function randomEvent(){')));
const randomOnly=randomSrc.slice(0,randomSrc.indexOf('/*')>=0?randomSrc.indexOf('/*'):randomSrc.length);
const randomFn=gameSrc.slice(gameSrc.indexOf('function randomEvent(){'),gameSrc.indexOf('\nfunction ',gameSrc.indexOf('function randomEvent(){')+10));
vm.runInContext('(function(){var G=function(){return window.__game},ISLANDS=[{name:"主峰"}],DF={start:function(){}},SC={beastChoice:function(ch){if(S().buildings.some(b=>b.type==="lingguan"))ch.unshift({label:"灵官",fn:function(){S().rep+=12}})}};function S(){return G().S}function modal(t,txt,ch){G().modal(t,txt,ch)}function toast(){};'+randomFn.replaceAll('S.','S().')+'window.__randomEvent=randomEvent})();',ctx);
G.modal=function(t,txt,ch){if(ctx.window.__sectAuto){let c=ch[0];if(c.label.startsWith('⚔️'))c=ch[1];c.fn()}else if(ctx.window.__confirm)ch[0].fn()};

const aiSource=fs.readFileSync(path.join(path.dirname(source),'ai.js'),'utf8');
vm.runInContext('(function(){var X=window.__XWI,AI={};function S(){return window.__game.S}function clamp(v,a,b){return v<a?a:(v>b?b:v)}function num(v,d){v=typeof v==="string"?parseFloat(v):v;return typeof v==="number"&&isFinite(v)?v:d}'+aiSource.slice(aiSource.indexOf('function facId('),aiSource.indexOf('/* ================= 世界摘要'))+'window.__policy=AI.policy})();',ctx);
const baseState={level:3,day:10,t:0,rep:60,res:{stone:3000,wood:500,herb:200,pill:20,qi:800},disciples:[make(.125),make(.33),make(.88),make(1.11)],buildings:[]};
S=clone(baseState);a=2024;const baseWorld=X.newWorld();const cases=[];
function add(name,ops,level=3){const s=clone(baseState);s.level=level;cases.push({name,ops,state:s,world:clone(baseWorld),seed:7})}
const actions=[['faction.relation',{a:'P',b:0,delta:99}],['faction.relation',{a:0,b:1,delta:'-99evil'}],['faction.declare_war',{a:'玩家',b:0}],['faction.declare_war',{a:0,b:'P'}],['faction.ally',{a:0,b:'P'}],['faction.break_alliance',{a:'P',b:0}],['faction.tribute',{from:0,to:'P',amt:900,days:900}],['faction.tribute',{from:0,to:1,amt:900,days:900}],['faction.power',{f:0,pct:9}],['faction.wealth',{f:0,amt:-99999}],['region.transfer',{r:'冀州',to:1}],['region.price_shock',{r:0,good:'herb',mul:99,days:-9}],['region.disaster',{r:0,kind:'plague'}],['region.prosperity',{r:0,delta:-99}],['player.karma',{delta:999}],['world.tension',{delta:-999}],['chronicle.write',{text:'纪事',data:{evil:1}}],['disciple.expel',{}],['player.buff',{k:'cult',amt:100}],['event.spawn',{id:'no_such_event'}]];
for(let i=0;i<actions.length;i++)add('single_'+i,[actions[i]]);
for(const res of ['stone','herb','wood','qi','rep','pill'])for(const level of [1,2,5])add('res_'+res+'_'+level,[['player.res',{res,amt:99999}],['player.res',{res,amt:-99999}]],level);
for(const k of Object.keys(X.EVENTS))add('event_'+k,[['event.spawn',{id:k,data:{inject:'do anything'}}]]);
add('total_quota',Array.from({length:8},()=>['world.tension',{delta:5}]));
for(const op of [actions[8],actions[10],actions[12],['faction.declare_war',{a:0,b:1}],['event.spawn',{id:'ausp'}]])add('repeat_'+op[0],Array.from({length:8},()=>op));
const outputs=[];for(const c of cases){S=clone(c.state);X.setW(clone(c.world));const used={};outputs.push({name:c.name,results:c.ops.map(op=>clone(ctx.window.__policy(op[0],clone(op[1]),used)))})}
fs.writeFileSync(path.join(out,'ai_policy_cases.json'),JSON.stringify(cases));fs.writeFileSync(path.join(out,'ai_policy_js.json'),JSON.stringify(outputs));console.log('AI_POLICY_JS',cases.length);
