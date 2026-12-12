'use strict';
const $=id=>document.getElementById(id), el=(tag,text,cls)=>{const n=document.createElement(tag);if(text!==undefined)n.textContent=text;if(cls)n.className=cls;return n}, clamp=(v,lo,hi)=>Math.max(lo,Math.min(hi,v)), clone=v=>JSON.parse(JSON.stringify(v)), uid=()=>crypto.randomUUID().replace(/-/g,'');
const roleColors=['#ad8ce5','#df8199','#78bda6','#8baedf','#e1b466','#a4a0b8','#e4a0cf','#a2c66c'];
function basePose(x=480,y=300,w=270,h=w){return {t:0,x,y,w,h,r:0,o:100,f:0,e:'linear'}}
function charRole(name,context,frames,x=480){return {id:uid(),kind:'character',name,context,frames,keys:[basePose(x)]}}
function voiceRole(name,context,start=0){return {id:uid(),kind:'voice',name,context,start}}
function normalizeArt(list){if(!Array.isArray(list))return [];return list.slice(0,12).map(a=>{if(!a||typeof a.src!=='string'||!/^data:image\/(png|jpeg|webp|gif);base64,[A-Za-z0-9+/=]+$/.test(a.src)||a.src.length>1000000)throw Error('Invalid or oversized artwork.');const n=(v,d,l,h)=>Number.isFinite(+v)?clamp(+v,l,h):d;return {id:String(a.id||uid()),name:String(a.name||'Artwork').slice(0,100),src:a.src,x:n(a.x,480,-1920,2880),y:n(a.y,270,-1080,1620),w:n(a.w,480,1,1920),h:n(a.h,270,1,1080),r:n(a.r,0,-3600,3600),o:n(a.o,100,0,100),front:!!a.front}})}
function normalizeScene(s){
 if(!s||!Array.isArray(s.roles)||s.roles.length>12||s.roles.length<1)throw Error('A scene needs 1–12 roles.');
 const num=(v,d,lo,hi)=>Number.isFinite(+v)&&v!==null&&v!==''?clamp(+v,lo,hi):d;
 const duration=num(s.duration,12,2,60), used=new Set();
 const roles=s.roles.map(r=>{
  if(!r||!['character','voice'].includes(r.kind))throw Error('Invalid role.');
  const id=String(r.id||uid());if(!/^[A-Za-z0-9_-]{1,64}$/.test(id)||used.has(id))throw Error('Invalid or duplicate role ID.');used.add(id);
  const b={id,kind:r.kind,name:String(r.name||'').trim().slice(0,100),context:String(r.context||'').trim().slice(0,1000)};
  if(!b.name||!b.context)throw Error('Each role needs a name and context.');
  if(r.kind==='voice')return {...b,start:num(r.start,0,0,duration),owner:typeof r.owner==='string'&&s.roles.some(c=>c.kind==='character'&&c.id===r.owner)?r.owner:null};
  if(!Array.isArray(r.frames)||r.frames.length<1||r.frames.length>8)throw Error(`${b.name}: use 1–8 drawing prompts.`);
  const frames=r.frames.map(f=>String(f??'').trim().slice(0,500));if(frames.some(f=>!f))throw Error(`${b.name}: drawing prompts cannot be empty.`);
  if(Array.isArray(r.keys)&&r.keys.length>100)throw Error(`${b.name}: maximum 100 keyframes.`);
  const keys=(Array.isArray(r.keys)&&r.keys.length?r.keys:[basePose()]).map(k=>({t:num(k.t,0,0,duration),x:num(k.x,480,-1920,2880),y:num(k.y,300,-1080,1620),w:num(k.w,270,1,1920),h:num(k.h,270,1,1080),r:num(k.r,0,-3600,3600),o:num(k.o,100,0,100),f:Math.round(num(k.f,0,0,frames.length-1)),e:['linear','ease','in','out','hold','bounce'].includes(k.e)?k.e:'linear'})).sort((a,b)=>a.t-b.t);
  const unique=[...new Map(keys.map(k=>[k.t,k])).values()];if(unique[0].t!==0)unique.unshift({...unique[0],t:0});
  return {...b,frames,keys:unique};
 });if(!roles.some(r=>r.kind==='character'))throw Error('Add at least one character.');
 const chars=roles.filter(r=>r.kind==='character').map(r=>r.id);let priority=[];
 if(Array.isArray(s.priority)&&s.priority.length){priority=[...new Set(s.priority.filter(id=>chars.includes(id))),...chars.filter(id=>!s.priority.includes(id))]}
 return {version:3,id:String(s.id||uid()).slice(0,100),title:String(s.title||'Untitled scene').trim().slice(0,100)||'Untitled scene',duration,background:/^#[0-9a-f]{6}$/i.test(s.background)?s.background:'#e5deef',roles,priority,art:normalizeArt(s.art)};
}
function ease(t,e){if(e==='hold')return 0;if(e==='in')return t*t;if(e==='out')return 1-(1-t)**2;if(e==='ease')return t*t*(3-2*t);if(e==='bounce'){const n=7.5625,d=2.75;if(t<1/d)return n*t*t;if(t<2/d){t-=1.5/d;return n*t*t+.75}if(t<2.5/d){t-=2.25/d;return n*t*t+.9375}t-=2.625/d;return n*t*t+.984375}return t}
function poseAt(role,t){const ks=role.keys?.length?role.keys:[basePose()];let a=ks[0],b=null;for(const k of ks){if(k.t<=t+1e-8)a=k;else{b=k;break}}if(!b||b.t<=a.t)return {...a};const z=ease(clamp((t-a.t)/(b.t-a.t),0,1),a.e);let p={...a};for(const k of ['x','y','w','h','r','o'])p[k]=a[k]+(b[k]-a[k])*z;return p}
function placeholder(ctx,role,p,color,selected=false){ctx.save();ctx.fillStyle=color;ctx.strokeStyle='#322b46';ctx.lineWidth=3;const w=p.w,h=p.h;ctx.beginPath();ctx.roundRect(-w/2,-h/2,w,h,Math.min(20,w/4,h/4));ctx.fill();ctx.stroke();ctx.fillStyle='#30283c';ctx.textAlign='center';ctx.textBaseline='middle';ctx.font=`700 ${clamp(w/12,10,24)}px system-ui`;ctx.fillText(role.name,0,-h*.1,Math.max(8,w-10));ctx.font=`${clamp(w/17,8,16)}px system-ui`;ctx.fillText(role.frames?.[p.f]||'Expression',0,h*.14,Math.max(8,w-10));ctx.restore()}
function stageRender(canvas,scene,t,cast,images,selection=null,editor=false){const ctx=canvas.getContext('2d');ctx.clearRect(0,0,960,540);ctx.fillStyle=scene.background||'#e5deef';ctx.fillRect(0,0,960,540);if(editor){ctx.strokeStyle='#25223a18';ctx.lineWidth=1;ctx.beginPath();for(let x=0;x<960;x+=40){ctx.moveTo(x,0);ctx.lineTo(x,540)}for(let y=0;y<540;y+=40){ctx.moveTo(0,y);ctx.lineTo(960,y)}ctx.stroke()}
 if(typeof paintArt==='function')paintArt(ctx,scene,t,false);
 scene.roles.filter(r=>r.kind==='character').forEach((r,i)=>{const p=poseAt(r,t),asset=cast?.[r.id];ctx.save();ctx.translate(p.x,p.y);ctx.rotate(p.r*Math.PI/180);ctx.globalAlpha=clamp(p.o/100,0,1);const frames=asset?.asset?.frames||[],src=frames[p.f]||frames[0],img=src&&images?.get(src);if(img?.complete&&img.naturalWidth&&img.naturalHeight){const scale=Math.min(p.w/img.naturalWidth,p.h/img.naturalHeight),w=img.naturalWidth*scale,h=img.naturalHeight*scale;ctx.drawImage(img,-w/2,-h/2,w,h);}else placeholder(ctx,r,p,roleColors[i%roleColors.length]);ctx.restore();if(editor&&r.id===selection){ctx.save();ctx.translate(p.x,p.y);ctx.rotate(p.r*Math.PI/180);ctx.strokeStyle='#6742c0';ctx.fillStyle='#fff';ctx.lineWidth=3;ctx.setLineDash([7,4]);ctx.strokeRect(-p.w/2,-p.h/2,p.w,p.h);ctx.setLineDash([]);for(const [x,y] of handles(p)){ctx.fillRect(x-6,y-6,12,12);ctx.strokeRect(x-6,y-6,12,12)}ctx.beginPath();ctx.moveTo(0,-p.h/2);ctx.lineTo(0,-p.h/2-28);ctx.stroke();ctx.beginPath();ctx.arc(0,-p.h/2-28,8,0,Math.PI*2);ctx.fill();ctx.stroke();ctx.restore()}});
 if(typeof paintArt==='function')paintArt(ctx,scene,t,true);
}
function handles(p){return [[-p.w/2,-p.h/2],[0,-p.h/2],[p.w/2,-p.h/2],[-p.w/2,0],[p.w/2,0],[-p.w/2,p.h/2],[0,p.h/2],[p.w/2,p.h/2]]}
function makeCuts(scene,tasks,selection){const original={};for(const a of tasks)if(a.variant===0)original[a.role]=a;if(selection!==null&&selection!==undefined){const custom={...original};for(const [id,assetId] of Object.entries(selection)){const a=tasks.find(x=>x.id===assetId);if(a)custom[id]=a}return [{label:Object.keys(selection).length?'CUSTOM REMIX':'ORIGINAL',cast:custom}]}
 const cuts=[{label:'ORIGINAL',cast:original}];const remaining=tasks.filter(a=>a.variant>0).sort((a,b)=>a.variant-b.variant);while(remaining.length){const cast={...original},seen=new Set();for(let i=0;i<remaining.length;){const a=remaining[i];if(seen.has(a.role)){i++;continue}seen.add(a.role);cast[a.role]=a;remaining.splice(i,1)}cuts.push({label:`REMIX ${cuts.length}`,cast})}return cuts}
function builtins(){
 const mk=(id,title,duration,bg,chars,voices)=>({version:3,id,title,duration,background:bg,roles:[...chars,...voices],priority:chars.map(r=>r.id)});
 const c=(id,name,context,frames,keys)=>({id,kind:'character',name,context,frames,keys:keys.map(([t,x,y,w,h,r=0,f=0,e='linear',o=100])=>({t,x,y,w:Math.min(w,h),h:Math.min(w,h),r,f,e,o}))});const v=(id,name,context,start)=>({id,kind:'voice',name,context,start});
 return [mk('button','The Button',12,'#e4d9c5',[
 c('boss','The expert','A person who is VERY confident about everything.', ['Standing confidently','Suddenly realizing something is terribly wrong','Panic'],[[0,220,320,320,240],[3,240,320,320,240,0,0,'ease'],[5,250,320,320,240,0,1,'hold'],[6,250,320,320,240,0,2,'out'],[8,-250,300,320,240,-45,2]]),
 c('button','The suspicious button','A big ridiculous button that looks like it should not be pressed.',['A suspicious button','The button after it has been pressed'],[[0,510,340,260,195],[5,510,340,260,195,0,1,'out'],[7,510,320,480,360,360,1,'ease'],[10,510,340,260,195,720,1]]),
 c('intern','The intern','A very curious creature with no sense of danger.',['Innocent face','Looking very pleased with yourself','Shocked'],[[0,780,320,290,218],[3,650,320,290,218,0,0,'ease'],[5,620,320,290,218,0,1,'hold'],[6,620,320,290,218,0,2,'out'],[8,1020,100,290,218,65,2]])], [v('line','The warning','Say: Whatever you do, DO NOT press that button.',1),v('boom','The disaster','Make the most ridiculous explosion noise possible with your mouth.',5.6)]),
 mk('interview','A Very Normal Interview',13,'#dce4df',[
 c('interviewer','Interviewer','A boss who takes their job way too seriously.',['Serious professional','Deeply confused','Overjoyed'],[[0,220,310,320,240],[4,220,310,320,240,0,1,'hold'],[9,220,280,340,255,0,2,'bounce'],[12,220,310,320,240,0,2]]),
 c('candidate','Candidate','Someone who has absolutely no qualifications but incredible confidence.',['Confident','Doing the weirdest dance ever','Proud'],[[0,710,310,320,240],[3,710,310,320,240,0,1,'ease'],[5,540,160,330,248,-35,1,'bounce'],[7,780,290,300,225,35,1,'ease'],[9,690,310,320,240,0,2]]),
 c('object','The trophy','A strange award nobody should ever want.',['A very ugly trophy'],[[0,480,630,240,180],[9,480,630,240,180,0,0,'out'],[10.5,480,170,310,233,360,0,'ease'],[12,480,170,310,233,360,0]])], [v('question','Interview question','Say: What is your greatest professional skill?',.7),v('answer','Interview answer','Make a bizarre sound for three seconds. Do not explain it.',3.5)]),
 mk('trial','The Last Cookie',12,'#e2d9eb',[
 c('judge','Judge','A powerful judge having the worst day ever.',['Serious','Outraged','Defeated'],[[0,480,145,290,218],[5,480,145,350,263,0,1,'ease'],[10,480,180,290,218,0,2]]),
 c('suspect','Suspect','A character pretending to be innocent.',['Innocent','Guilty','Running away'],[[0,210,360,290,218],[4,210,360,290,218,0,1,'hold'],[7,210,360,290,218,0,2,'in'],[9,-180,360,290,218,-10,2]]),
 c('witness','Witness','A dramatic witness who has seen something unbelievable.',['Nervous','Pointing dramatically','Celebrating'],[[0,750,360,290,218],[4,690,360,290,218,0,1,'ease'],[8,650,300,310,233,-10,2,'bounce'],[11,750,360,290,218,0,2]])], [v('accuse','The accusation','Say: I know exactly who ate the last cookie!',1),v('verdict','The verdict','Say the most ridiculous punishment you can think of for stealing a cookie.',7)])].map(normalizeScene);
}
const BUILTINS=builtins(), SCENE_KEY='mf3_scenes';
function savedScenes(){try{return JSON.parse(localStorage.getItem(SCENE_KEY)||'[]').map(normalizeScene)}catch{return []}}
function putScenes(list){localStorage.setItem(SCENE_KEY,JSON.stringify(list))}
