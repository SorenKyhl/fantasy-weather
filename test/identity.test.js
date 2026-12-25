import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
process.env.REPLAY_WEEK ??= '2022-01-24'
const {showDemo,standings,lineup}=await import('../public/demo.js')
const {cleanName,nameError,initials,palette,avatars,teamIdentities,esc}=await import('../public/identity.js')
const {activityPage,transactionLog}=await import('../public/activity.js')
const TEAMS=['Me','You']
const KEY='fantasy-weather:summit:team:v1'
const COLORS=['#50edc6','#69afff','#ffae69','#c798ff','#fd80aa','#f5d66b','#87dbff','#b6eb70']

function memory(initial={}){
  const data=new Map(Object.entries(initial))
  return {data,getItem:k=>data.get(k)??null,setItem:(k,v)=>data.set(k,String(v)),removeItem:k=>data.delete(k)}
}
// Just enough of a page to drive the editor's form.
function element(){
  return {textContent:'',innerHTML:'',value:'',focused:false,attributes:{},style:{setProperty(k,v){this[k]=v}},
    setAttribute(k,v){this.attributes[k]=v},focus(){this.focused=true}}
}
function open(storage,page='Team'){
  const found=new Map()
  const find=selector=>{
    if(!found.has(selector)) found.set(selector,element())
    return found.get(selector)
  }
  const form=find('form')
  form.elements={team:element(),avatar:element(),color:element()}
  const dialog=Object.assign(find('.identity-dialog'),{open:false,querySelector:find,showModal(){this.open=true},close(){this.open=false}})
  // Like a browser, take the starting values from the rendered form.
  Object.defineProperty(dialog,'innerHTML',{get(){return this.html},set(html){
    this.html=html
    form.elements.team.value=html.match(/name="team"[^>]* value="([^"]*)"/)[1]
    for(const key of ['avatar','color']) form.elements[key].value=html.match(new RegExp(`name="${key}" value="(\\w+)" checked`))[1]
  }})
  const main={querySelector:find}
  const leave=showDemo(main,{art:()=>'',icon:i=>`<svg data-symbol="${i}"></svg>`,colors:COLORS,storage},page)
  const click=dataset=>main.onclick({target:{closest:()=>({dataset,closest:()=>dialog})}})
  function fill(look){
    for(const [key,value] of Object.entries(look)) form.elements[key].value=value
    form.oninput()
  }
  function edit(look){
    click({identity:'edit'})
    fill(look)
  }
  const submit=()=>{click({identity:'save'});form.onsubmit({preventDefault(){}})}
  return {main,click,edit,fill,submit,find,form,dialog,leave}
}

test('names are tidied, limited, unique and never blank',()=>{
  assert.equal(cleanName('  Storm \n\t Chasers\u202e '),'Storm Chasers')
  assert.equal(cleanName('a\ud800b'),'a b')
  assert.equal(cleanName(null),'')
  for(const blank of ['','\u200d']) assert.equal(nameError(blank),'Enter a team name.')
  assert.equal(nameError('x'.repeat(32)),'')
  assert.match(nameError('x'.repeat(33)),/32 characters/)
  assert.equal(nameError('MICHAEL',['Michael']),'Team name taken.')
  assert.equal(initials('👩‍🚀🌪️ Crew'),'👩‍🚀🌪️')
  assert.equal(initials('Q'),'Q')
})

test('color choices stay distinct from every other demo team',()=>{
  assert.equal(palette[0].value,COLORS[0])
  assert.equal(new Set([...palette.map(c=>c.value),...COLORS.slice(1)]).size,palette.length+7)
  assert.equal(new Set(avatars.map(a=>a.key)).size,avatars.length)
})

test('preview updates the editor only and cancel leaves the team alone',()=>{
  const storage=memory(), {main,click,edit,find,dialog}=open(storage)
  const before=main.innerHTML
  edit({team:'Cold Front',color:'red',avatar:'moon'})
  assert.ok(dialog.open)
  assert.equal(find('.identity-preview b').textContent,'Cold Front')
  assert.equal(find('.identity-preview .avatar').style['--c'],'#ff6b5e')
  assert.match(find('.identity-preview .avatar').innerHTML,/M20 14A9/)
  click({close:'true'})
  assert.equal(dialog.open,false)
  assert.equal(main.innerHTML,before)
  assert.equal(storage.data.size,0)
  click({identity:'edit'})
  assert.match(dialog.innerHTML,/value="Soren"/)
})

test('a saved look reaches every page, escaped, and survives a reload',()=>{
  const storage=memory({last:'room','key:room':'secret'}), name='<img src=x> "A&B"', safe=esc(name)
  const roster=lineup(0,5).map(p=>p.index), record=standings().map(({id,w,l,points})=>[id,w,l,points])
  const first=open(storage)
  first.edit({team:name,color:'red',avatar:'sun'})
  first.submit()
  assert.equal(first.dialog.open,false)
  assert.match(first.find('.identity-status').textContent,/saved/)
  assert.ok(first.find('[data-identity="edit"]').focused)
  assert.deepEqual(JSON.parse(storage.data.get(KEY)),{name,avatar:'sun',color:'red'})
  first.leave()

  const {main,click}=open(storage)
  const check=()=>{
    assert.ok(main.innerHTML.includes(safe))
    assert.ok(!main.innerHTML.includes('<img'))
    assert.ok(!main.innerHTML.includes('Soren'))
  }
  const badge='style="--c:#ff6b5e"><svg viewBox="0 0 24 24" width="23" height="23" fill="none"'
  check()
  assert.ok(main.innerHTML.includes(badge))
  click({page:'Matchups'})
  check()
  assert.ok(main.innerHTML.includes(badge))
  assert.match(main.innerHTML,/--left:#ff6b5e/)
  // Slot labels keep their own colors, including the mint this team used to share.
  assert.match(main.innerHTML,/<em style="--c:#50edc6"/)
  click({page:'League'})
  check()
  assert.ok(main.innerHTML.includes(badge))
  click({page:'Activity'})
  check()
  click({page:'Cities'})
  check()
  click({profile:String(roster[0]),pos:'0'})
  check()
  click({action:'back'})
  click({action:'offer',id:'33'})
  check()
  // Looks never touch rosters, results or the seats saved for draft rooms.
  assert.deepEqual(lineup(0,5).map(p=>p.index),roster)
  assert.deepEqual(standings().map(({id,w,l,points})=>[id,w,l,points]),record)
  assert.equal(storage.data.get('key:room'),'secret')
  assert.equal(storage.data.get('last'),'room')
})

test('renaming the team updates standings and moves already in the activity feed',()=>{
  const log=transactionLog({teams:TEAMS,cityName:i=>'City '+i})
  log.post('add',{add:1,drop:2,week:5})
  log.post('swap',{swap:'moved City 1 to Flex',week:5})
  TEAMS[0]='<b>Gale</b>'
  assert.deepEqual(log.events().map(e=>e.text),['<b>Gale</b> moved City 1 to Flex','<b>Gale</b> added City 1'])
  const {html,summary}=activityPage({teams:TEAMS,badge:()=>'',cityName:i=>'City '+i,cityArt:()=>'',dates:[],
    cityPos:()=>0,results:()=>[],moves:log.events,claims:()=>[]})
  for(const page of [html(),summary()]){
    assert.ok(page.includes('&lt;b&gt;Gale'))
    assert.ok(!page.includes('<b>Gale'))
  }
  const {main,edit,submit,click}=open(memory())
  edit({team:'Gale Force'})
  submit()
  click({page:'League'})
  assert.match(main.innerHTML,/<span class="name"><b>Gale Force<\/b>/)
  assert.doesNotMatch(main.innerHTML,/Soren/)
})

test('reset previews the default look, and saving it clears the stored one',()=>{
  const storage=memory({[KEY]:JSON.stringify({name:'Gale Force',avatar:'wind',color:'sand'})})
  const {main,edit,submit,find,form}=open(storage)
  assert.match(main.innerHTML,/Gale Force/)
  edit({})
  assert.deepEqual(Object.values(form.elements).map(field=>field.value),['Gale Force','wind','sand'])
  find('[data-identity="reset"]').onclick()
  assert.deepEqual(Object.values(form.elements).map(field=>field.value),['Soren','bolt','mint'])
  assert.ok(storage.data.has(KEY))
  assert.match(main.innerHTML,/Gale Force/)
  submit()
  assert.ok(!storage.data.has(KEY))
  assert.match(main.innerHTML,/<b>Soren<\/b>/)
})

test('invalid names keep the editor open with an error',()=>{
  const storage=memory(), {edit,fill,submit,find,form,dialog}=open(storage)
  edit({team:'   '})
  submit()
  assert.ok(dialog.open)
  assert.equal(find('.identity-error').textContent,'Enter a team name.')
  assert.equal(form.elements.team.attributes['aria-invalid'],'true')
  assert.ok(form.elements.team.focused)
  fill({team:'patrick'})
  assert.equal(find('.identity-error').textContent,'')
  submit()
  assert.equal(find('.identity-error').textContent,'Team name taken.')
  assert.equal(storage.data.size,0)
})

test('damaged or blocked storage falls back without losing the visit',()=>{
  for(const bad of ['{','null','[]','{"name":7,"avatar":"x","color":"red;}"}'])
    assert.match(open(memory({[KEY]:bad})).main.innerHTML,/<b>Soren<\/b>/)
  const deny=()=>{throw Error('denied')}
  const {main,edit,submit,find,leave}=open({getItem:deny,setItem:deny,removeItem:deny})
  edit({team:'Drizzle'})
  submit()
  assert.match(main.innerHTML,/<b>Drizzle<\/b>/)
  assert.match(find('.identity-status').textContent,/until reload/)
  leave()
  open(memory())
})

test('each league keeps its own look',()=>{
  const storage=memory({[KEY]:JSON.stringify({name:'Gale Force',avatar:'wind',color:'sand'})})
  const teams=['Me','You']
  const {colors}=teamIdentities({league:'other',teams,defaultName:'Me',colors:COLORS,icon:()=>'',symbols:[0,1],storage})
  assert.deepEqual([teams[0],colors[0]],['Me',COLORS[0]])
})

test('the server and the static build both ship the identity module',()=>{
  const read=file=>readFileSync(new URL('../'+file,import.meta.url),'utf8')
  assert.match(read('server.js'),/\['\/identity\.js','text\/javascript'\]/)
  for(const file of ['identity.js','demo.js','team.js','map.js','style.css']) assert.equal(read('docs/'+file),read('public/'+file),file)
})
