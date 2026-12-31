const $ = id => document.getElementById(id);
const labels = {
  target:'This week',matched:'Same safe areas',earth:'Earth and light',clouds:'Clouds',camera:'Camera',tiles:'Local detail',
  atlas:'Deep zoom',maps:'Weather maps',weather:'City weather',bars:'City bars',duel:'Duel',
  segments:'Duel segments',sheet:'Moving sheet',touch:'Touch gestures',haptics:'Haptic requests',
  models:'Characters and props','city-objects':'City toys',clips:'Clips',interact:'Interactions',
  placement:'Placement','cast-channel':'Cast controls',preview:'Preview',quality:'Quality modes',
  diagnostics:'Diagnostics',share:'Share sheets',menu:'Week picker',
  ordering:'Cast and city labels',decode:'Texture compatibility',
  recovery:'Renderer recovery', tracking:'Native telemetry',
  cues:'Mascot and meter cues', 'cue-city':'City motion', 'cue-avatars':'Avatar motion',
  'cue-rivals':'Avatar rivalries', 'cue-title':'Title beat', 'cue-rewards':'Rewards and ticket', 'cue-controls':'Motion controls',
  'rivals-stare':'Rivalries · Stare', 'rivals-flex':'Rivalries · Left wins',
  'rivals-slump':'Rivalries · Right wins', 'rivals-shake':'Rivalries · Close finish',
};
const names = {
  day:'Daylight', night:'Night lights',clouds:'Sunlit clouds','clouds-night':'Night clouds',
  lake:'Buffalo & Cleveland',pacific:'Honolulu & Bangor',tie:'Seattle & Portland',
  team:'Team totals', 'day-gain':'Daily gains', 'no-gain':'No gain',
  guard:'Protected inset', roof:'Bangor tap', 'week-tap':'Tap Seattle', 'week-pan':'Pan the map',
  'duel-name':'Duel city name', 'duel-score':'Duel score', 'duel-column':'Duel column',
  marker:'Bangor marker', toy:'New Orleans toy', 'zoom-limit':'Zoom resistance',
  'active-window':'Active frame window', 'damaged-maps':'Reject damaged layers', 'quality-cycle':'Quality tiers',
  'rate-cycle':'Rest and wake', 'thermal-active':'Heat during motion', 'thermal-cycle':'Heat at rest', 'radar-edge':'Leaving radar coverage', 'late-radar':'Delayed radar replay',
  'repeat-roof':'Tap Bangor twice', miss:'Tap open water', 'clear-selection':'Deselect Bangor',
  'double-tap':'Double tap to zoom', 'before-draft':'Before the draft',
  'empty-day':'No reports · day', 'empty-night':'No reports · night',
  'empty-landing':'First week · landing', 'after-landing':'First week · return',
  'device-info':'Device context', 'reset-day':'Restore maps', 'surface-night':'Night surface',
  'lost-clock':'Resume drawing', 'reset-landing':'Restore mascot', 'reset-duel':'Restore a duel',
  'matched-recovery':'Seattle after reset',
  'week-recovery':'Week after reset',
  'matched-week':'Week 4', 'matched-city':'Tap Seattle', 'matched-duel':'Open a duel', 'matched-return':'Pinch to return',
  'week-menu':'Choose a week', 'week-three':'Select Week 3', 'week-closed':'Dismiss week picker',
  'draft-front':'Draft · foreground', 'draft-overlap':'Draft · overlap',
  'caption-front':'Duel text · foreground', 'caption-overlap':'Duel text · overlap',
  'column-front':'Chicago · foreground', 'column-overlap':'Chicago · overlap',
  'prop-front':'Gauge · foreground', 'prop-overlap':'Gauge · overlap',
  reserve:'Restore city labels','bar-route':'Metric changes','play-all':'All clips','interact-all':'All gestures',
  'rgba-day':'Earth · CPU decode','rgba-gauge':'Gauge · CPU decode','float-wind':'Wind · half float',
  week:'Week 4',viirs:'City lights',sentinel:'San Francisco', 'share-text':'Text only','share-card':'Score card',
};
function title(id) {
  if (names[id]) return names[id];
  const pair = id.match(/^(?:stare|flex|slump|shake)-([A-Z][a-z]+)-([A-Z][a-z]+)$/);
  if (pair) return pair[1]+' vs '+pair[2];
  const words = id.replace(/^(model-city|model-|move-|clip-|tile-|cue-)/,'').replaceAll('-',' ').replace(/([a-z])([A-Z])/g,'$1 $2');
  return words[0].toUpperCase() + words.slice(1);
}
const items = await (await fetch('/index.json')).json();
const groups = [...new Set(items.map(row=>row.group))];
const avatars = [...new Set(items.filter(v=>v.group.startsWith('rivals-')).map(v=>v.id.split('-')[1]))].sort();
for (const side of ['left','right']) {
  for (const name of avatars) $(side).add(new Option(name,name));
  $(side).onchange=()=>go(opponents(step.value));
}
const select = $('case');
const step = $('group');
function opponents(group) {
  return [group.slice('rivals-'.length),$('left').value,$('right').value].join('-');
}
for (const key of Object.keys(labels).concat(groups.filter(k=>!labels[k]))) {
  if (groups.includes(key)) step.add(new Option(labels[key] || title(key), key));
}
$('total').textContent = items.length+' pairs';
if (!items.length) {
  for (const input of document.querySelectorAll('button,select,input')) input.disabled = true;
}
const modes = ['pair','wipe','error'];
function mode(key) {
  $('stage').className = key;
  for (const k of modes) $(k).setAttribute('aria-pressed',String(key===k));
  if (key==='error') $('delta').src = '/frames/'+select.value+'/android-error.png';
}
for (const k of modes) $(k).onclick = () => mode(k);
$('slider').oninput = event => $('frames').style.setProperty('--cut',event.target.value+'%');
function open(id) {
  const row = items.find(v=>v.id===id) || items.find(v=>v.id==='day') || items[0];
  if (!row) { $('note').textContent='Waiting for a pair of captures.'; return; }
  step.value = row.group;
  const group = items.filter(v=>v.group===row.group);
  select.replaceChildren(...group.map(v=>new Option(title(v.id),v.id)));
  select.value = row.id;
  // During a capture run the flat list still works for a partial grid.
  const grid = row.group.startsWith('rivals-') && group.length===64;
  select.parentElement.hidden = grid;
  $('rivals').hidden = !grid;
  if (row.group.startsWith('rivals-')) {
    const [,left,right] = row.id.split('-');
    $('left').value=left;
    $('right').value=right;
  }
  const base = '/frames/'+row.id+'/';
  for (const side of ['ios','android']) {
    $(side).alt = title(row.id)+(side==='ios'?' on iOS Metal':' on Android Vulkan');
    $(side).src = $('open-'+side).href = base+side+'.png';
  }
  if ($('stage').className==='error') $('delta').src = base+'android-error.png';
  $('mean').textContent = row.whole.mae.toFixed(3);
  $('p99').textContent = row.whole.p99.toFixed(1);
  $('extra-label').textContent = row.detail ? 'Subject error' : 'RMSE';
  $('extra').textContent = (row.detail ? row.detail.mae : row.whole.rmse).toFixed(3);
  $('sheet').hidden = !row.sheet;
  $('sheet').href = '/sheets/'+row.group+(row.page ? '-'+row.page : '')+'.png';
  $('sheet').textContent = row.page ? 'Sheet '+row.page : 'Contact sheet';
  const state = row.verified===false ? 'Needs review' : !row.current ? 'Earlier build' :
    row.verified ? 'Checked' : 'Awaiting checks';
  const info = [(select.selectedIndex+1)+' of '+group.length,state];
  if (row.contextOnly) info.push('Visual context only for '+row.contextOnly);
  else if (row.reduced) info.push('Reduce Motion');
  else if (row.phase!=null) info.push('Pose at '+Number(row.phase.toFixed(4))+' s');
  else if (row.anchorMaxPoints!=null) {
    const delta = row.anchorMaxPoints;
    info.push(delta===0 ? 'Anchors aligned' :
      'Anchor error '+(delta<.001 ? '< 0.001' : delta.toFixed(3))+' pt');
  }
  if (row.contactTicks) {
    info.push(row.contactTicks.length ? 'Hit at tick '+row.contactTicks.join(', ') : 'No hit');
  }
  $('note').textContent = info.join('  ·  ');
  document.title = title(row.id)+' · Fantasy Snowfall';
}
function go(id) {
  if (location.hash!=='#'+id) history.pushState(null,'','#'+id);
  open(id);
}
function skip(delta) {
  if (!items.length) return;
  const options = Array.from(select.options);
  if (options.length>1) go(options[(select.selectedIndex+delta+options.length)%options.length].value);
  else {
    const n=step.options.length;
    go(items.find(v=>v.group===step.options[(step.selectedIndex+delta+n)%n].value).id);
  }
}
$('prev').onclick=()=>skip(-1);
$('next').onclick=()=>skip(1);
step.onchange=()=>{
  const pair=step.value.startsWith('rivals-') && items.find(v=>v.id===opponents(step.value));
  go((pair || items.find(v=>v.group===step.value)).id);
};
select.onchange=()=>go(select.value);
window.onkeydown = e => {
  if (e.altKey || e.metaKey || e.ctrlKey || ['INPUT','SELECT'].includes(e.target.tagName)) return;
  if (e.key==='ArrowRight' || e.key==='ArrowLeft') skip(e.key==='ArrowRight'?1:-1);
};
window.onhashchange=()=>open(location.hash.slice(1));
open(location.hash.slice(1));
