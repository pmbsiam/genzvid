// Pure HTTP routing for the existing static app. No auth/session/API proxying.
export function createAppWorker(assets, {release, csp, reportOnly}) {
 const decoded=new Map();
 const bytes=path=>{if(!decoded.has(path))decoded.set(path,Uint8Array.from(atob(assets[path].body),c=>c.charCodeAt(0)));return decoded.get(path);};
 const appRoute=p=>['/create','/notifications','/settings/notifications','/workspace','/preferences','/saved-messages','/following','/shorts','/community','/collections','/status','/subscriptions','/live','/events','/support','/connections','/','/you','/library','/settings','/search','/inbox','/admin','/studio'].includes(p)||/^\/(?:events|watch|v|channel|collection|shorts|status)\/[^/]+\/?$/.test(p)||/^\/@[^/]+\/?$/.test(p)||/^\/(?:studio|admin)\/[a-z-]+\/?$/.test(p);
 return {async fetch(request){
  const url=new URL(request.url),path=url.pathname;
  if(['GET','HEAD'].includes(request.method)&&url.searchParams.has('lang')){url.searchParams.delete('lang');return new Response(null,{status:308,headers:{Location:url.pathname+url.search,'Cache-Control':'no-store'}})}
  const headers=new Headers({'X-Content-Type-Options':'nosniff','Referrer-Policy':'strict-origin-when-cross-origin','Content-Security-Policy':csp});
  if(path==='/csp-report'&&request.method==='POST'){
   const reader=request.body?.getReader();let body='',length=0;const decoder=new TextDecoder();if(reader)while(true){const part=await reader.read();if(part.done)break;length+=part.value.byteLength;if(length>4096){await reader.cancel();return new Response(null,{status:413,headers});}body+=decoder.decode(part.value,{stream:true});}
   try{const data=JSON.parse(body),item=data['csp-report']||(Array.isArray(data)?data[0]?.body:null);if(!item)return new Response(null,{status:400,headers});const directive=String(item['effective-directive']||item.effectiveDirective||'');if(!/^[a-z-]{1,50}$/.test(directive))return new Response(null,{status:400,headers});let blocked='other';const target=String(item['blocked-uri']||item.blockedURL||'');try{const u=new URL(target);if(u.protocol==='https:')blocked=u.origin;}catch{if(['inline','eval','data','blob'].includes(target))blocked=target;}console.info('GENZVID_CSP',JSON.stringify({directive,blocked}));return new Response(null,{status:204,headers});}catch{return new Response(null,{status:400,headers});}
  }
  if(reportOnly)headers.set('Content-Security-Policy-Report-Only',reportOnly);
  if(!['GET','HEAD'].includes(request.method)){headers.set('Allow','GET, HEAD');return new Response('Method not allowed',{status:405,headers});}
  let asset=path;
  if(path==='/responsive-preview')asset='/responsive-preview.html';
  else if(path==='/how-to-use'||path==='/how-to-use/')asset='/how-to-use.html';
  else if(/^\/settings\/(calling|live|uploads|recharge)\/?$/.test(path))asset='/index.html';
  else if(path==='/auth/callback'||path==='/auth/callback/')asset='/auth-callback.html';
  else if(/^\/embed\/[A-Za-z0-9_@.-]{1,210}\/?$/.test(path))asset='/embed.html';
  else if(path==='/privacy-policy'||path==='/privacy-policy/')asset='/privacy-policy.html';
  else if(/^\/(terms-of-service|community-guidelines|copyright-policy|about|features)\/?$/.test(path))asset='/'+path.split('/')[1]+'.html';
  else if(appRoute(path))asset='/index.html';
  const data=assets[asset];
  if(!data){headers.set('Content-Type','text/plain; charset=utf-8');return new Response(request.method==='HEAD'?null:'Not found',{status:404,headers});}
  if(asset==='/embed.html')headers.set('Content-Security-Policy',csp.replace(/frame-ancestors [^;]+/,"frame-ancestors *"));
  headers.set('Content-Type',data.type);
  const navigation=data.type.startsWith('text/html');
  headers.set('Cache-Control',navigation?'no-store':asset==='/sw.js'||asset==='/manifest.json'||asset==='/build-info.json'?'no-cache':url.searchParams.get('v')===release||/^\/app\.[a-f0-9]+\.css$/.test(asset)?'public, max-age=31536000, immutable':'public, max-age=3600');
  if(asset==='/sw.js')headers.set('Service-Worker-Allowed','/');
  return new Response(request.method==='HEAD'?null:bytes(asset),{status:200,headers});
 }};
}
