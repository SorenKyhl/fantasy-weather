// How a team looks: its name, avatar and color, plus the editor on the Team page.
// Names are stored and passed around as typed. Escape them wherever they enter HTML.

export const esc=s=>String(s).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;').replaceAll("'",'&#39;')

export const NAME_LIMIT=32
// The first four reuse the app's league symbols. The rest are drawn here.
export const avatars=[
  {key:'bolt',label:'Bolt',symbol:0},
  {key:'flake',label:'Flake',symbol:1},
  {key:'drop',label:'Drop',symbol:2},
  {key:'wind',label:'Wind',symbol:3},
  {key:'sun',label:'Sun',path:'M12 7a5 5 0 1 0 0 10 5 5 0 0 0 0-10M12 1v2m0 18v2M1 12h2m18 0h2M4.2 4.2l1.4 1.4m12.8 12.8 1.4 1.4M4.2 19.8l1.4-1.4M18.4 5.6l1.4-1.4'},
  {key:'cloud',label:'Cloud',path:'M7 19a5 5 0 0 1-.5-10A6 6 0 0 1 18 10a4.5 4.5 0 0 1-.5 9z'},
  {key:'moon',label:'Moon',path:'M20 14A9 9 0 1 1 10 4a7 7 0 0 0 10 10z'},
  {key:'twister',label:'Twister',path:'M3 4h18M5 8h14M8 12h9M10 16h5M12 20h2'},
]
// None of these match another demo team, so matchups and the map stay readable.
export const palette=[
  {key:'mint',label:'Mint',value:'#50edc6'},
  {key:'green',label:'Green',value:'#45d86b'},
  {key:'teal',label:'Teal',value:'#2bb8b0'},
  {key:'indigo',label:'Indigo',value:'#8f8cff'},
  {key:'magenta',label:'Magenta',value:'#f06bff'},
  {key:'red',label:'Red',value:'#ff6b5e'},
  {key:'sand',label:'Sand',value:'#d8b48a'},
  {key:'white',label:'White',value:'#f3f7ff'},
]

// Drop control, direction-override and stray surrogate characters, then tidy the spaces.
export function cleanName(value){
  if(typeof value!=='string') return ''
  return value.replace(/[\p{Cc}\p{Cs}\p{Zl}\p{Zp}\u200b\u200e\u200f\u202a-\u202e\u2066-\u2069\ufeff]/gu,' ').replace(/\s+/g,' ').trim()
}
export function nameError(name,others=[]){
  if(!/[\p{L}\p{N}\p{P}\p{S}]/u.test(name)) return 'Enter a team name.'
  if(name.length>NAME_LIMIT) return `Use ${NAME_LIMIT} characters or fewer.`
  if(others.some(other=>other.toLowerCase()===name.toLowerCase())) return 'Team name taken.'
  return ''
}
// Two letters for map markers, without cutting an emoji or accent in half.
export const initials=name=>[...new Intl.Segmenter().segment(name)].slice(0,2).map(s=>s.segment).join('')

function browserStorage(){
  try{return typeof window==='undefined'?null:window.localStorage}catch{return null}
}

// One league's team looks. The manager owns team 0. Every other team keeps its defaults.
// `teams` is updated in place so every view reads the same name.
export function teamIdentities({league,teams,defaultName,colors,icon,symbols,storage=browserStorage()}){
  const storageKey=`fantasy-weather:${league}:team:v1`
  const defaults={name:defaultName,avatar:avatars[0].key,color:palette[0].key}
  const teamColors=[...colors]
  const rivals=()=>teams.slice(1)
  let mine=load()
  apply()

  // Ignore any saved field this version can't show.
  function valid(saved){
    const name=cleanName(saved?.name)
    return {
      name:nameError(name,rivals())?defaults.name:name,
      avatar:avatars.some(a=>a.key===saved?.avatar)?saved.avatar:defaults.avatar,
      color:palette.some(c=>c.key===saved?.color)?saved.color:defaults.color,
    }
  }
  function load(){
    try{return valid(JSON.parse(storage.getItem(storageKey)))}catch{return {...defaults}}
  }
  function apply(){
    teams[0]=mine.name
    teamColors[0]=palette.find(c=>c.key===mine.color).value
  }
  const isDefault=look=>Object.keys(defaults).every(key=>look[key]===defaults[key])
  // Returns whether the browser kept the change. It applies to this visit either way.
  function save(look){
    mine=valid(look)
    apply()
    try{
      if(isDefault(mine)) storage.removeItem(storageKey)
      else storage.setItem(storageKey,JSON.stringify(mine))
      return true
    }catch{return false}
  }

  function glyph(key){
    const {symbol,path}=avatars.find(a=>a.key===key)
    return path?`<svg viewBox="0 0 24 24" width="23" height="23" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linejoin="round" stroke-linecap="round"><path d="${path}"/></svg>`:icon(symbol)
  }
  const badge=id=>`<span class="avatar" style="--c:${teamColors[id]}">${id===0?glyph(mine.avatar):icon(symbols[id])}</span>`

  const editButton='<button class="secondary" data-identity="edit" aria-haspopup="dialog">Edit team</button>'
  const dialog='<dialog aria-labelledby="identity-title" class="identity-dialog"></dialog>'
  function editor(){
    const choices=(name,list,show)=>`<div class="identity-choices">${list.map(item=>`<label><input type="radio" name="${name}" value="${item.key}" ${mine[name]===item.key?'checked':''}>${show(item)}${item.label}</label>`).join('')}</div>`
    return `<form novalidate>
      <h3 id="identity-title" tabindex="-1" autofocus>Edit team</h3>
      <div class="identity-preview"><span class="avatar"></span><div><small>Preview</small><b></b></div></div>
      <label>Team name<input name="team" required maxlength="${NAME_LIMIT}" autocomplete="off" aria-describedby="identity-error" value="${esc(mine.name)}"></label>
      <p id="identity-error" class="identity-error" role="alert"></p>
      <fieldset><legend>Avatar</legend>${choices('avatar',avatars,a=>glyph(a.key))}</fieldset>
      <fieldset><legend>Color</legend>${choices('color',palette,c=>`<i style="--c:${c.value}"></i>`)}</fieldset>
      <button type="button" class="secondary" data-identity="reset">Reset to default</button>
      <p class="identity-hint" role="status"></p>
      <footer><button type="button" class="secondary" data-close="true">Cancel</button><button data-identity="save">Save</button></footer>
    </form>`
  }
  function edit(main,redraw){
    const box=main.querySelector('.identity-dialog')
    box.innerHTML=editor()
    const form=box.querySelector('form'), {team,avatar,color}=form.elements
    const preview=box.querySelector('.identity-preview .avatar'), shownName=box.querySelector('.identity-preview b')
    const error=box.querySelector('.identity-error'), hint=box.querySelector('.identity-hint')
    const draft=()=>({name:cleanName(team.value),avatar:avatar.value,color:color.value})
    function fail(message){
      error.textContent=message
      team.setAttribute('aria-invalid',String(!!message))
    }
    function show(){
      const look=draft()
      preview.style.setProperty('--c',palette.find(c=>c.key===look.color).value)
      preview.innerHTML=glyph(look.avatar)
      shownName.textContent=look.name||'Team name'
    }
    form.oninput=()=>{fail('');hint.textContent='';show()}
    box.querySelector('[data-identity="reset"]').onclick=()=>{
      team.value=defaults.name
      avatar.value=defaults.avatar
      color.value=defaults.color
      fail('')
      show()
      hint.textContent='Default look restored. Save to keep it.'
    }
    form.onsubmit=event=>{
      event.preventDefault()
      const look=draft(), problem=nameError(look.name,rivals())
      if(problem){
        fail(problem)
        team.focus()
        return
      }
      const kept=save(look)
      box.close()
      redraw()
      main.querySelector('[data-identity="edit"]').focus()
      main.querySelector('.identity-status').textContent=kept?'Team saved in this browser.':'Team updated until reload. This browser blocked saving.'
    }
    show()
    box.showModal()
  }
  return {colors:teamColors,badge,editButton,dialog,edit}
}
