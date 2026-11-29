const $ = (id) => document.getElementById(id);
const API = "https://www.googleapis.com/youtube/v3/search";
const KEY_STORE = "videofinder_api_key";
// Client-side API key supplied by the app owner. Restrict this key to your deployed site and YouTube Data API v3 in Google Cloud.
const FAV_STORE = "videofinder_favorites";
const HISTORY_STORE = "videofinder_history";
let nextPageToken = "";
let lastQuery = "";
let currentItems = [];
let view = "search";

function getKey(){ return localStorage.getItem(KEY_STORE) || "AIzaSyB7RZNvWiyDBlU_j9QvX9iBwHiUielMCNg"; }
function getFavorites(){ try{return JSON.parse(localStorage.getItem(FAV_STORE)||"[]")}catch{return []} }
function setFavorites(v){localStorage.setItem(FAV_STORE,JSON.stringify(v))}
function escapeHtml(s=""){return String(s).replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]))}
function durationText(iso){if(!iso)return "";const m=iso.match(/PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?/);if(!m)return "";const h=+(m[1]||0),mi=+(m[2]||0),s=+(m[3]||0);return h?`${h}:${String(mi).padStart(2,"0")}:${String(s).padStart(2,"0")}`:`${mi}:${String(s).padStart(2,"0")}`}
function compactDate(date){return new Date(date).toLocaleDateString(undefined,{year:"numeric",month:"short",day:"numeric"})}
function setStatus(msg){$("status").textContent=msg}
function showSettings(){ $("apiKey").value=getKey(); $("keyStatus").textContent=getKey()?"An API key is saved on this device.":"No API key saved yet."; $("settingsDialog").showModal(); }
function showPlayer(item){
  const id=item.id?.videoId || item.videoId; if(!id)return;
  $("player").src=`https://www.youtube-nocookie.com/embed/${encodeURIComponent(id)}?autoplay=1&rel=0`;
  $("playingTitle").textContent=item.snippet?.title || item.title || "";
  $("playingChannel").textContent=item.snippet?.channelTitle || item.channelTitle || "";
  $("openYoutube").href=`https://www.youtube.com/watch?v=${encodeURIComponent(id)}`;
  $("playerSection").classList.remove("hidden");
  $("playerSection").scrollIntoView({behavior:"smooth",block:"start"});
}
function cardMarkup(item){
  const id=item.id?.videoId || item.videoId;
  const sn=item.snippet||item;
  const fav=getFavorites().some(x=>x.videoId===id);
  const thumb=sn.thumbnails?.medium?.url||sn.thumbnails?.default?.url||"";
  const duration=item.contentDetails?.duration || "";
  return `<article class="video-card" data-id="${escapeHtml(id)}">
    <div class="thumb-wrap"><img loading="lazy" src="${escapeHtml(thumb)}" alt=""><span class="duration">${escapeHtml(durationText(duration))}</span></div>
    <div class="card-meta"><div class="channel-avatar">${escapeHtml((sn.channelTitle||"Y").slice(0,1).toUpperCase())}</div>
      <div class="card-copy"><h3>${escapeHtml(sn.title||"Untitled video")}</h3><p>${escapeHtml(sn.channelTitle||"YouTube creator")}</p>
      <p>${sn.publishedAt?escapeHtml(compactDate(sn.publishedAt)):""}${item.statistics?.viewCount?" · "+Number(item.statistics.viewCount).toLocaleString()+" views":""}</p>
      <div class="card-actions"><a href="https://www.youtube.com/watch?v=${encodeURIComponent(id)}" target="_blank" rel="noopener">Open on YouTube ↗</a><button class="save ${fav?"saved":""}" data-save="${escapeHtml(id)}" aria-label="Save video">${fav?"♥":"♡"}</button></div></div></div></article>`;
}
function render(items,append=false){
  if(!append)$("results").innerHTML="";
  $("results").insertAdjacentHTML("beforeend",items.map(cardMarkup).join(""));
  $("loadMore").classList.toggle("hidden",!nextPageToken || view!=="search");
}
async function search(query,append=false){
  const key=getKey();
  if(!key){showSettings();setStatus("Add your YouTube API key in Settings to start searching.");return;}
  if(!append){lastQuery=query;nextPageToken="";currentItems=[];view="search";$("resultsTitle").textContent=`Results for “${query}”`;$("resultEyebrow").textContent="YOUTUBE SEARCH";setStatus("Searching YouTube…");}
  const params=new URLSearchParams({part:"snippet",type:"video",q:query,maxResults:"12",order:$("sort").value,videoDuration:$("duration").value,key});
  if(append&&nextPageToken)params.set("pageToken",nextPageToken);
  try{
    const response=await fetch(`${API}?${params}`);
    const data=await response.json();
    if(!response.ok)throw new Error(data.error?.message||"YouTube search failed.");
    nextPageToken=data.nextPageToken||"";
    const items=data.items||[];
    currentItems=append?currentItems.concat(items):items;
    render(items,append);
    setStatus(items.length?`${currentItems.length} video results. Select a video to watch.`:"No videos found. Try a different search.");
    if(!append){const h=JSON.parse(localStorage.getItem(HISTORY_STORE)||"[]");localStorage.setItem(HISTORY_STORE,JSON.stringify([query,...h.filter(x=>x!==query)].slice(0,8)));}
  }catch(err){setStatus(err.message+" Check your API key and YouTube Data API quota.");}
}
async function enrichDurations(items){
  // Search results don't include duration; request details in a separate API call.
  const ids=items.map(x=>x.id?.videoId).filter(Boolean);
  if(!ids.length)return;
  try{
    const p=new URLSearchParams({part:"contentDetails,statistics",id:ids.join(","),key:getKey()});
    const r=await fetch(`https://www.googleapis.com/youtube/v3/videos?${p}`);const d=await r.json();
    if(r.ok){const map=new Map((d.items||[]).map(x=>[x.id,x]));currentItems=currentItems.map(x=>({...x,...(map.get(x.id?.videoId)||{})}));render(currentItems);}
  }catch{}
}
$("searchForm").addEventListener("submit",e=>{e.preventDefault();const q=$("query").value.trim();if(q)search(q).then(()=>enrichDurations(currentItems));});
$("loadMore").addEventListener("click",()=>search(lastQuery,true).then(()=>enrichDurations(currentItems)));
$("results").addEventListener("click",e=>{
  const save=e.target.closest("[data-save]");
  if(save){e.stopPropagation();const id=save.dataset.save;const existing=getFavorites();const found=existing.find(x=>x.videoId===id);
    if(found)setFavorites(existing.filter(x=>x.videoId!==id));
    else{const item=currentItems.find(x=>x.id?.videoId===id);if(item){const sn=item.snippet;setFavorites([{videoId:id,title:sn.title,channelTitle:sn.channelTitle,thumbnail:sn.thumbnails?.medium?.url||sn.thumbnails?.default?.url||""},...existing]);}}
    if(view==="favorites")renderFavorites();else render(currentItems);return;}
  const card=e.target.closest("[data-id]");if(card){const item=currentItems.find(x=>x.id?.videoId===card.dataset.id)||getFavorites().find(x=>x.videoId===card.dataset.id);if(item)showPlayer(item);}
});
function renderFavorites(){view="favorites";nextPageToken="";$("resultEyebrow").textContent="YOUR LIBRARY";$("resultsTitle").textContent="Saved videos";$("loadMore").classList.add("hidden");const fav=getFavorites();currentItems=fav.map(x=>({videoId:x.videoId,title:x.title,channelTitle:x.channelTitle,snippet:{title:x.title,channelTitle:x.channelTitle,thumbnails:{medium:{url:x.thumbnail}}}}));$("results").innerHTML=fav.map(cardMarkup).join("");setStatus(fav.length?"Your saved videos are stored on this device.":"No saved videos yet. Search YouTube and tap ♡ to save one.");}
$("favoritesTab").addEventListener("click",renderFavorites);
$("settingsBtn").addEventListener("click",showSettings);
$("saveKey").addEventListener("click",()=>{const key=$("apiKey").value.trim();if(!key){$("keyStatus").textContent="Paste an API key first.";return;}localStorage.setItem(KEY_STORE,key);$("keyStatus").textContent="API key saved on this device.";});
$("clearKey").addEventListener("click",()=>{localStorage.removeItem(KEY_STORE);$("apiKey").value="";$("keyStatus").textContent="API key cleared.";});
document.querySelectorAll("[data-query]").forEach(b=>b.addEventListener("click",()=>{$("query").value=b.dataset.query;search(b.dataset.query).then(()=>enrichDurations(currentItems));}));
$("sort").addEventListener("change",()=>{if(lastQuery)search(lastQuery).then(()=>enrichDurations(currentItems));});
$("duration").addEventListener("change",()=>{if(lastQuery)search(lastQuery).then(()=>enrichDurations(currentItems));});
// Native Capacitor build: web assets are bundled locally; service worker is not needed.
if(!getKey())setStatus("Add a YouTube Data API key in Settings, then search for any topic.");
