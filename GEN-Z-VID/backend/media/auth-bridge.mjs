// This module validates Supabase sessions server-side; it never accepts a client UID as identity.
export async function lookupIdentity(token,env){
 let response;try{response=await fetch(env.SUPABASE_URL+'/auth/v1/user',{headers:{apikey:env.SUPABASE_ANON_KEY,Authorization:'Bearer '+token}})}catch{return Response.json({error:'Authentication service temporarily unavailable'},{status:503})}
 if(!response.ok)return Response.json({error:response.status===401||response.status===403?'Invalid session':'Authentication service temporarily unavailable'},{status:response.status===401||response.status===403?401:503});const u=await response.json();
 if(!u.id||u.banned_until&&Date.parse(u.banned_until)>Date.now())return Response.json({error:'Invalid session'},{status:401});
 return Response.json({users:[{localId:u.id,disabled:false}]});
}
export async function readDoc(path,bearer,env){
 const headers={apikey:env.SUPABASE_ANON_KEY,'Content-Type':'application/json',...(bearer?{Authorization:bearer}:{})};
 const response=await fetch(env.SUPABASE_URL+'/rest/v1/rpc/gen_get',{method:'POST',headers,body:JSON.stringify({document_path:path})});
 if(!response.ok)throw Object.assign(Error(response.status===401?'Session expired':response.status>=500?'Database temporarily unavailable':'Not authorized'),{status:response.status===401?401:response.status>=500?503:403});const result=await response.json();if(!result?.data)throw Error('Document unavailable');return dates(result.data);
}
function dates(x){if(!x||typeof x!=='object')return x;if(typeof x.__timestamp==='number')return new Date(x.__timestamp).toISOString();if(Array.isArray(x))return x.map(dates);return Object.fromEntries(Object.entries(x).map(([k,v])=>[k,dates(v)]))}
function field(x){if(x===null)return {nullValue:null};if(Array.isArray(x))return {arrayValue:{values:x.map(field)}};if(typeof x==='object')return {mapValue:{fields:Object.fromEntries(Object.entries(x).map(([k,v])=>[k,field(v)]))}};if(typeof x==='boolean')return {booleanValue:x};if(typeof x==='number')return {doubleValue:x};if(typeof x==='string'&&/^\d{4}-\d{2}-\d{2}T/.test(x))return {timestampValue:x};return {stringValue:x}}
export const asFirestore=x=>({fields:Object.fromEntries(Object.entries(x).map(([k,v])=>[k,field(v)]))});
export async function consumeQuota(bearer,env,action){
 let response;try{response=await fetch(env.SUPABASE_URL+'/rest/v1/rpc/gen_media_quota',{method:'POST',headers:{apikey:env.SUPABASE_ANON_KEY,Authorization:bearer,'Content-Type':'application/json'},body:JSON.stringify({action_name:action})});}catch{throw Object.assign(Error('Quota service unavailable'),{status:503});}
 if(!response.ok)throw Object.assign(Error('Quota service unavailable'),{status:response.status===401?401:503});
 const result=await response.json();if(!result?.allowed)throw Object.assign(Error('Request limit reached'),{status:429});return result;
}
