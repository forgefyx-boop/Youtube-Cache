const $ = (id) => document.getElementById(id);
const API = "https://www.googleapis.com/youtube/v3/search";
const KEY_STORE = "videofinder_api_key";
const DEFAULT_API_KEY = "AIzaSyB7RZNvWiyDBlU_j9QvX9iBwHiUielMCNg";
const DEFAULT_FORMAT = "best[ext=mp4]";
const POSITIONS_KEY = "videofinder_positions_v1";
const BROKEN_KEY = "videofinder_broken_v1";
const LIBRARY_KEY = "videofinder_library_cache_v1";
let nextPageToken = "";
let lastQuery = "";
let currentItems = [];
let libraryItems = [];
const jobs = new Map();
const Native = window.Capacitor?.Plugins?.YtDlpPlugin || (window.Capacitor?.registerPlugin ? window.Capacitor.registerPlugin("YtDlpPlugin") : null);

function getKey(){ return localStorage.getItem(KEY_STORE) || DEFAULT_API_KEY; }
function escapeHtml(s=""){return String(s).replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]))}
function setStatus(msg){$("status").textContent=msg;}
function readJSON(key, fallback){ try{return JSON.parse(localStorage.getItem(key)) ?? fallback}catch{return fallback} }
function writeJSON(key,value){ try{localStorage.setItem(key,JSON.stringify(value))}catch{} }
function fmtBytes(n){ if(!Number.isFinite(n)) return ""; const u=["B","KB","MB","GB"]; let i=0; while(n>=1024&&i<u.length-1){n/=1024;i++} return `${n.toFixed(i?1:0)} ${u[i]}`; }
function toFileUrl(path){ if(!path) return ""; if(window.Capacitor && Capacitor.convertFileSrc){ return Capacitor.convertFileSrc(path.startsWith("file://")?path:`file://${path}`); } return path; }
function watchUrl(id){ return `https://www.youtube.com/watch?v=${encodeURIComponent(id)}`; }

function positions(){ return readJSON(POSITIONS_KEY, {}); }
function savePosition(id, seconds){ const p=positions(); p[id]=Math.max(0, Number(seconds)||0); writeJSON(POSITIONS_KEY,p); }
function broken(){ return new Set(readJSON(BROKEN_KEY, [])); }
function markBroken(id){ const b=broken(); b.add(id); writeJSON(BROKEN_KEY,[...b]); renderBrokenFlags(); }
function isBroken(id){ return broken().has(id); }

function showOnlinePlayer(item){
  const id=item.id?.videoId || item.videoId;
  if(!id) return;
  $("localPlayer").classList.add("hidden"); $("localPlayer").removeAttribute("src"); $("localPlayer").load();
  $("player").src=`https://www.youtube-nocookie.com/embed/${encodeURIComponent(id)}?autoplay=1&playsinline=1&rel=0`;
  $("playingTitle").textContent=item.snippet?.title || item.title || "";
  $("playingChannel").textContent=item.snippet?.channelTitle || item.channelTitle || "Online";
  $("playerSection").classList.remove("hidden");
  $("playerSection").scrollIntoView({behavior:"smooth",block:"start"});
}

function showLocalPlayer(item){
  const url=toFileUrl(item.path);
  const id=item.id;
  $("player").src="about:blank";
  const video=$("localPlayer");
  video.classList.remove("hidden");
  video.src=url;
  video.currentTime=positions()[id] || 0;
  $("playingTitle").textContent=`${item.title || "Saved video"}${positions()[id]?" — resumed":""}`;
  $("playingChannel").textContent=item.mode==="download"?"Downloaded file":"Cached offline";
  $("playerSection").classList.remove("hidden");
  $("playerSection").scrollIntoView({behavior:"smooth",block:"start"});
  video.play().catch(()=>{});
}

function cardMarkup(item){
  const id=item.id?.videoId || item.videoId;
  const sn=item.snippet||item;
  const thumb=sn.thumbnails?.high?.url||sn.thumbnails?.medium?.url||sn.thumbnails?.default?.url||"";
  const badge=isBroken(id)?'<span class="badge">Broken</span>':'';
  return `<article class="video-card" data-id="${escapeHtml(id)}" role="button" tabindex="0" aria-label="Play ${escapeHtml(sn.title||"video")}">
    <div class="thumb-wrap"><img loading="lazy" src="${escapeHtml(thumb)}" alt=""><div class="thumb-play"><span></span></div></div>
    <div class="card-copy"><h3>${escapeHtml(sn.title||"Untitled video")}${badge}</h3><p>${escapeHtml(sn.channelTitle||"")}</p></div>
    <div class="card-actions">
      <button class="action-btn play" type="button" data-action="play">Play</button>
      <button class="action-btn cache" type="button" data-action="cache">Cache</button>
      <button class="action-btn download" type="button" data-action="download">Download</button>
    </div>
    <div class="job hidden" data-job="${escapeHtml(id)}"><div class="job-label"><span class="job-mode"></span><span class="job-percent"></span></div><div class="progress"><span></span></div><div class="job-actions"><button class="cancel-btn" type="button" data-action="cancel">Cancel</button></div></div>
  </article>`;
}

function render(items,append=false){
  if(!append)$("results").innerHTML="";
  $("results").insertAdjacentHTML("beforeend",items.map(cardMarkup).join(""));
  $("loadMore").classList.toggle("hidden",!nextPageToken);
}

async function search(query,append=false){
  const key=getKey();
  if(!key){setStatus("Search is not configured.");return;}
  if(!append){lastQuery=query;nextPageToken="";currentItems=[];$("playerSection").classList.add("hidden");$("player").src="about:blank";$("localPlayer").classList.add("hidden");$("localPlayer").removeAttribute("src");$("results").innerHTML="";setStatus("Searching…");}
  else setStatus("Loading more videos…");
  const params=new URLSearchParams({part:"snippet",type:"video",q:query,maxResults:"12",key});
  if(append&&nextPageToken)params.set("pageToken",nextPageToken);
  try{
    const response=await fetch(`${API}?${params}`);
    const data=await response.json();
    if(!response.ok)throw new Error(data.error?.message||"YouTube search failed.");
    nextPageToken=data.nextPageToken||"";
    const items=data.items||[];
    currentItems=append?currentItems.concat(items):items;
    render(items,append);
    setStatus(items.length?`${currentItems.length} videos`:"No videos found. Try another search.");
  }catch(err){setStatus(`${err.message} Check the YouTube API key or quota.`);}
}

function cardFromEvent(evt){
  const btn=evt.target.closest("button[data-action]");
  const card=evt.target.closest(".video-card");
  if(!card) return {};
  const id=card.dataset.id;
  const item=currentItems.find(x=>(x.id?.videoId||x.videoId)===id) || libraryItems.find(x=>x.id===id) || {id,title:card.querySelector("h3")?.textContent||""};
  return {btn,card,item,id,action:btn?.dataset.action||"play"};
}

function setJob(id, mode, patch){
  const card=$("results").querySelector(`.video-card[data-id="${CSS.escape(id)}"]`) || document.querySelector(`.library-item[data-id="${CSS.escape(id)}"]`);
  const scope=card?.closest(".video-card") || card;
  const job=scope?.querySelector(".job");
  if(!job) return;
  job.classList.remove("hidden");
  const label=job.querySelector(".job-mode");
  const percent=job.querySelector(".job-percent");
  const bar=job.querySelector(".progress span");
  const cancel=job.querySelector(".cancel-btn");
  const old=jobs.get(`${mode}:${id}`)||{};
  const next={...old,...patch};
  jobs.set(`${mode}:${id}`,next);
  label.textContent=patch.label || (mode==="download"?"Download":"Cache");
  const p=Math.max(0,Math.min(100,Math.round(next.percent||0)));
  percent.textContent=`${p}%${next.eta?` · ${next.eta}`:""}${next.speed?` · ${next.speed}`:""}`;
  bar.style.width=`${p}%`;
  cancel.dataset.taskId=next.taskId||"";
  if(["done","error","cancelled"].includes(next.state)){
    setTimeout(()=>job.classList.add("hidden"), next.state==="done"?1800:2600);
  }
}

async function startJob(mode,item){
  const id=item.id?.videoId || item.videoId || item.id;
  const title=item.snippet?.title || item.title || id;
  if(!Native){setStatus("Native downloader is unavailable in this preview. Build the iOS app.");return;}
  const existing=jobs.get(`${mode}:${id}`);
  if(existing && !["done","error","cancelled"].includes(existing.state)){setStatus("Already running.");return;}
  setJob(id,mode,{state:"starting",percent:0,label:mode==="download"?"Preparing download…":"Preparing cache…"});
  try{
    const res=await Native.start({id,title,url:watchUrl(id),mode,format:DEFAULT_FORMAT});
    setJob(id,mode,{taskId:res.taskId,state:"running",label:mode==="download"?"Downloading…":"Caching…"});
  }catch(err){
    setJob(id,mode,{state:"error",percent:0,label:String(err?.message||err)});
  }
}

async function cancelJob(taskId){
  if(!taskId || !Native) return;
  try{await Native.cancel({taskId});}catch{}
}

async function refreshLibrary(silent=false){
  if(!Native){$("libraryStatus").textContent="Native library is unavailable.";return;}
  if(!silent)$("libraryStatus").textContent="Loading library…";
  try{
    const res=await Native.library();
    libraryItems=(res.items||[]).sort((a,b)=>String(b.created).localeCompare(String(a.created)));
    writeJSON(LIBRARY_KEY,libraryItems);
    renderLibrary();
    if(!silent)$("libraryStatus").textContent=libraryItems.length?`${libraryItems.length} saved item${libraryItems.length===1?"":"s"}`:"Library is empty.";
  }catch(err){
    libraryItems=readJSON(LIBRARY_KEY,[]);
    renderLibrary();
    if(!silent)$("libraryStatus").textContent=String(err?.message||err);
  }
}

function renderLibrary(){
  const list=$("libraryList");
  if(!libraryItems.length){list.innerHTML="<p class=\"library-status\">Nothing cached or downloaded yet.</p>";return;}
  list.innerHTML=libraryItems.map(item=>{
    const bad=item.broken || item.size < 64*1024 || isBroken(item.id);
    const pos=positions()[item.id]?` · stopped at ${Math.round(positions()[item.id])}s`:"";
    return `<div class="library-item ${bad?"broken":""}" data-id="${escapeHtml(item.id)}">
      <div><h3>${escapeHtml(item.title||item.name||"Saved video")}</h3><p>${item.mode==="download"?"Download":"Cache"} · ${fmtBytes(item.size)}${pos}${bad?" · broken file removed from playback": ""}</p></div>
      <div class="library-actions">
        <button class="small-btn" type="button" data-library-action="play">Play</button>
        <button class="small-btn danger" type="button" data-library-action="delete">Delete</button>
      </div>
    </div>`;
  }).join("");
}

async function removeLibraryItem(id){
  if(!Native) return;
  try{
    await Native.remove({id});
    const p=positions(); delete p[id]; writeJSON(POSITIONS_KEY,p);
    await refreshLibrary(true);
    $("libraryStatus").textContent="Removed.";
  }catch(err){$("libraryStatus").textContent=String(err?.message||err);}
}

function wireNativeEvents(){
  if(!Native) return;
  Native.addListener("progress", evt=>{
    const id=evt.videoId; const mode=evt.mode;
    if(!id) return;
    const p=typeof evt.percent==="number"?evt.percent:undefined;
    if(evt.state==="done"){
      setJob(id,mode,{state:"done",percent:100,label:mode==="download"?"Saved":"Cached"});
      refreshLibrary(true);
    }else if(evt.state==="error"){
      setJob(id,mode,{state:"error",percent:0,label:evt.error||"Failed"});
      markBroken(id);
    }else if(evt.state==="cancelled"){
      setJob(id,mode,{state:"cancelled",percent:0,label:"Cancelled"});
    }else{
      setJob(id,mode,{state:"running",percent:p,label:evt.label || (mode==="download"?"Downloading…":"Caching…"),speed:evt.speed,eta:evt.eta});
    }
  });
  Native.addListener("completed", evt=>{ if(evt.state==="done") refreshLibrary(true); });
}

function renderBrokenFlags(){
  document.querySelectorAll(".video-card").forEach(card=>{const id=card.dataset.id; const h=card.querySelector("h3"); if(!h||!id)return; const has=h.querySelector(".badge"); if(isBroken(id)&&!has){h.insertAdjacentHTML("beforeend",'<span class="badge">Broken</span>');}});
  renderLibrary();
}

$("searchForm").addEventListener("submit",e=>{e.preventDefault();const q=$("query").value.trim();if(q)search(q);});
$("loadMore").addEventListener("click",()=>lastQuery&&search(lastQuery,true));
$("results").addEventListener("click",e=>{const {btn,item,id,action}=cardFromEvent(e);if(action==="cancel"){cancelJob(btn.dataset.taskId);return;}if(action==="play")showOnlinePlayer(item);if(action==="cache")startJob("cache",item);if(action==="download")startJob("download",item);});
$("results").addEventListener("keydown",e=>{if((e.key==="Enter"||e.key===" ")&&e.target.classList.contains("video-card")){e.preventDefault();showOnlinePlayer(currentItems.find(x=>(x.id?.videoId||x.videoId)===e.target.dataset.id));}});
$("libraryToggle").addEventListener("click",()=>{$("libraryScreen").classList.remove("hidden");refreshLibrary();});
$("libraryClose").addEventListener("click",()=>$("libraryScreen").classList.add("hidden"));
$("libraryList").addEventListener("click",async e=>{const btn=e.target.closest("button[data-library-action]");const row=e.target.closest(".library-item");if(!btn||!row)return;const item=libraryItems.find(x=>x.id===row.dataset.id);if(btn.dataset.libraryAction==="delete")return removeLibraryItem(row.dataset.id);if(item)showLocalPlayer(item);});

const localPlayer=$("localPlayer");
let saveTimer=0;
function persistLocalTime(){if(!localPlayer.dataset.id)return;savePosition(localPlayer.dataset.id,localPlayer.currentTime);}
localPlayer.addEventListener("loadedmetadata",()=>{const id=localPlayer.dataset.id;const p=positions()[id];if(p&&Math.abs(localPlayer.currentTime-p)>2)localPlayer.currentTime=p;});
localPlayer.addEventListener("timeupdate",()=>{const now=Date.now();if(now-saveTimer>4000){saveTimer=now;persistLocalTime();}});
localPlayer.addEventListener("pause",persistLocalTime);
localPlayer.addEventListener("seeked",persistLocalTime);
localPlayer.addEventListener("ended",()=>{persistLocalTime();if(localPlayer.dataset.id)savePosition(localPlayer.dataset.id,0);});
localPlayer.addEventListener("error",()=>{const id=localPlayer.dataset.id;if(id){markBroken(id);setStatus("That saved file cannot be played and was marked broken.");}persistLocalTime();});
const origShowLocal=showLocalPlayer;
showLocalPlayer=function(item){localPlayer.dataset.id=item.id;origShowLocal(item);};

document.addEventListener("gesturestart",e=>e.preventDefault());
document.addEventListener("dblclick",e=>{if(e.target.closest("input,textarea"))return;e.preventDefault();},{passive:false});
window.addEventListener("contextmenu",e=>{if(!e.target.closest("input,textarea"))e.preventDefault();});

wireNativeEvents();
refreshLibrary(true);
setStatus(Native?"Search, then use Cache for offline playback or Download for a file.":"Search works in preview; cache/download require the built iOS app.");
