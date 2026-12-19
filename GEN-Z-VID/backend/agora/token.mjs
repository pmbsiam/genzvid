// Server-only official AccessToken2 primitives. Never bundle this module into web/.
import tokenTypes from 'agora-token/src/AccessToken2.js';
export function createRtcToken(env,{room,uid,publisher=true,audio=true,video=true,seconds=60}){
 if(!/^[a-f0-9]{32}$/i.test(env.AGORA_APP_ID||'')||!/^[a-f0-9]{32}$/i.test(env.AGORA_APP_CERTIFICATE||'')||env.AGORA_PRIVILEGES_READY!=='true')throw Error('Agora token authentication is not configured');
 if(!/^[A-Za-z0-9_-]{1,63}$/.test(room)||!String(uid)||String(uid)==='0')throw Error('Invalid RTC identity');
 const {AccessToken2,ServiceRtc}=tokenTypes,token=new AccessToken2(env.AGORA_APP_ID,env.AGORA_APP_CERTIFICATE,0,seconds),rtc=new ServiceRtc(room,uid);
 rtc.add_privilege(ServiceRtc.kPrivilegeJoinChannel,seconds);
 if(publisher){if(audio)rtc.add_privilege(ServiceRtc.kPrivilegePublishAudioStream,seconds);if(video)rtc.add_privilege(ServiceRtc.kPrivilegePublishVideoStream,seconds)}
 token.add_service(rtc);const value=token.build();if(!value)throw Error('Token generation failed');return value;
}
