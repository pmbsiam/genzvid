// One bounded refresh on 401, never on authorization/permission denials.
export async function sessionRequest(user,url,options={},fetcher=fetch){
 if(!user?.getIdToken)throw Object.assign(Error('Sign in and select a channel.'),{code:'auth/session-expired'});
 for(let attempt=0;attempt<2;attempt++){
  const token=await user.getIdToken(attempt===1);if(!token)throw Object.assign(Error('Your session expired. Sign in again.'),{code:'auth/session-expired'});
  const response=await fetcher(url,{...options,headers:{...options.headers,Authorization:'Bearer '+token}});
  if(response.status!==401||attempt===1)return response;
 }
}
export function callMediaError(error){const name=error?.name||'',text=String(error?.message||error?.msg||'');const code=String(error?.code||error?.errorCode||'');if(code==='call/media-permission'||/NotAllowed|PermissionDenied/.test(name)||/permission.?denied|notallowed|(?:camera|microphone|audio|video).*permission/i.test(text)||['1103061','1103062','1103063'].includes(code))return {code:'call/media-permission',message:'Allow microphone and camera access in your browser site settings, then select Accept again.'};if(code==='call/device-missing'||/NotFound|DevicesNotFound/.test(name))return {code:'call/device-missing',message:'No microphone or camera was found. Check your device and try again.'};if(code==='call/device-busy'||/NotReadable|TrackStart/.test(name))return {code:'call/device-busy',message:'The microphone or camera is busy in another app. Close it and try again.'};return null}
