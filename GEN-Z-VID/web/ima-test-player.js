// Google IMA client-side TEST ads only. No database, auth or revenue reporting writes.
export const IMA_SDK='https://imasdk.googleapis.com/js/sdkloader/ima3.js';
const TAG='https://pubads.g.doubleclick.net/gampad/ads?iu=/21775744923/external/single_preroll_skippable&sz=640x480&ciu_szs=300x250%2C728x90&gdfp_req=1&output=vast&unviewed_position_start=1&env=vp&correlator=';
let sdkPromise;
export function loadIma(win=window,doc=document){
 if(win.google?.ima)return Promise.resolve(win.google.ima);
 if(!sdkPromise)sdkPromise=new Promise((resolve,reject)=>{const script=doc.createElement('script');script.src=IMA_SDK;script.async=true;let timer;const done=err=>{clearTimeout(timer);script.onload=script.onerror=null;if(err){script.remove();reject(err)}else if(win.google?.ima)resolve(win.google.ima);else reject(Error('IMA unavailable'))};script.onload=()=>done();script.onerror=()=>done(Error('IMA blocked'));timer=setTimeout(()=>done(Error('IMA load timeout')),8000);doc.head.append(script)}).catch(e=>{sdkPromise=null;throw e});
 return sdkPromise;
}
export function imaEligible(v,config,{status=false}={}){
 if(!config?.enabled||status||v?.kind!=='video'||v.source_id)return false;
 let u;try{u=new URL(v.media_url)}catch{return false}
 if(u.protocol!=='https:')return false;
 const youtube=Boolean(v.youtube_id||v.imported_youtube||/(^|\.)(youtube\.com|youtube-nocookie\.com|youtu\.be)$/.test(u.hostname));
 if(youtube)return config.youtubePauseTestAds===true;
 if(v.media_type!=='video')return false;
 if(config.allDirectVideosRightsConfirmed===true)return true;
 const grant=config.approvedContent?.[v.id];return Boolean(grant&&['owned','licensed'].includes(grant.rights)&&grant.mediaUrl===v.media_url);
}
export function attachImaTestAds({video,container,loadSdk=loadIma,onState=()=>{},initialPosition=null,external=null,attemptedBreaks=[]}){
 if(!video||video.tagName!=='VIDEO')return null;
 const doc=container.ownerDocument,win=doc.defaultView;let ima,display,loader,manager,dead=false,active=false,initialized=false,requestTimer,breakTimer,sequence=0;
 const position=()=>external?external.position():video.currentTime,duration=()=>external?external.duration():video.duration,pause=()=>external?external.pause():video.pause(),rect=()=>external?container.getBoundingClientRect():video.getBoundingClientRect();
 const playback=external?{get currentTime(){return position()}}:video;
 const attempted=new Set(attemptedBreaks.filter(x=>['pre','mid','post'].includes(x))),listeners=[];let saved=0,resumePlaying=false,phase='',controls=video.controls,source=video.currentSrc||video.src;
 const slot=doc.createElement('div');slot.className='ima-ad-slot';slot.hidden=true;slot.setAttribute('aria-label','Test advertisement');
 const gate=doc.createElement('button');gate.type='button';gate.className='ima-start-gate';gate.textContent='Preparing video…';gate.disabled=true;
 const label=doc.createElement('span');label.className='ima-ad-label';label.textContent='Test advertisement';label.hidden=true;container.append(slot,gate,label);
 const emit=state=>{if(dead)return;container.dataset.imaState=state;onState({state,phase,position:saved})};
 const listen=(el,type,fn)=>{el.addEventListener(type,fn);listeners.push(()=>el.removeEventListener(type,fn))};
 const play=()=>{if(dead)return;const p=external?external.play():video.play();p?.catch(()=>{if(dead)return;gate.textContent='▶ Continue video';gate.disabled=false;gate.hidden=false;gate.onclick=()=>{gate.hidden=true;play()}})};
 const restore=()=>{
  if(!active||dead)return;active=false;clearTimeout(requestTimer);clearTimeout(breakTimer);slot.hidden=true;label.hidden=true;video.controls=controls;delete video.dataset.imaAdActive;
  const old=manager;manager=null;try{old?.destroy()}catch{}
  const ready=()=>{if(dead)return;try{const time=Math.min(saved,Number.isFinite(duration())?duration():saved);if(external){if(phase!=='post')external.seek(time)}else video.currentTime=time}catch{}emit('content');if(resumePlaying)play()};
  if(!external&&(video.currentSrc||video.src)!==source){video.src=source;video.load();video.addEventListener('loadedmetadata',ready,{once:true});listeners.push(()=>video.removeEventListener('loadedmetadata',ready))}else ready();
 };
 const fail=event=>{if(dead||!active)return;const ctx=event?.getUserRequestContext?.();if(ctx&&ctx.sequence!==sequence)return;emit('ad-error');restore()};
 const request=which=>{
  if(dead||active||attempted.has(which)||!ima||!initialized)return;if(external&&!external.ready()){gate.hidden=false;gate.textContent='Player loading… Tap to retry';return;}
  attempted.add(which);phase=which;sequence++;saved=which==='post'?duration():which==='pre'&&Number.isFinite(initialPosition)?Math.max(position(),initialPosition):position();resumePlaying=which!=='post';active=true;video.dataset.imaAdActive='true';video.controls=false;pause();if(doc.fullscreenElement&&(external||doc.fullscreenElement===video))doc.exitFullscreen?.().catch(()=>{});if(video.webkitDisplayingFullscreen)video.webkitExitFullscreen?.();gate.hidden=true;label.hidden=false;slot.hidden=false;emit('requesting');
  const req=new ima.AdsRequest();req.adTagUrl=TAG+Date.now()+Math.floor(Math.random()*100000);const size=rect();req.linearAdSlotWidth=Math.max(1,size.width||640);req.linearAdSlotHeight=Math.max(1,size.height||360);req.nonLinearAdSlotWidth=req.linearAdSlotWidth;req.nonLinearAdSlotHeight=150;req.setAdWillAutoPlay?.(which!=='pre');req.setAdWillPlayMuted?.(video.muted);req.vastLoadTimeout=8000;
  requestTimer=setTimeout(fail,10000);try{loader.requestAds(req,{sequence})}catch{fail()}
 };
 const resize=()=>{if(active&&manager){const r=rect();manager.resize(Math.max(1,r.width),Math.max(1,r.height),ima.ViewMode.NORMAL)}};
 // Block content playback only while the ad is active. IMA's own ad media is separate.
 listen(video,'play',()=>{if(!initialized&&!dead)video.pause()});
 listen(video,'timeupdate',()=>{if(!active&&initialized&&!video.paused&&!video.seeking&&Number.isFinite(video.duration)&&video.duration>0&&video.currentTime>=video.duration/2&&video.currentTime<video.duration-.25)request('mid')});
 listen(video,'ended',()=>{if(active||!initialized||dead)return;loader.contentComplete();request('post')});
 if(external){const tick=setInterval(()=>{if(dead)return;if(!initialized||active){external.pause();return}if(!external.ready())return;if(external.ended()){if(!attempted.has('post')){loader?.contentComplete();request('post')}return}const time=position(),length=duration();if(!external.paused()&&Number.isFinite(length)&&length>0&&time>=length/2&&time<length-.25)request('mid')},200);listeners.push(()=>clearInterval(tick))}
 listen(win,'resize',resize);listen(doc,'fullscreenchange',resize);if(win.ResizeObserver){const observer=new win.ResizeObserver(resize);observer.observe(container);listeners.push(()=>observer.disconnect())}
 pause();video.controls=false;emit('loading-sdk');
 loadSdk().then(api=>{
  if(dead)return;ima=api;
  try{
   display=new ima.AdDisplayContainer(slot,external?undefined:video);loader=new ima.AdsLoader(display);
   loader.addEventListener(ima.AdErrorEvent.Type.AD_ERROR,fail);
   loader.addEventListener(ima.AdsManagerLoadedEvent.Type.ADS_MANAGER_LOADED,event=>{
    if(dead||!active||event.getUserRequestContext()?.sequence!==sequence){event.getAdsManager(playback).destroy();return}
    clearTimeout(requestTimer);const settings=new ima.AdsRenderingSettings();settings.restoreCustomPlaybackStateOnAdBreakComplete=!external;
    try{manager=event.getAdsManager(playback,settings);const T=ima.AdEvent.Type;
     manager.addEventListener(ima.AdErrorEvent.Type.AD_ERROR,fail);
     manager.addEventListener(T.CONTENT_PAUSE_REQUESTED,()=>{if(!active)return;pause();emit('ad-playing')});
     manager.addEventListener(T.CONTENT_RESUME_REQUESTED,restore);
     manager.addEventListener(T.SKIPPED,()=>{emit('ad-skipped');restore()});
     manager.addEventListener(T.ALL_ADS_COMPLETED,restore);
     // Finite safety bound: a failed creative must never hold the content indefinitely.
     breakTimer=setTimeout(fail,90000);const r=rect();manager.init(r.width||640,r.height||360,ima.ViewMode.NORMAL);manager.start();
    }catch{fail()}
   });
   gate.disabled=false;gate.textContent='▶ Play video';gate.onclick=()=>{if(dead)return;if(external&&!external.ready()){gate.textContent='Player loading… Tap to retry';return}try{display.initialize();initialized=true;source=video.currentSrc||video.src;if(attempted.has('pre')){gate.hidden=true;video.controls=controls;emit('content');play()}else request('pre')}catch{initialized=true;gate.hidden=true;video.controls=controls;play()}};emit('ready');
  }catch{initialized=true;gate.hidden=true;video.controls=controls;emit('sdk-unavailable')}
 }).catch(()=>{if(dead)return;initialized=true;gate.hidden=true;video.controls=controls;emit('sdk-unavailable')});
 return {get attemptedBreaks(){return [...attempted]},get active(){return active},get phase(){return phase},destroy(){if(dead)return;dead=true;active=false;clearTimeout(requestTimer);clearTimeout(breakTimer);listeners.forEach(fn=>fn());manager?.destroy();loader?.destroy?.();display?.destroy();slot.remove();gate.remove();label.remove();video.controls=controls;delete video.dataset.imaAdActive;delete container.dataset.imaState}};
}
