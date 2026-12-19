// One measured surface for the full frame; no source replacement or playback changes.
export function playerFrame({width,viewportHeight,headerHeight=60,ratio=16/9,handleHeight=30,theater=false}){
 if(!Number.isFinite(width)||width<=0)return null;
 ratio=Number.isFinite(ratio)&&ratio>0?Math.max(.2,Math.min(5,ratio)):16/9;
 const available=Math.max(120,viewportHeight-headerHeight-(theater?24:120)-handleHeight);
 const mediaHeight=Math.round(Math.min(width/ratio,available));
 return {mediaHeight,handleHeight,height:mediaHeight+handleHeight};
}
export function installPlayerLayout(root,media,{win=root.ownerDocument.defaultView}={}){
 if(!root.querySelector('video,iframe'))return()=>{};
 const doc=root.ownerDocument;let disposed=false;
 const refresh=()=>{if(disposed||!root.matches('main.watch-page > .watch-player'))return;
 const width=root.getBoundingClientRect().width;if(!width)return;
 const ratio=media?.videoWidth>0&&media.videoHeight>0?media.videoWidth/media.videoHeight:16/9;
 const header=doc.querySelector('body > header'),drag=root.querySelector('#adv-player-drag');
 const handleHeight=drag&&!root.classList.contains('media-clear')?(drag.getBoundingClientRect().height||30):0;
 const dimensions=playerFrame({width,ratio,viewportHeight:win.visualViewport?.height||win.innerHeight,headerHeight:header?.getBoundingClientRect().height||60,handleHeight,theater:root.classList.contains('media-theater')});
 if(!dimensions)return;if(!root.classList.contains('measured-player'))root.classList.add('measured-player');root.style.setProperty('--player-media-height',dimensions.mediaHeight+'px');root.style.setProperty('--player-handle-height',dimensions.handleHeight+'px');
 };
 const observer=win.ResizeObserver?new win.ResizeObserver(refresh):null;observer?.observe(root);
 const mutation=win.MutationObserver?new win.MutationObserver(refresh):null;mutation?.observe(root,{attributes:true,attributeFilter:['class'],childList:true});
 win.addEventListener('resize',refresh);win.visualViewport?.addEventListener('resize',refresh);media?.addEventListener('loadedmetadata',refresh);refresh();
 return()=>{disposed=true;observer?.disconnect();mutation?.disconnect();win.removeEventListener('resize',refresh);win.visualViewport?.removeEventListener('resize',refresh);media?.removeEventListener('loadedmetadata',refresh);root.classList.remove('measured-player');root.style.removeProperty('--player-media-height');root.style.removeProperty('--player-handle-height')};
}
