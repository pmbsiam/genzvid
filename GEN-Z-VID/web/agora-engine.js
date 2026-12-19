// Compatibility adapter: retain the existing authenticated signaling and call UI.
export class AgoraCallEngine{
 constructor(Agora,appId){this.Agora=Agora;this.appId=appId;this.events=new Map();this.remotes=new Map();this.client=Agora.createClient({mode:'rtc',codec:'vp8'});this.client.on('user-published',async(u,type)=>{await this.client.subscribe(u,type);const id=this.room+'_'+u.uid;this.remotes.set(id,u);this.emit('roomStreamUpdate',this.room,'ADD',[{streamID:id}])});this.client.on('user-unpublished',u=>{this.remotes.set(this.room+'_'+u.uid,u)});this.client.on('user-left',u=>{const id=this.room+'_'+u.uid;this.remotes.delete(id);this.emit('roomStreamUpdate',this.room,'DELETE',[{streamID:id}])});this.client.on('connection-state-change',(state)=>this.emit('roomStateChanged',this.room,state,state==='CONNECTED'?0:1));this.client.on('token-privilege-will-expire',()=>this.emit('tokenWillExpire'));this.client.on('token-privilege-did-expire',()=>this.emit('tokenWillExpire'));}
 on(name,fn){this.events.set(name,fn)}emit(name,...args){this.events.get(name)?.(...args)}
 async createZegoStream({camera}){const tracks=camera.video?await this.Agora.createMicrophoneAndCameraTracks():[await this.Agora.createMicrophoneAudioTrack()];this.localTracks=tracks;return {tracks,playVideo:element=>tracks.find(t=>t.trackMediaType==='video')?.play(element),getAudioTracks:()=>tracks.filter(t=>t.trackMediaType==='audio').map(t=>t.getMediaStreamTrack()),getVideoTracks:()=>tracks.filter(t=>t.trackMediaType==='video').map(t=>t.getMediaStreamTrack())};}
 async loginRoom(room,token,{userID}){this.room=room;await this.client.join(this.appId,room,token,userID);return true}
 async startPublishingStream(_,local){await this.client.publish(local.tracks)}
 async startPlayingStream(id){return this.remotes.get(id)}
 createRemoteStreamView(user){return {play:async element=>{user.videoTrack?.play(element);user.audioTrack?.play()}}}
 muteMicrophone(value){return this.localTracks?.find(t=>t.trackMediaType==='audio')?.setEnabled(!value)}
 mutePublishStreamVideo(local,value){return local.tracks.find(t=>t.trackMediaType==='video')?.setEnabled(!value)}
 mutePlayStreamAudio(id,value){this.remotes.get(id)?.audioTrack?.setVolume(value?0:100)}
 stopPublishingStream(){return this.client.unpublish(this.localTracks||[])}
 stopPlayingStream(id){this.remotes.get(id)?.audioTrack?.stop();this.remotes.get(id)?.videoTrack?.stop()}
 async switchCamera(local){const camera=local.tracks.find(t=>t.trackMediaType==='video');if(!camera||this.screen)throw Error('Stop screen sharing before switching the camera');const devices=await this.Agora.getCameras();if(devices.length<2)throw Error('No alternative camera available');const id=camera.getMediaStreamTrack().getSettings().deviceId;await camera.setDevice(devices[(devices.findIndex(d=>d.deviceId===id)+1)%devices.length].deviceId)}
 async toggleScreenShare(local){
  if(this.screen){const screen=this.screen;this.screen=null;await this.client.unpublish([screen]);screen.close();const camera=local.tracks.find(t=>t.trackMediaType==='video');if(camera)await this.client.publish([camera]);return false}
  if(!globalThis.navigator?.mediaDevices?.getDisplayMedia)throw Error('Screen sharing is not supported in this browser');const screen=await this.Agora.createScreenVideoTrack({encoderConfig:'1080p_2',systemAudio:'exclude'},'disable');if(this.closed){screen.close();return false}const camera=local.tracks.find(t=>t.trackMediaType==='video');try{if(camera)await this.client.unpublish([camera]);await this.client.publish([screen]);this.screen=screen;screen.on('track-ended',()=>{if(this.screen===screen)this.toggleScreenShare(local).catch(()=>{})});return true}catch(e){screen.close();if(camera&&!this.closed)await this.client.publish([camera]).catch(()=>{});throw e}
 }
 destroyStream(local){this.screen?.close();this.screen=null;for(const t of local?.tracks||[])t.close()}
 renewToken(token){return this.client.renewToken(token)}
 logoutRoom(){return this.client.leave()}
 destroyEngine(){this.closed=true;this.screen?.close();this.screen=null;this.events.clear();for(const t of this.localTracks||[])t.close();this.client.removeAllListeners();this.client.leave().catch(()=>{})}
}
