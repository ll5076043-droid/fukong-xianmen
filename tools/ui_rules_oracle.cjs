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
const schemas={};for(const k in X.ACTIONS)schemas[k]={d:X.ACTIONS[k].d,p:X.ACTIONS[k].p};fs.writeFileSync(path.join(out,'../data/world_extended_actions.json'),JSON.stringify(schemas));
const state={level:3,day:10,t:.33,rep:60,res:{stone:3000,wood:500,herb:200,pill:20,qi:800},disciples:[make(.125),make(.33),make(.88),make(1.11)],buildings:[]};state.disciples[1].realm=2;state.disciples[1].xp=40;state.disciples[2].away=true;state.disciples[3].realm=1;
S=clone(state);a=2024;let base=X.newWorld();const cases=[];function add(name,ops,w=base,s=state){cases.push({name,ops,world:clone(w),state:clone(s),seed:7})}
add('diplomacy',[['faction.relation',{a:0,b:1,delta:20.5}],['faction.ally',{a:0,b:1}],['faction.declare_war',{a:0,b:1}],['faction.make_peace',{a:0,b:1,days:7.25}],['faction.declare_war',{a:0,b:1}],['faction.tribute',{from:0,to:'P',amt:99.7,days:8}],['faction.tribute',{from:0,to:'P',amt:40,days:8}]]);
add('alliances',[['faction.ally',{a:'P',b:0}],['faction.ally',{a:0,b:'P'}],['faction.break_alliance',{a:0,b:'P'}],['faction.break_alliance',{a:0,b:'P'}]]);
add('factions',[['faction.power',{f:0,pct:99}],['faction.power',{f:0,pct:-9}],['faction.wealth',{f:1,amt:9999}],['faction.wealth',{f:1,amt:-9999}],['faction.relation',{a:'P',b:2,delta:-999}]]);
add('regions',[['region.transfer',{r:0,to:1}],['faction.declare_war',{a:0,b:1}],['region.transfer',{r:0,to:1}],['region.transfer',{r:4,to:1}],['region.prosperity',{r:0,delta:99}],['region.price_shock',{r:0,good:'*',mul:2.5,days:15}],['region.disaster',{r:0,kind:'plague'}]]);
for(const res of ['stone','wood','herb','pill','qi','rep'])add('resources_'+res,[['player.res',{res,amt:999999}],['player.res',{res,amt:-999999}],['player.res',{res,amt:3.5}]]);
add('inventory',X.GK.flatMap(g=>[['player.inv',{good:g,amt:5.6}],['player.inv',{good:g,amt:-999}]]));
add('buffs',[['player.buff',{k:'cult',amt:4.5,days:0}],['player.buff',{k:'def',amt:10,days:3.5}],['player.karma',{delta:99}],['player.karma',{delta:-99}],['world.tension',{delta:500}]]);
add('disciples',[['disciple.xp',{n:2.8,pct:.6}],['disciple.injure',{n:2.8,days:2.2}],['disciple.expel',{}],['disciple.expel',{}],['disciple.recruit',{realm:1.7}]]);
add('chronicle',[['chronicle.write',{text:'<宗门>与远方结缘'}],...Array.from({length:155},(_,i)=>['chronicle.write',{text:'第'+i+'条'}])]);
add('boundaries',[['missing',{}],['faction.relation',{a:'P',b:'P',delta:1}],['faction.relation',{a:0,b:0,delta:1}],['faction.power',{f:'0',pct:.1}],['faction.power',{f:true,pct:.1}],['faction.power',{f:0.5,pct:.1}],['faction.power',{f:8,pct:.1}],['region.prosperity',{r:1.5,delta:1}],['player.res',{res:'gold',amt:1}],['player.res',{res:'stone',amt:'5'}],['player.res',{res:'stone',amt:true}],['player.res',{res:'stone'}],['chronicle.write',{text:'   '}],['chronicle.write',{text:'a'.repeat(90)}]]);
// Market quote temporarily modifies stocks but must restore the original state.
for(const war of [0,1]){const w=clone(base);w.regions.forEach(r=>r.war=war);add('market_'+war,[['metrics',{}]],w)}

let territory=clone(base);territory.regions[0].own=-1;let rich=clone(state);rich.res.stone=20000;
add('territory_branch_upgrade',[['region.occupy',{r:0}],['branch.build',{r:0}],['branch.build',{r:0}],['branch.upgrade',{r:0}],['branch.upgrade',{r:0}],['branch.upgrade',{r:0}]],territory,rich);
let war=clone(base);war.wars=[{a:'P',b:0,since:war.d,score:6}];
add('occupy_score',[['region.occupy',{r:0}],['branch.build',{r:0}],['_protect',false],['region.lose',{r:0,to:0}],['region.lose',{r:4,to:0}]],war,rich);
war=clone(base);war.wars=[{a:0,b:'P',since:war.d,score:-8}];
add('vassal',[['faction.vassal',{f:0}],['faction.vassal',{f:0}]],war);
add('grudges',[['disciple.grudge',{a:.125,b:.33,delta:-10}],['disciple.grudge',{a:.125,b:.33,delta:30}],['disciple.grudge',{a:.125,b:.33,delta:40}],['disciple.grudge',{a:.125,b:.33,delta:-50}],['disciple.grudge',{a:.125,b:.33,delta:-50}],['disciple.grudge',{a:.125,b:.33,delta:-30}],['disciple.grudge',{a:.125,b:.33,delta:40}],['disciple.grudge',{a:.125,b:.33,delta:40}],['disciple.grudge',{a:.125,b:.125,delta:20}]]);
add('wound_fall',[['disciple.wound',{s:.125,days:2.6}],['disciple.wound',{s:.125,days:1}],['disciple.fall',{s:.125}],['_hard',true],['disciple.fall',{s:.125}],['disciple.fall',{s:.125}]]);
let many=clone(state);for(let i=0;i<5;i++)many.disciples.push(make(2+i*.19));
let hostile=clone(base);hostile.fac[2].rel.P=-80;
add('defection_limits',[['disciple.defect',{s:.33,mode:'leave'}],['disciple.defect',{s:.88,mode:'leave'}],['disciple.defect',{s:.125,mode:'enemy'}],['disciple.defect',{s:2,mode:'leave'}],['_day',base.d+20],['disciple.defect',{s:2,mode:'leave'}],['_day',base.d+40],['disciple.defect',{s:2.19,mode:'leave'}],['_day',base.d+60],['disciple.defect',{s:2.19,mode:'leave'}]],hostile,many);
add('defection_minimum',[['disciple.defect',{s:.125,mode:'leave'}],['_day',base.d+21],['disciple.defect',{s:1.11,mode:'leave'}]],base,state);
for(const seed of [7,2024,99991,1,2,3,4,5]){
 let w=clone(base);w.wars=[{a:'P',b:0,since:w.d,score:0}];
 add('siege_'+seed,[...Array.from({length:5},()=>['war.siege',{r:0}])],w,rich);cases[cases.length-1].seed=seed;
 w=clone(base);w.wars=[{a:0,b:'P',since:w.d,score:4}];w.regions[1].own='P';w.x={br:{1:{lvl:3,since:1,earn:0}},protect:false};w.fac[0].pow=1000;
 add('assault_'+seed,[['war.assault',{f:0,r:1}],['war.assault',{f:0,r:4}],['war.assault',{f:0,r:1}]],w,rich);cases[cases.length-1].seed=seed;
 w=clone(base);w.wars=[{a:0,b:2,since:w.d,score:6}];w.treaties=[{t:'ally',a:'P',b:0,until:0}];w.missions=[{k:'support',seed:.88,f:0,e:2,ph:'stay'}];
 add('support_'+seed,[...Array.from({length:4},()=>['war.support',{f:0,e:2,s:.88}])],w,state);cases[cases.length-1].seed=seed;
}


for(const seed of [7,2024,99991]){
 let w=clone(base),s=clone(rich);s.level=5;s.disciples.forEach(d=>{d.realm=5;d.xp=0;d.away=false});w.auc.next=1000000;
 w.wars=[{a:0,b:2,since:w.d,score:7}];w.fac[0].rel['2']=-80;w.fac[2].rel['0']=-80;
 w.treaties=[{t:'tribute',a:5,b:'P',from:5,to:'P',amt:50,next:w.d+.5,until:w.d+5},{t:'truce',a:1,b:3,until:w.d+3}];
 w.contracts=[{id:50,f:6,good:'herb',qty:5,pay:80,every:2,next:w.d+.5,until:w.d+6,done:0}];
 add('quarter_day_sim_'+seed,Array.from({length:80},()=>['_tick',.25]),w,s);cases[cases.length-1].seed=seed;
 w=clone(base);w.auc.next=1000000;w.fac[2].pow=6;w.fac[2].wealth=0;w.regions.forEach(r=>{if(r.own===2)r.own=0});w.wars=[{a:0,b:2,since:w.d,score:0}];
 add('extinction_revival_'+seed,Array.from({length:80},()=>['_tick',.25]),w,s);cases[cases.length-1].seed=seed;
 w=clone(base);w.auc.next=1000000;w.regions[1].own='P';w.x={br:{1:{lvl:3,since:1,earn:0}},vas:{0:{since:1,amt:40}}};
 add('branch_cap_'+seed,Array.from({length:5},()=>['_branch',{}]),w,s);cases[cases.length-1].seed=seed;
}

X.EVENTS.x_tourney={k:'zhong',t:'🏆 九州宗门大比',sys:true,w:()=>0,b:d=>({txt:'每三十日一届的九州宗门大比开幕，各派天骄齐聚雍州论剑台。本宗将派出修为最高的在宗弟子（当前可出战 '+Math.min(3,X.freeDisciples().length)+' 人）。',data:d,ch:[{l:'派出精英参赛',f:()=>[['sect.tourney',{}]]},{l:'闭门不出（声望 -10）',f:()=>{X.EXT.ensure().tour.open=false;return [['player.res',{res:'rep',amt:-10}]]}}]})};
const coreIDs=Object.keys(JSON.parse(fs.readFileSync(path.join(out,'../data/world_events.json'),'utf8')));
for(const seed of [7,2024,99991])for(const id of coreIDs)for(let choice=0;choice<3;choice++){
 let w=clone(base),s=clone(rich);w.wars=[{a:'P',b:0,since:w.d,score:0}];w.treaties=[{t:'ally',a:'P',b:6,until:0}];w.missions=[{id:77,dn:'李青',k:'garrison',r:0,ph:'stay',dur:2}];
 add('event_'+id+'_'+choice+'_'+seed,[['_event',{id,data:{f:0,e:2,r:0,m:77}}],['_resolve',choice]],w,s);cases[cases.length-1].seed=seed;
}
for(const seed of [7,2024,99991,1,2,3,4,5,6,8,9,10]){
 let w=clone(base),s=clone(rich);w.fac.forEach(f=>f.wealth=5000);
 add('auction_'+seed,[['_auction',{}],['_bid',{}],['_bid',{}],['_bid',{}],['_close',{}]],w,s);cases[cases.length-1].seed=seed;
}

for(const seed of [7,2024,99991])for(const kind of ['trade','train','explore','garrison','envoy','hostage']){
 let w=clone(base),s=clone(rich);w.fac.forEach(f=>f.rel.P=30);
 let r=kind==='trade'?5:kind==='envoy'||kind==='hostage'?1:0;
 add('mission_'+kind+'_'+seed,[['_dispatch',{kind,r,o:{seed:.125,good:'herb',qty:10}}],...Array.from({length:9},()=>['_advance',.5]),['_recall',1],...Array.from({length:4},()=>['_advance',.5])],w,s);cases[cases.length-1].seed=seed;
}

for(const seed of [7,2024,99991,1,2,3,4,5]){
 let w=clone(base),s=clone(rich);s.disciples.forEach((d,i)=>{d.away=false;d.realm=i===0?3:0;d.xp=0});
 add('bonds_'+seed,Array.from({length:60},()=>['_bonds',{}]),w,s);cases[cases.length-1].seed=seed;
}

for(const seed of [7,2024,99991])for(const realm of [0,3,5]){
 let w=clone(base),s=clone(rich);w.d=100;s.disciples.forEach(d=>{d.away=false;d.realm=realm;d.xp=0;d.secl=0});
 add('tourney_'+realm+'_'+seed,[['sect.tourney',{}],['_ach',{}],['_tourday',{}],['_resolve',0]],w,s);cases[cases.length-1].seed=seed;
}

for(const seed of [7,2024,99991,1,2,3,4,5,6,8,9,10,11,12])for(const mode of ['fight','wit','skip']){
 let w=clone(base),s=clone(rich);s.disciples.forEach((d,i)=>{d.away=false;d.realm=i%3;d.xp=0;d.secl=0});
 add('exp_'+mode+'_'+seed,[['_expstart',[.125,.375]],['_expstate',{}],...Array.from({length:6},()=>['_expchoose',mode]),['_expchoose','retreat']],w,s);cases[cases.length-1].seed=seed;
}

for(const seed of [7,2024,99991])for(const id of ['blood','star','dynasty','plague','beast'])for(const choice of [0,1]){
 let w=clone(base),s=clone(rich);s.disciples.forEach(d=>{d.away=false;d.realm=3;d.secl=0});
 add('script_'+id+'_'+choice+'_'+seed,[['_propose',{id}],['_day',2],['_scriptday',{}],['_resolve',choice],['_day',40],['_scriptday',{}],['_resolve',choice],['_day',80],['_scriptday',{}],['_resolve',choice]],w,s);cases[cases.length-1].seed=seed;
}

for(const seed of [7,2024,99991])for(const kind of ['greet','trade','marry','aid','provoke'])for(const choice of [0,1,2]){
 let w=clone(base),s=clone(rich);w.wars=[{a:0,b:2,since:w.d,score:1}];
 add('visit_'+kind+'_'+choice+'_'+seed,[['_visit',{kind,f:0}],['_resolve',choice]],w,s);cases[cases.length-1].seed=seed;
}
for(const seed of [7,2024,99991]){
 let w=clone(base),s=clone(rich);s.disciples.forEach(d=>{d.away=false;d.secl=0});
 add('full_loop_'+seed,Array.from({length:180},()=>['_advance',.25]),w,s);cases[cases.length-1].seed=seed;
}

for(const seed of [7,2024,99991,1,2,3,4,5]){
 let w=clone(base),s=clone(rich);w.wars=[{a:'P',b:0,since:w.d,score:9}];w.fac[0].rel.P=-80;
 add('system_'+seed,[['_black',{r:3,i:0}],['_black',{r:3,i:1}],['_black',{r:3,i:2}],['_siege',0],['_track',{}],['_advance',1],['_report',{}]],w,s);cases[cases.length-1].seed=seed;
 w=clone(base);w.wars=[{a:0,b:2,since:w.d,score:6}];w.treaties=[{t:'ally',a:'P',b:0,until:0}];
 add('support_mission_'+seed,[['_dispatch',{kind:'support',r:0,o:{seed:.125}}],...Array.from({length:20},()=>['_advance',.25]),['_report',{}]],w,s);cases[cases.length-1].seed=seed;
}

for(const seed of [7,2024,99991,1,2,3,4,5])for(const enemy of [false,true])for(const choice of [0,1,2]){
 let w=clone(base),s=clone(rich);if(!enemy)w.fac.forEach(f=>f.rel.P=0);
 add('rift_'+enemy+'_'+choice+'_'+seed,[['_event',{id:'d_rift',data:{s:.375,o:.125}}],['_resolve',choice],['_event',{id:'d_quarrel',data:{}}],['_resolve',choice]],w,s);cases[cases.length-1].seed=seed;
}

for(const seed of [7,2024,99991]){
 let w=clone(base),s=clone(rich);s.disciples.forEach(d=>{d.away=false;d.secl=0});w.wars=[{a:'P',b:0,since:w.d,score:2}];
 add('war_archive_'+seed,[['_track',{}],['faction.make_peace',{a:'P',b:0,days:8}],['_track',{}],['_report',{}]],w,s);cases[cases.length-1].seed=seed;
 w=clone(base);w.fac[2].rel.P=-80;
 add('grudge_daily_'+seed,[['disciple.grudge',{a:s.disciples[1].seed,b:s.disciples[2].seed,delta:80}],...Array.from({length:12},()=>['_grudges',{}])],w,s);cases[cases.length-1].seed=seed;
}
for(const p of [null,[],{id:'bad'},{id:'blood',F:1},{id:'blood',F:2,V:2},{id:'blood',R:4},{id:'blood',txt:['<bad>']},{id:'blood',txt:[123]},{id:'star',txt:['a'.repeat(61)]}])add('reject_script_'+JSON.stringify(p),[['_propose',p]]);
add('public_queries',[['_queries',{}]]);

for(const seed of [7,2024,99991])for(const kind of ['gift','ally','war','peace','demand','offer','duel']){
 let w=clone(base),s=clone(rich);s.level=5;s.disciples.forEach(d=>{d.realm=5;d.away=false});w.fac[0].rel.P=60;
 if(kind==='peace')w.wars=[{a:'P',b:0,since:w.d,score:3}];
 add('diplo_'+kind+'_'+seed,[['_diplo',{kind,f:0}]],w,s);cases[cases.length-1].seed=seed;
}

for(const seed of [7,2024,99991,1,2,3,4,5,6,8,9,10,11,12,13,14,15,16,17,18]){
 let w=clone(base),s=clone(rich);s._tide={on:0,t:0,next:150};s._tideMul=1;s._orbs=0;s.tickN=0;s.wx='clear';
 add('sect_random_'+seed,Array.from({length:6},()=>['_sect_random',{}]),w,s);cases[cases.length-1].seed=seed;
}
const expected=[];
for(const c of cases){S=clone(c.state);X.setW(clone(c.world));a=c.seed;rn=0;const snaps=[];for(const [name,p] of clone(c.ops)){let result;if(name==='metrics'){const rows=[];for(let r=0;r<9;r++)for(const g of X.GK)rows.push([r,g,X.price(r,g),X.quote(r,g,0,false),X.quote(r,g,1,false),X.quote(r,g,20,false),X.quote(r,g,20,true)]);result={rows,power:X.playerPower()}}else if(name==='_sect_random'){ctx.window.__sectAuto=true;ctx.window.__randomEvent();ctx.window.__sectAuto=false;result={ok:true}}else if(name==='_diplo'){ctx.window.__confirm=true;ctx.window.__diplo(p.kind,p.f);result={ok:true}}else if(name==='_queries'){result={regions:X.REG.map((r,i)=>X.EXT.regionInfo(i)),profiles:S.disciples.map(d=>X.EXT.profile(d)),ach:X.EXT.achList(),tour:X.EXT.tour(),script:X.EXT.script()}}else if(name==='_black'){result=X.blackBuy(p.r,p.i)}else if(name==='_siege'){result=X.EXT.siege(p)}else if(name==='_report'){result=X.WAR.report()}else if(name==='_visit'){X._visitDaily(true,p.kind,p.f);result={ok:true}}else if(name==='_propose'){result=X.EXT.scriptPropose(p)}else if(name==='_scriptday'){X._scriptDaily();result={ok:true}}else if(name==='_expstart'){result=X.EXT.expStart(p)}else if(name==='_expstate'){result=X.EXT.expState()}else if(name==='_expchoose'){result=X.EXT.expChoose(p)}else if(name==='_ach'){X._achDaily();result={ok:true}}else if(name==='_tourday'){X._tourneyDaily();result={ok:true}}else if(name==='_bonds'){X._bondsDaily();result={ok:true}}else if(name==='_track'){X.WAR.trackWars();result={ok:true}}else if(name==='_grudges'){X.WAR.grudgeDaily();result={ok:true}}else if(name==='_dispatch'){result=X.dispatch(p.kind,p.r,p.o)}else if(name==='_advance'){X.advanceDays(p);result={ok:true}}else if(name==='_recall'){result={ok:X.recall(p,true)}}else if(name==='_event'){X.queueEvent(p.id,p.data);result={ok:true}}else if(name==='_resolve'){result=X.resolveEvent(X.W().evq[0]?.uid||999,p)}else if(name==='_auction'){result=X.auctionOpen()}else if(name==='_bid'){result=X.aucBid()}else if(name==='_close'){result=X.aucClose()}else if(name==='_tick'){X.W().d+=p;X.__coreTick();result={ok:true}}else if(name==='_branch'){X._branchDaily();result={ok:true}}else if(name==='_day'){X.W().d=p;result={ok:true}}else if(name==='_protect'){X.EXT.setProtect(p);result={ok:true}}else if(name==='_hard'){X.EXT.setHard(p);result={ok:true}}else result=X.act(name,p,'player');snaps.push(clone({result,S,W:X.serialize(),rn}))}expected.push({name:c.name,snaps})}
fs.writeFileSync(path.join(out,'ui_rules_cases.json'),JSON.stringify(cases));fs.writeFileSync(path.join(out,'ui_rules_js.json'),JSON.stringify(expected));console.log('CORE_ORACLE',cases.length,'scenarios',expected.reduce((n,c)=>n+c.snaps.length,0),'snapshots');
