// Data tab: browse the weekly archive in weather units or as points under any method.
// Nothing here changes league settings. Statistics are pure functions so tests can check them.
import {createScorer,weekInfo,rateLabel,formatAmount,POSITIONS,METHODS} from './scoring/index.js'
import {history,rules} from './scoring/replay.js'

export const CORE=['rain','snow','temperature']
const TAVG={label:'Mean temperature',field:'tavg',unit:'°F',methods:[],describe:'The week\'s mean temperature, before comparing with normal'}
const METRICS={...Object.fromEntries(CORE.map(k=>[k,POSITIONS[k]])),tavg:TAVG,
  ...Object.fromEntries(Object.entries(POSITIONS).filter(([k])=>!CORE.includes(k)&&!k.endsWith('Belt')))}
// Seasons run July to June, so the year axis does too and winter stays in one piece.
export const YEAR=Array.from({length:52},(_,i)=>(i+26)%52+1)
const SPANS={all:['All year',null],winter:['Nov–Mar',[11,12,1,2,3]],djf:['Dec–Feb',[12,1,2]],mam:['Mar–May',[3,4,5]],
  jja:['Jun–Aug',[6,7,8]],summer:['May–Sep',[5,6,7,8,9]],son:['Sep–Nov',[9,10,11]]}

const stations=history.stations
// The rare ISO week 53 is counted with week 52.
const weeks=history.weekStarts.map(d=>{const w=weekInfo(d);return {date:d,week:Math.min(52,w.isoWeek),month:w.month,season:w.season}})
const seasons=[...new Set(weeks.map(w=>w.season))].sort((a,b)=>b-a)
const seasonName=y=>`${y-1}-${String(y).slice(2)}`

export function quantile(sorted,q){
  if(!sorted.length) return null
  const at=(sorted.length-1)*q, i=Math.floor(at)
  return sorted[i]+(at-i)*((sorted[i+1]??sorted[i])-sorted[i])
}
export function summarize(values){
  const v=Float64Array.from(values).sort(), n=v.length
  if(!n) return {n:0}
  return {n,mean:v.reduce((a,b)=>a+b,0)/n,p10:quantile(v,.1),p25:quantile(v,.25),median:quantile(v,.5),
    p75:quantile(v,.75),p90:quantile(v,.9),min:v[0],max:v[n-1],zero:v.filter(x=>x===0).length/n}
}
// Bars cover values up to the 99th percentile; the last one collects everything above it.
// Common zeros are reported separately because they would flatten every other bar.
export function histogram(values){
  const total=values.length, zeros=values.filter(v=>v===0).length
  const split=zeros/total>.15
  const v=(split?values.filter(x=>x!==0):[...values]).sort((a,b)=>a-b)
  if(!v.length) return {bins:[],zeros,split,total}
  const top=quantile(v,.99), low=v[0]
  let gap=Infinity
  for(let i=1;i<v.length;i++) if(v[i]-v[i-1]>1e-6) gap=Math.min(gap,v[i]-v[i-1])
  const span=Math.max(top-Math.min(low,split?0:low),1e-6)
  // Keep the bar width a multiple of the reporting step, or bars alternate tall and short.
  const fits=s=>s>=span/28 && (gap===Infinity||gap<s/10||Math.abs(s/gap-Math.round(s/gap))<1e-4&&s>=gap-1e-6)
  let step=null
  for(let e=-2;e<5&&step==null;e++) for(const m of [1,2,5]) if(step==null&&fits(m*10**e)) step=m*10**e
  step??=1
  const start=Math.floor((split&&low>0?0:low)/step+1e-6)
  const last=Math.max(start,Math.floor(top/step+1e-6))
  const bins=Array.from({length:last-start+1},(_,i)=>({from:(start+i)*step,to:(start+i+1)*step,count:0}))
  for(const x of v) bins[Math.min(bins.length-1,Math.floor(x/step+1e-6)-start)].count++
  if(v.at(-1)>=bins.at(-1).to-1e-6) bins.at(-1).open=true
  return {bins,zeros,split,total,step}
}

let scorer=null, scoredRules=null
const cache=new Map()
// Every reported week for a metric: {s: station index, w: week index, v: value}.
// measure 'weather' is the observation; otherwise it names a scoring method.
export function rowsFor(metric,measure='weather'){
  if(scoredRules!==rules()){
    scoredRules=rules()
    // One snowfall metric covers every city here, even if the league splits its slots.
    scorer=createScorer(history,{...scoredRules,snowSlots:'single'})
    cache.clear()
  }
  const key=metric+'/'+measure
  if(cache.has(key)) return cache.get(key)
  const p=METRICS[metric], rows=[]
  stations.forEach((st,s)=>{
    const raw=history.series[st.id][p.field]
    const scored=p.anomaly||measure!=='weather'
    if(measure!=='weather'&&!scorer.eligible(st.id,metric).ok) return
    raw.forEach((x,w)=>{
      // A week still in progress would look artificially small.
      if(x==null||history.status?.[st.id]?.[w]?.status==='live') return
      let v=p.value?p.value(x):x
      if(scored){
        const r=scorer.score(st.id,metric,weeks[w].date,measure==='weather'?{}:{method:measure})
        v=measure==='weather'?r.value:r.points
      }
      if(Number.isFinite(v)) rows.push({s,w,v})
    })
  })
  cache.set(key,rows)
  return rows
}
export function inWeeks(when){
  if(!(when in SPANS)) return w=>w.week===Number(when.slice(1))
  const months=SPANS[when][1]
  return w=>!months||months.includes(w.month)
}
export function inSeasons(which){
  const {fromSeason,toSeason}=rules().baseline
  if(which==='all') return ()=>true
  if(which==='baseline') return w=>w.season>=fromSeason&&w.season<=toSeason
  if(which==='heldout') return w=>w.season>toSeason
  if(which==='last10') return w=>w.season>seasons[0]-10
  return w=>w.season===Number(which)
}

const around=n=>new Date(Date.UTC(2026,0,1+(n-1)*7)).toLocaleDateString('en-US',{month:'short',day:'numeric',timeZone:'UTC'})
const weekName=n=>`Week ${n} · around ${around(n)}`
const pct=x=>x==null?'—':x>0&&x<.01?'<1%':x<1&&x>.99?'>99%':Math.round(x*100)+'%'
const tidy=x=>String(+x.toFixed(2)).replace('-','−')
// Dark-to-light steps of one blue; values near the bottom recede into the card.
const RAMP=['#1b2b45','#0e3d7e','#0f4a96','#1757ac','#1b64be','#2370cd','#338ced','#519ced','#6aabf1','#84b9f3','#b6d5f8']

export function dataExplorer(){
  const state={metric:'rain',measure:'weather',place:'all',season:'all',when:'all',sort:'mean',dir:-1,order:'newest',shown:50}
  let root=null, view=null, observer=null, width=0
  const metric=()=>METRICS[state.metric]
  const points=()=>state.measure!=='weather'
  const digits=()=>points()?1:/^precip/.test(metric().field)?2:1
  const unit=()=>points()?'pts':metric().unit
  const num=v=>v==null||!Number.isFinite(v)?'—':v.toFixed(digits()).replace('-','−')
  const full=v=>num(v)+(v==null?'':' '+unit())
  const placeName=()=>state.place==='all'?'All cities':state.place.startsWith('r:')?state.place.slice(2):stations[+state.place.slice(2)].city
  const whenName=()=>!(state.when in SPANS)?weekName(+state.when.slice(1)):SPANS[state.when][0]

  function compute(){
    const bySeason=inSeasons(state.season), byWeek=inWeeks(state.when)
    const okSeason=weeks.map(bySeason), okWeek=weeks.map(byWeek)
    const here=stations.map((st,s)=>state.place==='all'||(state.place.startsWith('r:')?st.region===state.place.slice(2):s===+state.place.slice(2)))
    const year=Array.from({length:53},()=>[]), picked=[]
    const cities=stations.map(()=>({values:[],year:Array.from({length:53},()=>[0,0])}))
    for(const r of rowsFor(state.metric,state.measure)){
      if(!okSeason[r.w]) continue
      const n=weeks[r.w].week, cell=cities[r.s].year[n]
      cell[0]+=r.v;cell[1]++
      if(okWeek[r.w]) cities[r.s].values.push(r.v)
      if(!here[r.s]) continue
      year[n].push(r.v)
      if(okWeek[r.w]) picked.push(r)
    }
    // Only weeks the archive covers count as missing; the newest ones may just be unpublished.
    const possible=weeks.filter((_,i)=>i<(history.archiveWeeks??weeks.length)&&okSeason[i]&&okWeek[i]).length
    const share=(rows,cityCount)=>possible?Math.min(1,rows.filter(r=>r.w<(history.archiveWeeks??weeks.length)).length/(possible*cityCount)):null
    return {picked,stats:summarize(picked.map(r=>r.v)),hist:histogram(picked.map(r=>r.v)),
      year:YEAR.map(n=>{const {n:count,...s}=summarize(year[n]);return {...s,count}}),
      coverage:share(picked,here.filter(Boolean).length),
      reporting:new Set(picked.map(r=>r.s)).size,placeCities:here.filter(Boolean).length,
      cities:cities.map((c,s)=>({s,...summarize(c.values),year:YEAR.map(n=>c.year[n][1]?c.year[n][0]/c.year[n][1]:null)}))}
  }

  const option=(value,label,current)=>`<option value="${value}" ${String(current)===String(value)?'selected':''}>${label}</option>`
  const group=(label,options)=>`<optgroup label="${label}">${options}</optgroup>`
  function controls(){
    const {fromSeason,toSeason}=rules().baseline
    const field=(label,name,options)=>`<label>${label}<select name="${name}">${options}</select></label>`
    const metrics=keys=>keys.map(k=>option(k,METRICS[k].label,state.metric)).join('')
    const regions=[...new Set(stations.map(s=>s.region))].sort()
    const methodName=m=>m==='fixed'?rateLabel({...rules(),methods:{...rules().methods,[state.metric]:'fixed'}},state.metric):METHODS[m].label
    return `<div class="data-filters">
      ${field('Metric','metric',group('Used by the app',metrics(CORE))+group('Also in the data',metrics(Object.keys(METRICS).filter(k=>!CORE.includes(k)))))}
      ${field('Show as','measure',option('weather','Weather ('+metric().unit+')',state.measure)+(metric().methods.length?group('Points',metric().methods.map(m=>option(m,methodName(m)+(rules().methods[state.metric]===m?' · in use':''),state.measure)).join('')):''))}
      ${field('Cities','place',option('all','All cities',state.place)+group('Regions',regions.map(r=>option('r:'+r,r,state.place)).join(''))+group('City',stations.map((s,i)=>[s,i]).sort((a,b)=>a[0].city.localeCompare(b[0].city)).map(([s,i])=>option('c:'+i,s.city+', '+s.state,state.place)).join('')))}
      ${field('Seasons (Jul–Jun)','season',option('all','All since 2006-07',state.season)+option('last10','Last 10',state.season)+option('baseline',`Normals: ${seasonName(fromSeason)} to ${seasonName(toSeason)}`,state.season)+option('heldout','After normals: '+seasonName(toSeason+1)+' on',state.season)+group('One season',seasons.map(y=>option(y,seasonName(y),state.season)).join('')))}
      ${field('Weeks of the year','when',Object.entries(SPANS).map(([k,[l]])=>option(k,l,state.when)).join('')+group('One week',YEAR.map(n=>option('w'+n,weekName(n),state.when)).join('')))}
    </div>`
  }
  function tiles(){
    const s=view.stats
    const tile=(label,value,extra='')=>`<div><small>${label}</small><b>${value}</b>${extra?`<small>${extra}</small>`:''}</div>`
    return `<div class="data-tiles">${[
      tile('Median',num(s.median),unit()),tile('Mean',num(s.mean),unit()),tile('90th percentile',num(s.p90),unit()),tile('Highest',num(s.max),unit()),
      tile('Weeks at zero',s.n?pct(s.zero):'—'),
      tile(points()?'Weeks scored':'Weeks reported',s.n.toLocaleString('en-US'),`${pct(view.coverage)} of possible · ${view.reporting} of ${view.placeCities} ${view.placeCities===1?'city':'cities'}`)
    ].join('')}</div>`
  }
  function ticks(lo,hi,count=4){
    const raw=(hi-lo)/count||1, e=10**Math.floor(Math.log10(raw))
    const step=[1,2,5,10].map(m=>m*e).find(x=>x>=raw-1e-9)
    const first=Math.floor(lo/step+1e-9), last=Math.ceil(hi/step-1e-9)
    return Array.from({length:Math.max(1,last-first)+1},(_,i)=>(first+i)*step)
  }
  const plot=(W,H)=>({W,H,l:44,r:10,t:12,b:26})
  function grid(p,marks,y,label){
    return marks.map(t=>`<line class="gridline" x1="${p.l}" x2="${p.W-p.r}" y1="${y(t)}" y2="${y(t)}"/><text x="${p.l-7}" y="${y(t)+4}" text-anchor="end">${label(t)}</text>`).join('')
  }
  function yearChart(W){
    const p=plot(W,260), data=view.year, have=data.filter(d=>d.count)
    if(!have.length) return '<p>No reported weeks for these filters.</p>'
    const marks=ticks(Math.min(0,...have.map(d=>d.p10)),Math.max(...have.map(d=>Math.max(d.p90,d.mean))))
    const lo=marks[0], hi=marks.at(-1), slot=(W-p.l-p.r)/52
    const x=i=>p.l+slot*(i+.5), y=v=>p.t+(p.H-p.t-p.b)*(1-(v-lo)/(hi-lo))
    // Break shapes where a week has no reports instead of drawing across the hole.
    const runs=[];data.forEach((d,i)=>{if(d.median==null) return;if(!i||data[i-1].median==null) runs.push([]);runs.at(-1).push(i)})
    const band=(a,b,cls)=>runs.map(r=>`<path class="${cls}" d="M${r.map(i=>`${x(i)},${y(data[i][b])}`).join('L')}L${[...r].reverse().map(i=>`${x(i)},${y(data[i][a])}`).join('L')}Z"/>`).join('')
    const line=(k,cls)=>runs.map(r=>`<path class="${cls}" d="M${r.map(i=>`${x(i)},${y(data[i][k])}`).join('L')}"/>`).join('')
    const chosen=inWeeks(state.when), monthOf=n=>new Date(Date.UTC(2026,0,1+(n-1)*7)).getUTCMonth()
    const highlight=state.when==='all'?'':YEAR.map((n,i)=>chosen({week:n,month:monthOf(n)+1})?`<rect class="chosen" x="${p.l+slot*i}" y="${p.t}" width="${slot+.3}" height="${p.H-p.t-p.b}"/>`:'').join('')
    const months=YEAR.map((n,i)=>i===0||monthOf(n)!==monthOf(YEAR[i-1])?[i,monthOf(n)]:null).filter(Boolean)
      .map(([i,m])=>`<text x="${p.l+slot*i}" y="${p.H-7}">${W<520?'JFMAMJJASOND'[m]:'Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec'.split(' ')[m]}</text>`).join('')
    return `<svg width="${W}" height="${p.H}" role="img" aria-label="${metric().label} by week of the year, ${placeName()}. Values are in the table below.">
      ${highlight}${grid(p,marks,y,tidy)}${band('p10','p90','band')}${band('p25','p75','band')}${line('mean','line mean')}${line('median','line median')}
      ${months}<line class="cross" y1="${p.t}" y2="${p.H-p.b}" hidden/>
      ${YEAR.map((n,i)=>`<rect class="hit" data-week="${n}" data-x="${x(i)}" x="${p.l+slot*i}" y="${p.t}" width="${slot}" height="${p.H-p.t-p.b}"/>`).join('')}</svg>`
  }
  const binName=b=>b.open?`${tidy(b.from)} ${unit()} or more`:`${tidy(b.from)} to under ${tidy(b.to)} ${unit()}`
  function histChart(W){
    const {bins,total}=view.hist
    if(!bins.length) return `<p>${total?'Every week was zero.':'No reported weeks for these filters.'}</p>`
    const p=plot(W,236), marks=ticks(0,Math.max(...bins.map(b=>b.count))/total*100,3)
    const slot=(W-p.l-p.r)/bins.length, bar=Math.max(1,Math.min(24,slot-2)), base=p.H-p.b
    const y=v=>p.t+(base-p.t)*(1-v/marks.at(-1)), every=Math.ceil(bins.length/Math.max(3,Math.floor(W/62)))
    return `<svg width="${W}" height="${p.H}" role="img" aria-label="Distribution of ${metric().label}, ${placeName()}, ${whenName()}. Values are in the table below.">
      ${grid(p,marks,y,t=>tidy(t)+'%')}
      ${bins.map((b,i)=>{
        const x=p.l+slot*i+(slot-bar)/2, top=y(b.count/total*100), h=base-top, r=Math.min(4,h,bar/2)
        return `<g class="bin" data-bin="${i}"><rect class="hit" x="${p.l+slot*i}" y="${p.t}" width="${slot}" height="${base-p.t}"/>${b.count?`<path d="M${x},${base}v${-(h-r)}q0,${-r} ${r},${-r}h${bar-2*r}q${r},0 ${r},${r}v${h-r}Z"/>`:''}</g>${i%every===0?`<text x="${p.l+slot*i}" y="${p.H-7}" text-anchor="middle">${tidy(b.from)}</text>`:''}`
      }).join('')}</svg>`
  }
  const table=(head,rows)=>`<details><summary>Show as a table</summary><div class="scroll"><table><tr>${head.map(h=>`<th>${h}</th>`).join('')}</tr>${rows.map(r=>`<tr>${r.map(c=>`<td>${c}</td>`).join('')}</tr>`).join('')}</table></div></details>`
  const COLUMNS=[['mean','Mean'],['median','Median'],['p90','90th'],['max','Highest'],['zero','Zero'],['n','Weeks']]
  function cityTable(){
    const region=state.place.startsWith('r:')?state.place.slice(2):null
    const list=view.cities.filter(c=>!region||stations[c.s].region===region)
    const cells=list.flatMap(c=>c.year).filter(v=>v!=null).sort((a,b)=>a-b)
    const lo=Math.min(quantile(cells,.02)??0,metric().field==='tavg'&&!points()&&!metric().anomaly?Infinity:0), hi=quantile(cells,.98)??1
    const color=v=>v==null?'none':RAMP[Math.max(0,Math.min(RAMP.length-1,Math.floor((v-lo)/((hi-lo)||1)*RAMP.length)))]
    list.sort((a,b)=>state.sort==='city'?state.dir*stations[a.s].city.localeCompare(stations[b.s].city)
      :!a.n||!b.n?(b.n>0)-(a.n>0):state.dir*(a[state.sort]-b[state.sort]))
    const heading=([k,l])=>`<th aria-sort="${state.sort===k?state.dir<0?'descending':'ascending':'none'}"><button data-sort="${k}">${l}${state.sort===k?state.dir<0?' ↓':' ↑':''}</button></th>`
    return `<section class="data-card"><h3>${region??'All cities'}, compared</h3>
      <p>Strips show the mean for each week, July to June. Numbers cover ${whenName().replace('All year','the whole year')}. Select a city to filter to it.</p>
      <div class="key"><span>${tidy(+lo.toFixed(1))} ${unit()}</span><i style="background:linear-gradient(90deg,${RAMP})"></i><span>${tidy(+hi.toFixed(1))}+ ${unit()}</span><span>Blank = no reports</span></div>
      <div class="scroll tall"><table class="cities"><thead><tr>${heading(['city','City'])}<th class="yearstrip"><span>Jul</span><span>Oct</span><span>Jan</span><span>Apr</span><span>Jun</span></th>${COLUMNS.map(heading).join('')}</tr></thead><tbody>
      ${list.map(c=>`<tr class="${state.place==='c:'+c.s?'on':''}"><td><button data-city="${c.s}">${stations[c.s].city} <small>${stations[c.s].state}</small></button></td>
        <td class="yearstrip"><svg data-strip="${c.s}" viewBox="0 0 52 1" preserveAspectRatio="none" aria-hidden="true">${c.year.map((v,i)=>v==null?'':`<rect x="${i}" width="1.03" height="1" fill="${color(v)}"/>`).join('')}</svg></td>
        ${COLUMNS.map(([k])=>`<td>${!c.n?'—':k==='n'?c.n.toLocaleString('en-US'):k==='zero'?pct(c.zero):num(c[k])}</td>`).join('')}</tr>`).join('')}</tbody></table></div></section>`
  }
  function reading(r){
    const st=stations[r.s], p=metric(), raw=history.series[st.id][p.field][r.w]
    if(!p.anomaly) return state.metric==='tavg'?raw.toFixed(1)+' °F':formatAmount(state.metric,p.value?p.value(raw):raw)
    const s=scorer.score(st.id,state.metric,weeks[r.w].date)
    return formatAmount(state.metric,s.value,{signed:s.signed,observed:s.observed})
  }
  function weekTable(){
    const sorts={newest:(a,b)=>b.w-a.w||b.v-a.v,oldest:(a,b)=>a.w-b.w||b.v-a.v,highest:(a,b)=>b.v-a.v||b.w-a.w,lowest:(a,b)=>a.v-b.v||b.w-a.w}
    const list=[...view.picked].sort(sorts[state.order]).slice(0,state.shown)
    return `<section class="data-card"><h3>Individual weeks <select name="order" aria-label="Sort weeks">${Object.keys(sorts).map(k=>option(k,k[0].toUpperCase()+k.slice(1)+(k==='newest'||k==='oldest'?' first':' values'),state.order)).join('')}</select></h3>
      <div class="scroll tall"><table><thead><tr><th>Week of</th><th>City</th><th>Observed</th>${points()?'<th>Points</th>':''}</tr></thead><tbody>${list.map(r=>`<tr><td>${weeks[r.w].date}</td><td>${stations[r.s].city}, ${stations[r.s].state}</td><td>${reading(r)}</td>${points()?`<td>${r.v.toFixed(2)}</td>`:''}</tr>`).join('')}</tbody></table></div>
      <p>Showing ${list.length.toLocaleString('en-US')} of ${view.picked.length.toLocaleString('en-US')} weeks. ${list.length<view.picked.length?'<button data-more="true">Show 100 more</button>':''}</p></section>`
  }
  function charts(){
    for(const [id,draw] of [['year',yearChart],['hist',histChart]]){
      const el=root.querySelector(`[data-chart=${id}]`)
      el.innerHTML=draw(Math.max(240,Math.floor(el.clientWidth)))
    }
  }
  function render(){
    view=compute()
    const focus=root.contains(document.activeElement)?document.activeElement:null
    const again=focus?.name?`[name=${focus.name}]`:['sort','city','more'].filter(k=>focus?.dataset?.[k]).map(k=>`[data-${k}="${focus.dataset[k]}"]`)[0]
    const scrolls=[...root.querySelectorAll('.tall')].map(el=>el.scrollTop)
    const {hist}=view, m=metric(), measure=points()?'points':'amount'
    root.innerHTML=`${controls()}
      <p class="data-note"><b>${m.label}.</b> ${m.describe}. ${points()?METHODS[state.measure].describe+' ':''}${m.anomaly||points()?`Normals use ${seasonName(rules().baseline.fromSeason)} to ${seasonName(rules().baseline.toSeason)}. `:''}Changing anything here leaves league scoring alone.</p>
      ${tiles()}
      <div class="data-grid">
        <section class="data-card"><h3>By week of the year <small>${placeName()} · ${unit()}</small></h3>
          <div class="legend"><span><i class="k-median"></i>Median</span><span><i class="k-mean"></i>Mean</span><span><i class="k-mid"></i>Middle 50%</span><span><i class="k-wide"></i>10th–90th percentile</span></div>
          <div data-chart="year"></div><p>Select a week to filter to it.${state.when==='all'?'':' <button data-all="true">Show all year</button>'}</p>
          ${table(['Week','10th','25th','Median','Mean','75th','90th','Highest','Weeks'],YEAR.map((n,i)=>{const d=view.year[i];return [weekName(n),...['p10','p25','median','mean','p75','p90','max'].map(k=>num(d[k])),d.count]}))}</section>
        <section class="data-card"><h3>Distribution <small>${placeName()} · ${whenName()}</small></h3>
          <div class="legend"><span>${hist.split?`<b>${pct(hist.zeros/hist.total)}</b> of weeks were zero and aren't drawn.`:`${view.stats.n.toLocaleString('en-US')} weeks`}</span></div>
          <div data-chart="hist"></div><p>Weekly ${measure}${points()?'':` (${unit()})`} across, share of all weeks up.${hist.bins.at(-1)?.open?' The last bar includes everything higher.':''}</p>
          ${table(['Range','Weeks','Share'],[...(hist.split?[['Zero',hist.zeros,pct(hist.zeros/hist.total)]]:[]),...hist.bins.map(b=>[binName(b),b.count,pct(b.count/hist.total)])])}</section>
      </div>${cityTable()}${weekTable()}<div class="data-tip" hidden></div>`
    charts()
    root.querySelectorAll('.tall').forEach((el,i)=>{el.scrollTop=scrolls[i]??0})
    if(again) root.querySelector(again)?.focus({preventScroll:true})
  }
  function tip(e){
    const box=root.querySelector('.data-tip'), cross=root.querySelector('.cross')
    if(!box) return
    const hit=e.target.closest?.('[data-week],[data-bin],[data-strip]')
    if(cross) cross.toggleAttribute('hidden',!hit?.dataset.week)
    box.hidden=!hit
    if(!hit) return
    let lines
    if(hit.dataset.week){
      const d=view.year.find((_,i)=>YEAR[i]===+hit.dataset.week)
      cross.setAttribute('x1',hit.dataset.x);cross.setAttribute('x2',hit.dataset.x)
      lines=[weekName(+hit.dataset.week),...(d.median==null?['No reports']:['Median '+full(d.median),'Mean '+full(d.mean),`Middle 50%: ${num(d.p25)} to ${full(d.p75)}`,`10th–90th: ${num(d.p10)} to ${full(d.p90)}`,'Highest '+full(d.max),d.count.toLocaleString('en-US')+' weeks'])]
    }else if(hit.dataset.bin){
      const b=view.hist.bins[+hit.dataset.bin]
      lines=[binName(b),pct(b.count/view.hist.total)+' of weeks',b.count.toLocaleString('en-US')+' weeks']
    }else{
      const box=hit.getBoundingClientRect(), i=Math.max(0,Math.min(51,Math.floor((e.clientX-box.left)/box.width*52)))
      const v=view.cities[+hit.dataset.strip].year[i]
      lines=[stations[+hit.dataset.strip].city,weekName(YEAR[i]),v==null?'No reports':'Mean '+full(v)]
    }
    box.replaceChildren(...lines.map((t,i)=>Object.assign(document.createElement(i?'div':'b'),{textContent:t})))
    box.style.left=Math.max(8,Math.min(innerWidth-box.offsetWidth-8,e.clientX+14))+'px'
    box.style.top=Math.max(8,e.clientY+box.offsetHeight+22>innerHeight?e.clientY-box.offsetHeight-12:e.clientY+16)+'px'
  }
  function click(e){
    e.stopPropagation()
    const week=e.target.closest('[data-week]')?.dataset.week, data=e.target.closest('button')?.dataset
    if(week) state.when=state.when==='w'+week?'all':'w'+week
    else if(!data) return
    else if(data.all) state.when='all'
    else if(data.city) state.place=state.place==='c:'+data.city?'all':'c:'+data.city
    else if(data.more) state.shown+=100
    else if(data.sort){
      state.dir=state.sort===data.sort?-state.dir:data.sort==='city'?1:-1
      state.sort=data.sort
    }
    if(!data?.more&&!data?.sort) state.shown=50
    render()
  }
  function change(e){
    e.stopPropagation()
    const {name,value}=e.target
    if(!(name in state)) return
    state[name]=value
    state.shown=50
    // Keep the same method when the next metric offers it.
    if(name==='metric'&&points()&&!metric().methods.includes(state.measure)) state.measure='weather'
    render()
  }
  return {mount(el){
    observer?.disconnect()
    root=el
    root.addEventListener('click',click)
    root.addEventListener('change',change)
    root.addEventListener('pointermove',tip)
    root.addEventListener('pointerleave',tip)
    render()
    width=root.clientWidth
    observer=new ResizeObserver(()=>{if(root.isConnected&&root.clientWidth!==width){width=root.clientWidth;charts()}})
    observer.observe(root)
  }}
}
