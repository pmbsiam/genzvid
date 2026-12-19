const messages={
 'auth/operation-not-allowed':['Sign-in is unavailable. Try again later.','Sign-in is unavailable. Try again later.'],
 'auth/unauthorized-domain':['Sign-in is unavailable at this address. Open the main site.','Sign-in is unavailable at this address. Open the main site.'],
 'auth/session-expired':['Your session expired. Sign in again.','Your session expired. Sign in again.'],
 'permission-denied':['You do not have permission. Check your channel and membership.','You do not have permission. Check your channel and membership.'],
 '42501':['You do not have permission for this action.','You do not have permission for this action.'],
 'failed-precondition':['The information changed. Refresh and try again.','The information changed. Refresh and try again.'],
 '40001':['The information changed. Please try again.','The information changed. Please try again.'],
 'resource-exhausted':['Too many requests. Please try again later.','Too many requests. Please try again later.'],
 'call/media-permission':['Allow camera and microphone access to make a call.','Allow camera/microphone access to make a call.'],
 'call/device-missing':['No camera or microphone was found.','No camera or microphone was found.'],
 'call/device-busy':['Your camera or microphone is in use by another app.','Your camera or microphone is in use by another app.']
};
export function friendlyError(error,language='en-US'){
 const pair=messages[error?.code]||(['auth/unavailable','call/unavailable'].includes(error?.code)||Number(error?.status)>=500?['The service is temporarily unavailable. Try again.','The service is temporarily unavailable. Try again.']:Number(error?.status)===429?messages['resource-exhausted']:['The action could not be completed. Please try again.','The action could not be completed. Please try again.']);
 return pair[1];
}
export function errorDiagnostic(error){
 // No message/details/body, identifiers, tokens, request URLs or user text.
 const code=typeof error?.code==='string'&&(Object.hasOwn(messages,error.code)||['auth/unavailable','call/unavailable','media/unavailable'].includes(error.code)||/^[0-9A-Z]{5}$/.test(error.code))?error.code:'unknown';
 const name=['Error','TypeError','SyntaxError','AbortError','NotAllowedError','NotFoundError','NotReadableError'].includes(error?.name)?error.name:'Error';
 return {name,code,...(Number.isInteger(error?.status)?{status:error.status}:{})};
}
export function createToast({element,win=window,language=()=> 'en-US'}){
 let timer;
 return message=>{win.clearTimeout(timer);element.textContent=typeof message==='string'&&message.trim()?message:friendlyError(null,language());element.style.display='block';timer=win.setTimeout(()=>{element.style.display='none';},6500);};
}

export function englishServerError(message,fallback="The service is temporarily unavailable. Try again."){return typeof message==="string"&&message.trim()&&!/[\u0980-\u09ff]/.test(message)?message:fallback}
