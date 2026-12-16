const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict')
const html=fs.readFileSync(require('node:path').join(__dirname,'Preview.html'),'utf8');
const model=html.split('<script id="template" type="text/plain">')[1].split('</script>')[0];
assert(html.includes(model));
const ids=[...html.matchAll(/\bid="(.*?)"/g)].map(m=>m[1]);
assert.equal(new Set(ids).size,ids.length);
const src=html.split('<script>')[1].split('</script>')[0];
for(const [,key] of src.matchAll(/\$\s*\('([^']+)'\)/g)) assert(ids.includes(key),'missing '+key);
let paint=0;
const ctx=new Proxy({getImageData(){return {data:new Uint8ClampedArray(256)}}},{get:(t,k)=>t[k]||function(){paint++;return {addColorStop(){}}}});
function control(){return {width:1200,style:{},hidden:false,classList:{add(){},remove(){},toggle(){}},dataset:{},setAttribute(k,v){this[k]=v},append(){},replaceChildren(){},focus(){},select(){},showModal(){this.open=true},close(){this.open=false},setCustomValidity(t){this.err=t},reportValidity(){},getContext(){return ctx}}}
const ui=Object.fromEntries(ids.map(k=>[k,control()])),buttons=[5,10,20,40].map(min=>({...control(),dataset:{min}})),back=control();
ui.template.textContent=model;ui.player.hidden=true;ui.designer.hidden=true;
const doc={getElementById(k){return ui[k]},querySelectorAll(s){return s==='[data-min]'?buttons:[]},querySelector(s){return s==='.back'?back:null},createElement:control,createElementNS:control,addEventListener(){}}
let s={document:doc,window:{addEventListener(){}},setTimeout(){},clearTimeout(){},URL,Blob};vm.createContext(s);
function run(prog){return vm.runInContext(prog,s)}
run(src);assert(paint>10000);
const e={preventDefault(){}};
for(const b of buttons){b.onclick();assert.equal(ui.action.textContent,'Create '+b.dataset.min+'-minute podcast')}
for(let time of ['0','-3','7:90','1:6','hello']){ui.clock.value=time;ui.timeForm.onsubmit(e);assert(ui.clock.err)}
for(let time of ['18','18m','18:30']){ui.clock.value=time;ui.clock.oninput();ui.timeForm.onsubmit(e);assert(!ui.clock.err);assert.equal(ui.action.textContent,'Create '+(time.includes(':')?'18:30':'18-minute')+' podcast')}
ui.voices.value='Annika';ui.stylePick.value='Deep dive';ui.focusText.value='Why did this happen?';ui.prefForm.onsubmit(e);
run('ingest([{name:"veryPrivate.heic",size:100,type:"image/heic",lastModified:1},{name:"test.txt",size:3,type:"text/plain"},{name:"veryPrivate.heic",size:100,type:"image/heic",lastModified:1}])');
assert.equal(run('items.length'),1);assert(ui.status.textContent.includes('unsupported'));assert(ui.status.textContent.includes('Duplicate'));
ui.create.onclick();assert(ui.confirm.open);ui.viewBrief.onclick();assert(!ui.confirm.open);
assert(!ui.promptText.value.includes('veryPrivate'));for(let str of ['Annika (solo)','18:30','Deep dive','Why did this happen?',model.trim()])assert(ui.promptText.value.includes(str));
ui.brief.close();ui.sample.onclick();assert(!ui.player.hidden);assert.equal(ui.kind.textContent,'Reading mode');ui.next.onclick();const saved=ui.line.textContent;ui.explain.onclick();assert.notEqual(saved,ui.line.textContent);
ui.next.onclick();ui.next.onclick();assert.equal(ui.line.textContent,saved);ui.play.onclick();assert(!run('playing'));ui.play.onclick();assert(run('playing'));
for (let i=0;i<9;i++){ui.next.onclick()};assert(run('done'));ui.play.onclick();assert.equal(run('i'),0);back.onclick();assert(ui.player.hidden);assert.equal(run('playing'),false);
console.log('Passed: IDs, art routine, 4 presets, invalid and custom inputs, settings, file deduplication, type filters, confirmation, full prompt and privacy, reading fallback, explanation return, pause, restart, back.')
;(async()=>{
const db={};
s.window.localStorage={setItem(k,v){db[k]=v},getItem(k){return db[k]}};
ui.personaOpen.onclick();ui.demo.onclick();
assert.equal(run('refs.length'),10);
assert.equal(run('refs.filter(t=>t.speakers.length===2).length'),10);
assert.equal(run('analyze(refs).intro'),'A question');
assert.match(ui.basis.textContent,/7 of 10/);
ui.showName.value='Test Pair';ui.nameA.value='Ivy';ui.nameB.value='Tom';
ui.roleA.value='The skeptic';ui.roleA.oninput();
assert.match(ui.styleBrief.value,/Ivy — The skeptic/);
ui.compare.onclick();assert.equal(run('compareMode'),true);ui.compare.onclick();
ui.saveShow.onclick();assert.equal(run('activeShow().name'),'Test Pair');
assert.equal(run('refs.length'),0);assert(!JSON.stringify(db).includes('a sold-out train'));
ui.openBrief.onclick();assert.match(ui.promptText.value,/Ivy — The skeptic/);ui.brief.close();
run("selected='';shows=[];initPersonas()");assert.equal(run('activeShow().name'),'Test Pair');
ui.personaOpen.onclick();
const fake=(name,content)=>({name,size:content.length,text:async()=>content});
const trans=n=>'[00:00:01] PrivateName: What if I told you the code was referenceSecret'+n+'?\nPrivateOther: That means we need to find some evidence.\nPrivateName: But are we sure?\nPrivateOther: Let’s test this assumption carefully.';
s.batch=Array.from({length:10},(_,i)=>fake('file'+i+'.txt',trans(i)));
await run('loadRefs(batch)');
assert.equal(run('refs.length'),10);assert.equal(run('refs[0].speakers.length'),2);assert.equal(run('refs[0].speakers[0].tag'),'privatename');
assert(!ui.styleBrief.value.toLowerCase().includes('privatename'));
assert(!ui.styleBrief.value.includes('referenceSecret'));
assert.match(ui.findings.textContent,/100%/);assert.match(ui.basis.textContent,/10 of 10/);
await run('loadRefs(batch.slice(0,1))');assert.match(ui.refNote.textContent,/full/);
run('refs.pop()');await run('loadRefs(batch.slice(0,1))');assert.match(ui.refNote.textContent,/Duplicate/);
ui.showName.value='Private Pair';ui.saveShow.onclick();
assert(!JSON.stringify(db).includes('referenceSecret'));
assert(!JSON.stringify(db).toLowerCase().includes('privatename'));
assert.equal(run('shows.length'),2);
ui.personaOpen.onclick();
s.batch=[fake('empty.txt',''),fake('file2.txt','A garden can be a surprisingly good classroom for learning why some things take longer.'),fake('bad.exe','text'),fake('file2-copy.txt','A garden can be a surprisingly good classroom for learning why some things take longer.')];
await run('loadRefs(batch)');assert.match(ui.refNote.textContent,/Duplicate/);assert.match(ui.refNote.textContent,/empty/);assert.match(ui.refNote.textContent,/bad.exe/);
assert.equal(run('refs.length'),1);assert.match(ui.basis.textContent,/Unmeasured roles/);
s.subs='WEBVTT\n\n00:00:03.000 --> 00:00:04.000\n<v Host>How do we know this is true?\n\n00:04.000 --> 00:05.000\n<v Guest>Because we can check the data.\n\n00:05.000 --> 00:06.000\n<v Host>What data?\n\n00:06.000 --> 00:07.000\n<v Guest>The data in this very example.';
assert.equal(run('parseReference(subs,"text.vtt").speakers.length'),2);
s.subs='1\n00:00:00,000 --> 00:00:01,000\nSpeaker 1: What is the right choice?\n2\n00:00:01,000 --> 00:00:03,000\nSpeaker 2: It depends on the result.\n3\n00:00:03,000 --> 00:00:04,000\nSpeaker 1: Tell me more?\n4\n00:00:04,000 --> 00:00:05,000\nSpeaker 2: Here are the numbers.';
assert.equal(run('parseReference(subs,"text.srt").speakers.length'),2);
ui.hearPair.onclick();assert.match(ui.hearing.textContent,/No local/);
run('resetDraft();tryExamples();refs[9].part="Opening"');assert.equal(run('analyze(refs).intro'),'A scene');
run('refs[2].part="Host two"');assert.match(run('analyze(refs).observed'),/1 episode\)/);
const voiced=[];
const fakeSynth={getVoices(){return [{name:'Alex',lang:'en',localService:true},{name:'Samantha',lang:'en',localService:true}]},speak(line){voiced.push(line.voice.name);line.onend()},cancel(){}};
const fakeLine=class {constructor(t){this.text=t}};
const testCtx=vm.createContext({...s,window:{speechSynthesis:fakeSynth,SpeechSynthesisUtterance:fakeLine,addEventListener(){}},SpeechSynthesisUtterance:fakeLine});
vm.runInContext(src+';resetDraft();tryExamples();hearPair()',testCtx);assert.deepEqual(voiced.slice(0,4),['Alex','Samantha','Alex','Samantha']);console.log('Passed: individual contributions and simulated alternating local voices.');
console.log('Passed: ten labeled inputs, full list, demo, missing labels, renamed duplicate, empty files, unsupported files, VTT/SRT, saved profile, independent host roles, reload, comparison, no raw content, multiple profiles and prompt integration.');
})().catch(e=>{console.error(e);process.exitCode=1});
