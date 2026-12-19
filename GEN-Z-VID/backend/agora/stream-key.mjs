// Media Gateway REST stays server-only. A host receives only their own scoped key.
const fail=status=>Object.assign(Error('Stream setup unavailable'),{status});
export const streamKeyReady=env=>Boolean(env.AGORA_CUSTOMER_ID&&env.AGORA_CUSTOMER_SECRET&&['ap','na','eu','cn'].includes(env.AGORA_MEDIA_GATEWAY_REGION)&&/^rtmps?:\/\/[A-Za-z0-9.-]+(?::\d+)?\/live\/?$/.test(env.AGORA_RTMP_SERVER||''));
export async function streamKeyAction(action,actor,env,rpc){
 if(!['create','revoke','status'].includes(action))throw fail(400);
 const existing=await rpc(env,'gen_rtc_ingress',{action_name:'get',args:actor});
 if(action==='revoke'&&!existing.key)return {revoked:true};
 if(!streamKeyReady(env))throw fail(503);
 const root='https://api.agora.io/'+env.AGORA_MEDIA_GATEWAY_REGION+'/v1/projects/'+env.AGORA_APP_ID+'/rtls/ingress/';
 const send=async(path,method='GET',body)=>{const r=await fetch(root+path,{method,headers:{Authorization:'Basic '+btoa(env.AGORA_CUSTOMER_ID+':'+env.AGORA_CUSTOMER_SECRET),'Content-Type':'application/json','X-Request-ID':crypto.randomUUID()},...(body?{body:JSON.stringify(body)}:{})});if(method==='DELETE'&&r.status===404)return {};const data=await r.json().catch(()=>({}));if(!r.ok||data.status!=='success')throw fail(503);return data.data};
 if(action==='revoke'){
  // Revoking a key alone does NOT disconnect an encoder already online.
  await send('streamkeys/'+encodeURIComponent(existing.key),'DELETE');
  const streams=await send('online-streams?channel='+encodeURIComponent(existing.channelName));if(!Array.isArray(streams))throw fail(503);
  for(const stream of streams)if(stream.channel===existing.channelName&&String(stream.uid)===String(existing.ingressUid)){if(!/^[A-Za-z0-9_-]{1,100}$/.test(stream.sid||''))throw fail(503);await send('online-streams/'+encodeURIComponent(stream.sid),'DELETE');}
  await rpc(env,'gen_rtc_ingress',{action_name:'clear',args:actor});return {revoked:true};
 }
 if(action==='status'){const streams=await send('online-streams?channel='+encodeURIComponent(existing.channelName));return {running:Array.isArray(streams)&&streams.some(s=>String(s.uid)===String(existing.ingressUid)&&s.channel===existing.channelName&&s.status==='Running')};}
 let record=existing;
 if(!record.key){record=await rpc(env,'gen_rtc_ingress',{action_name:'claim',args:actor});if(!record.key){const result=await send('streamkeys','POST',{settings:{channel:record.channelName,uid:String(record.ingressUid),expiresAfter:3600}});if(!result?.streamKey||result.channel!==record.channelName||String(result.uid)!==String(record.ingressUid))throw fail(503);try{record=await rpc(env,'gen_rtc_ingress',{action_name:'save',args:{...actor,lease:record.lease,key:result.streamKey}})}catch(e){await send('streamkeys/'+encodeURIComponent(result.streamKey),'DELETE').catch(()=>{});throw e}}}
 return {server:env.AGORA_RTMP_SERVER.replace(/\/$/,''),streamKey:record.key,expiresAt:record.expiresAt};
}
