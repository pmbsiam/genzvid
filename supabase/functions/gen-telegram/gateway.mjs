import {statusFeed} from './status-feed.mjs';
import {migrationRoute} from './migration.mjs';
// Bot credentials stay server-side. Public/unlisted media only; private chat uses its existing protected backend.
const MAX=19*1024*1024, enc=new TextEncoder();
const fail=(status)=>Object.assign(new Error('Request failed'),{status});
async function telegram(env,method,body){
 let r;try{r=await fetch('https://api.telegram.org/bot'+env.TELEGRAM_BOT_TOKEN+'/'+method,{method:'POST',...(body instanceof FormData?{body}:{headers:{'Content-Type':'application/json'},body:JSON.stringify(body)})})}catch{throw fail(503)}
 const d=await r.json();if(!r.ok||!d.ok)throw fail(r.status===429?429:502);return d.result;
}
async function sign(data,env){const key=await crypto.subtle.importKey('raw',enc.encode(env.TELEGRAM_BOT_TOKEN),{name:'HMAC',hash:'SHA-256'},false,['sign']);return [...new Uint8Array(await crypto.subtle.sign('HMAC',key,enc.encode('genzvid-public-asset-v1:'+data)))].map(x=>x.toString(16).padStart(2,'0')).join('')}
async function recordTelegramAsset(env,uid,channel,messageId,fileId,source){
 const key=env.SUPABASE_SERVICE_ROLE_KEY;if(!key)throw fail(503);
 const r=await fetch(env.SUPABASE_URL+'/rest/v1/rpc/genzvid_record_telegram_asset',{method:'POST',headers:{apikey:key,Authorization:'Bearer '+key,'Content-Type':'application/json'},body:JSON.stringify({p_owner_uid:uid,p_channel_id:channel,p_message_id:messageId,p_file_id:fileId,p_source:source})});
 if(!r.ok)throw fail(503);return true;
}
async function assertTelegramAssetActive(env,fileId){
 const key=env.SUPABASE_ANON_KEY;
 const r=await fetch(env.SUPABASE_URL+'/rest/v1/rpc/genzvid_telegram_asset_active',{method:'POST',headers:{apikey:key,Authorization:'Bearer '+key,'Content-Type':'application/json'},body:JSON.stringify({p_file_id:fileId})});
 if(!r.ok)throw fail(503);if(await r.json()!==true)throw fail(410);
}
async function ticket(asset,env){const data=btoa(String.fromCharCode(...enc.encode(JSON.stringify(asset))));return data+'.'+await sign(data,env)}
async function unpack(raw,env){const [data,sig,...extra]=String(raw||'').split('.');if(extra.length||!data||!sig||raw.length>5000)throw fail(403);const expected=await sign(data,env);if(sig.length!==expected.length)throw fail(403);let diff=0;for(let i=0;i<sig.length;i++)diff|=sig.charCodeAt(i)^expected.charCodeAt(i);if(diff)throw fail(403);try{return JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(data),c=>c.charCodeAt(0))))}catch{throw fail(403)}}
async function read(env,path,bearer){const r=await fetch(env.SUPABASE_URL+'/rest/v1/rpc/gen_get',{method:'POST',headers:{apikey:env.SUPABASE_ANON_KEY,Authorization:bearer,'Content-Type':'application/json'},body:JSON.stringify({document_path:path})});if(!r.ok)throw fail(r.status>=500?503:403);const d=await r.json();if(!d?.data)throw fail(403);return d.data}
async function owner(request,env,channel){if(!/^[A-Za-z0-9_-]{1,100}$/.test(channel||''))throw fail(400);const bearer=request.headers.get('Authorization')||'';if(!/^Bearer [\w.-]+$/.test(bearer))throw fail(401);const r=await fetch(env.SUPABASE_URL+'/auth/v1/user',{headers:{apikey:env.SUPABASE_ANON_KEY,Authorization:bearer}});if(!r.ok)throw fail(r.status>=500?503:401);const u=await r.json();if(!u.id||u.banned_until&&Date.parse(u.banned_until)>Date.now())throw fail(401);const c=await read(env,'channels/'+channel,bearer);if(c.owner_uid!==u.id)throw fail(403);return {uid:u.id,bearer}}
async function bounded(request,max){const reader=request.body?.getReader();if(!reader)throw fail(400);const chunks=[];let size=0;for(;;){const part=await reader.read();if(part.done)break;size+=part.value.byteLength;if(size>max){await reader.cancel();throw fail(413)}chunks.push(part.value)}return new Blob(chunks)}
export default {async fetch(request,env){const u=new URL(request.url),origin=request.headers.get('Origin')||'',allowed=String(env.ALLOWED_ORIGINS||'').split(','),cors={'Vary':'Origin','Cache-Control':'no-store','X-Content-Type-Options':'nosniff',...(allowed.includes(origin)?{'Access-Control-Allow-Origin':origin}:{})};const reply=(data,status=200)=>Response.json(data,{status,headers:cors});
 try{
 if(request.method==='OPTIONS'){if(!allowed.includes(origin))throw fail(403);return new Response(null,{status:204,headers:{...cors,'Access-Control-Allow-Methods':'GET,HEAD,POST,OPTIONS','Access-Control-Allow-Headers':'Authorization,Content-Type,Range'}})}
 if(!env.TELEGRAM_BOT_TOKEN||env.TELEGRAM_CHANNEL_ID!=='-1004435555251')return reply({ready:false,tokenConfigured:Boolean(env.TELEGRAM_BOT_TOKEN),channelConfigured:Boolean(env.TELEGRAM_CHANNEL_ID),channelMatches:env.TELEGRAM_CHANNEL_ID==='-1004435555251',error:'Telegram secrets are missing or channel ID does not match'},503);
 if(u.pathname==='/status/feed'&&request.method==='GET'){if(!allowed.includes(origin))throw fail(403);return statusFeed(request,env)}
 if(u.pathname==='/health'&&request.method==='GET'){const me=await telegram(env,'getMe',{}),member=await telegram(env,'getChatMember',{chat_id:env.TELEGRAM_CHANNEL_ID,user_id:me.id});const ready=member.status==='creator'||member.status==='administrator'&&member.can_post_messages===true;const deletionReady=member.status==='creator'||member.status==='administrator'&&member.can_delete_messages===true;return reply({ready,deletionReady,maxUploadBytes:MAX,storage:'telegram',mode:'cloud-api',supportsTranscoding:false},ready?200:503)}
 if(u.pathname==='/asset'&&['GET','HEAD'].includes(request.method)){
 const a=await unpack(u.searchParams.get('ticket'),env);if(!a.file_id||!['image','video','audio'].includes(a.kind))throw fail(403);await assertTelegramAssetActive(env,a.file_id);
 const f=await telegram(env,'getFile',{file_id:a.file_id});if(!/^[A-Za-z0-9_./-]+$/.test(f.file_path||'')||f.file_path.includes('..'))throw fail(502);
 const range=request.headers.get('Range');if(range&&!/^bytes=\d*-\d*$/.test(range))throw fail(400);
 const r=await fetch('https://api.telegram.org/file/bot'+env.TELEGRAM_BOT_TOKEN+'/'+f.file_path,{method:request.method,headers:range?{Range:range}:{}});if(!r.ok)throw fail(502);const headers=new Headers({...cors,'Content-Type':a.mime,'Content-Disposition':(u.searchParams.get('download')==='1'?'attachment':'inline')+'; filename="'+a.name.replace(/[^A-Za-z0-9_.-]/g,'_')+'"','Content-Security-Policy':"default-src 'none'"});for(const key of ['Content-Length','Content-Range','Accept-Ranges'])if(r.headers.has(key))headers.set(key,r.headers.get(key));return new Response(r.body,{status:r.status,headers});
 }
 if(request.method!=='POST'||!allowed.includes(origin))throw fail(403);
 if(u.pathname==='/archive-batch'||u.pathname.startsWith('/metadata/'))return migrationRoute(request,env,{telegram,ticket,unpack});
 if(u.pathname==='/upload'){
 const channel=u.searchParams.get('channel');const {uid}=await owner(request,env,channel);
 const raw=await bounded(request,MAX+65536),form=await new Response(raw,{headers:{'Content-Type':request.headers.get('Content-Type')||''}}).formData(),file=form.get('file');
 if(!(file instanceof Blob)||!file.size||file.size>MAX)throw fail(413);const mime=String(file.type).toLowerCase();const kinds={'image/jpeg':'image','image/png':'image','image/webp':'image','image/gif':'image','video/mp4':'video','video/webm':'video','video/quicktime':'video','audio/mpeg':'audio','audio/mp4':'audio','audio/ogg':'audio','audio/wav':'audio','audio/webm':'audio'};const kind=kinds[mime];if(!kind)throw fail(415);
 const out=new FormData();out.set('chat_id',env.TELEGRAM_CHANNEL_ID);out.set('document',file,String(file.name||'upload').slice(0,120));out.set('disable_content_type_detection','true');out.set('caption','GEN Z VID · '+kind+' · '+channel);const sent=await telegram(env,'sendDocument',out);if(!sent.document?.file_id)throw fail(502);try{await recordTelegramAsset(env,uid,channel,sent.message_id,sent.document.file_id,'single_upload')}catch(error){try{await telegram(env,'deleteMessage',{chat_id:env.TELEGRAM_CHANNEL_ID,message_id:sent.message_id})}catch{}throw error}
 const a={file_id:sent.document.file_id,kind,mime,bytes:file.size,name:String(file.name||'upload').slice(0,120)},token=await ticket(a,env);u.pathname='/functions/v1/gen-telegram/asset';u.search='';u.searchParams.set('ticket',token);return reply({url:u.href,kind,bytes:file.size,messageId:sent.message_id,quality:'original'});
 }
 if(u.pathname==='/archive-content'){
 const raw=await bounded(request,4096),data=JSON.parse(await raw.text());if(!/^[\w-]{1,100}$/.test(data.contentId||''))throw fail(400);const {uid,bearer}=await owner(request,env,data.channelId),content=await read(env,'content/'+data.contentId,bearer);if(content.owner_uid!==uid||content.channel_id!==data.channelId)throw fail(403);
 // Read the committed record; never trust client-supplied metadata or forward private account/session fields.
 const keys=['title','description','tags','thumbnail','media_url','media_type','visibility','kind','category','created','publish_at','expires','channel_id','channel_name','poll','poll_closed','media_gallery','duration'];const record={schema:'genzvid-content-v1',id:data.contentId,...Object.fromEntries(keys.filter(k=>k in content).map(k=>[k,content[k]]))};const out=new FormData();out.set('chat_id',env.TELEGRAM_CHANNEL_ID);out.set('document',new Blob([JSON.stringify(record,null,2)],{type:'application/json'}),data.contentId+'.json');out.set('caption','GEN Z VID metadata · '+data.contentId);const sent=await telegram(env,'sendDocument',out);if(sent.document?.file_id)await recordTelegramAsset(env,uid,data.channelId,sent.message_id,sent.document.file_id,'content_archive');return reply({archived:true,messageId:sent.message_id});
 }
 return reply({error:'Not found'},404);
 }catch(e){const status=[400,401,403,410,413,415,429,502,503].includes(e.status)?e.status:503;return reply({error:({400:'Invalid request',401:'Sign in again',403:'Permission denied',410:'Media asset has been removed',413:'Current upload limit is 19 MiB',415:'Unsupported file type',429:'Telegram is busy. Try later',502:'Telegram request failed',503:'Media service temporarily unavailable'})[status]},status)}
}};
