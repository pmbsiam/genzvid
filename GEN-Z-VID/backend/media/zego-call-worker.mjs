import {lookupIdentity,readDoc,asFirestore,consumeQuota} from './auth-bridge.mjs';
// ZEN_CALLS_WORKER_V1. ServerSecret is a Cloudflare secret, never a browser variable.
export async function generateToken04(appId,userId,secret,seconds,payload){
 const keyBytes=new TextEncoder().encode(secret);if(keyBytes.length!==32)throw Error('Invalid server configuration');
 const now=Math.floor(Date.now()/1000),expire=now+seconds,iv=crypto.getRandomValues(new Uint8Array(16)),nonce=crypto.getRandomValues(new Uint32Array(1))[0]&0x7fffffff;
 const body={app_id:Number(appId),user_id:userId,nonce,ctime:now,expire,payload:JSON.stringify(payload)};
 const key=await crypto.subtle.importKey('raw',keyBytes,{name:'AES-CBC'},false,['encrypt']);const encrypted=new Uint8Array(await crypto.subtle.encrypt({name:'AES-CBC',iv},key,new TextEncoder().encode(JSON.stringify(body))));
 const bytes=new Uint8Array(28+encrypted.length),view=new DataView(bytes.buffer);view.setBigUint64(0,BigInt(expire));view.setUint16(8,16);bytes.set(iv,10);view.setUint16(26,encrypted.length);bytes.set(encrypted,28);return '04'+btoa(String.fromCharCode(...bytes));
}
function field(d,name){const f=d.fields?.[name];return f?.stringValue??f?.timestampValue??f?.integerValue??null}
export default {async fetch(request,env){
 const origin=request.headers.get('Origin')||'',allowed=String(env.ALLOWED_ORIGINS||'').split(',').map(x=>x.trim()).filter(Boolean),cors={'Access-Control-Allow-Origin':origin,'Vary':'Origin','Cache-Control':'no-store','Content-Type':'application/json','X-Content-Type-Options':'nosniff'};
 const reply=(data,status=200)=>new Response(JSON.stringify(data),{status,headers:cors});
 if(!allowed.includes(origin))return new Response('Forbidden',{status:403});
 if(request.method==='OPTIONS')return new Response(null,{status:204,headers:{...cors,'Access-Control-Allow-Methods':'POST,GET,OPTIONS','Access-Control-Allow-Headers':'Authorization,Content-Type','Access-Control-Max-Age':'600'}});
 if(new URL(request.url).pathname==='/health'&&request.method==='GET')return reply({ready:Boolean(env.ZEGO_SERVER_SECRET&&env.ZEGO_APP_ID&&env.ZEGO_PRIVILEGES_READY==='true'),service:'GEN Z VID calls'});
 if(request.method!=='POST'||new URL(request.url).pathname!=='/token')return reply({error:'Not found'},404);
 if(!env.ZEGO_SERVER_SECRET||env.ZEGO_PRIVILEGES_READY!=='true')return reply({error:'Calling backend is not configured. Enable ZEGO room/stream privilege checks and finish setup.'},503);
 try{
  const bearer=request.headers.get('Authorization')||'';if(!/^Bearer [A-Za-z0-9_.-]+$/.test(bearer))return reply({error:'Sign in required'},401);const token=bearer.slice(7);if(Number(request.headers.get('Content-Length')||0)>4096)return reply({error:'Request too large'},413);const text=await request.text();if(text.length>4096)return reply({error:'Request too large'},413);const data=JSON.parse(text);if(!/^[A-Za-z0-9_-]{1,100}$/.test(data.callId||'')||!/^[A-Za-z0-9_-]{1,100}$/.test(data.channelId||''))return reply({error:'Invalid call request'},400);
  const identity=await lookupIdentity(token,env);if(!identity.ok)return reply({error:identity.status===401?'সেশন শেষ হয়েছে। আবার সাইন ইন করুন।':'সেশন সার্ভার সাময়িকভাবে ব্যস্ত। আবার চেষ্টা করুন।',code:identity.status===401?'auth/session-expired':'auth/unavailable'},identity.status===401?401:503);const account=(await identity.json()).users?.[0];if(!account?.localId||account.disabled)return reply({error:'Sign in again'},401);const uid=account.localId;
  const now=Date.now();await consumeQuota(bearer,env,'call');
  const read=async path=>asFirestore(await readDoc(path,bearer,env));
  const call=await read('calls/'+data.callId),caller=field(call,'caller_channel'),callee=field(call,'callee_channel'),room=field(call,'room');if(field(call,'status')!=='accepted'||![caller,callee].includes(data.channelId)||room!=='zc_'+data.callId)return reply({error:'Call is not active'},403);
  const [channel,, ,a,b]=await Promise.all([read('channels/'+data.channelId),read('links/'+caller+'__'+callee),read('links/'+callee+'__'+caller),read('call_locks/'+caller),read('call_locks/'+callee)]);
  if(field(channel,'owner_uid')!==uid||[a,b].some(lock=>field(lock,'call_id')!==data.callId||!Number.isFinite(Date.parse(field(lock,'touched_at')))||Date.parse(field(lock,'touched_at'))<now-90000))return reply({error:'Call permission expired'},403);
  const streamId=room+'_'+data.channelId,payload={room_id:room,privilege:{'1':1,'2':1},stream_id_list:[streamId]};const zegoToken=await generateToken04(env.ZEGO_APP_ID,data.channelId,env.ZEGO_SERVER_SECRET,180,payload);return reply({token:zegoToken,appId:Number(env.ZEGO_APP_ID),roomId:room,userId:data.channelId,streamId,expiresAt:Math.floor(Date.now()/1000)+180});
 }catch(e){const status=e.status===401?401:e.status===503?503:e.status===429?429:403;return reply({error:status===401?'Session expired':status===429?'অনেক অনুরোধ হয়েছে। কিছুক্ষণ পরে চেষ্টা করুন।':status===503?'কল সার্ভার সাময়িকভাবে ব্যস্ত। আবার চেষ্টা করুন।':'Calling authorization failed. Check membership, account and backend configuration.',code:status===401?'auth/session-expired':status===503?'call/unavailable':'call/forbidden'},status)}
}};
