-- TEST ONLY: intentionally vulnerable old authorization rules for regression reproduction. Never deploy.
create or replace function gen_private.can_read(p text,d jsonb) returns boolean language plpgsql stable security definer set search_path='' as $$
declare s text[]:=string_to_array(p,'/');r text:=s[1];n integer:=cardinality(s);parent jsonb;begin
 if n=2 then
 case r
 when 'users' then return s[2]=gen_private.uid();
 when 'channels' then return gen_private.visible(s[2]) or gen_private.admin();
 when 'handles','catalog','links','verification_badges' then return true;
 when 'content' then return gen_private.read_content(d);
 when 'remixes' then return gen_private.edit(d->>'channel_id') or (gen_private.visible(d->>'channel_id') and gen_private.public_source(gen_private.doc('content/'||(d->>'source_id'))));
 when 'status_refs' then return gen_private.edit(d->>'channel_id') or (gen_private.visible(d->>'channel_id') and gen_private.ts(d->'expires_at')>gen_private.ms() and gen_private.public_source(gen_private.doc('content/'||(d->>'source_id'))));
 when 'collections' then return gen_private.visible(d->>'channel_id');
 when 'chats' then return gen_private.chat_access(s[2]);
 when 'room_members' then return gen_private.owns(d->>'channel') or gen_private.room_member(d->>'room');
 when 'room_invites' then return gen_private.uid() is not null;
 when 'calls' then return gen_private.uid() in (d->>'caller_uid',d->>'callee_uid');
 when 'call_locks' then parent:=gen_private.doc('calls/'||(d->>'call_id'));return gen_private.owns(s[2]) or (gen_private.owns(gen_private.active()) and gen_private.mutual(gen_private.active(),s[2])) or gen_private.uid() in (parent->>'caller_uid',parent->>'callee_uid');
 when 'channel_call_tunes' then return gen_private.owns(s[2]) or (gen_private.owns(gen_private.active()) and gen_private.mutual(gen_private.active(),s[2]));
 when 'channel_invitations' then return d->>'from_uid'=gen_private.uid() or gen_private.verified_email(d->>'email') or gen_private.edit(d->>'channel_id');
 when 'engagement_sessions' then return d->>'uid'=gen_private.uid() or gen_private.edit(d->>'channel_id');
 when 'subscription_attributions' then return gen_private.edit(d->>'channel_id');
 when 'channel_analytics','channel_subscription_totals' then return gen_private.edit(s[2]);
 when 'verification_requests' then return gen_private.admin() or gen_private.owns(s[2]);
 when 'verification_audit','channel_admin_actions','channel_takedowns' then return gen_private.admin();
 else return false;end case;
 elsif n=4 then
 case r
 when 'users' then return s[2]=gen_private.uid() and (s[3]='library' or (s[3]='broadcast_lists' and gen_private.owns(d->>'channel')) or (s[3]='media_settings' and gen_private.owns(s[4])));
 when 'channels' then return (s[3]='feed' and gen_private.visible(s[2])) or (s[3] in ('video_analytics','video_subscriptions') and gen_private.edit(s[2]));
 when 'content' then parent:=gen_private.doc('content/'||s[2]);if s[3]='playback_sessions' then return d->>'owner_uid'=gen_private.uid() or gen_private.edit(parent->>'channel_id');elsif s[3]='views' then return s[4]=gen_private.uid() and gen_private.read_content(parent);else return s[3] in ('watch_totals','metrics','comments','reactions','votes') and gen_private.read_content(parent);end if;
 when 'collections' then parent:=gen_private.doc('collections/'||s[2]);return (s[3]='pages' and gen_private.visible(parent->>'channel_id')) or (s[3] in ('analytics','subscriptions') and gen_private.edit(parent->>'channel_id'));
 when 'chats' then return s[3]='messages' and gen_private.chat_access(s[2]);
 when 'presence' then return s[3]='sessions' and (gen_private.owns(s[2]) or (gen_private.owns(gen_private.active()) and gen_private.mutual(gen_private.active(),s[2])));
 when 'call_signals' then return s[3]='incoming' and gen_private.owns(s[2]);
 when 'verification_requests' then return s[3]='documents' and (gen_private.admin() or (gen_private.owns(s[2]) and d->>'owner_uid'=gen_private.uid()));
 when 'artist_catalog' then return s[3]='items' and gen_private.artist(s[2]) and gen_private.visible(s[2]);
 else return false;end case;
 end if;return false;
 exception when others then return false;
end $$;
create or replace function gen_private.can_write(p text,o jsonb,d jsonb,a jsonb) returns boolean language plpgsql stable security definer set search_path='' as $$
declare s text[]:=string_to_array(p,'/');r text:=s[1];n integer:=cardinality(s);uid text:=gen_private.uid();del boolean:=d is null;new boolean:=o is null;parent jsonb;v jsonb;w jsonb;z jsonb;delta numeric;b numeric;key text;begin
 if uid is null then return false;end if;
 if n=2 then
 case r
 when 'users' then return not del and s[2]=uid and gen_private.keys(d,array['active_channel']) and (d->>'active_channel'='' or gen_private.edit(d->>'active_channel'));
 when 'handles' then
 if del then return false;end if;
 parent:=gen_private.after_doc('channels/'||(d->>'channel_id'),a);
 if gen_private.admin() and gen_private.keys(d,array['channel_id','owner_uid','reserved','updated_at']) and gen_private.stamped(d,'updated_at') and jsonb_typeof(d->'reserved')='boolean' then return (d->>'reserved'='true' and d->>'channel_id'='' and d->>'owner_uid'='') or (d->>'reserved'='false' and parent->>'owner_uid'=d->>'owner_uid' and parent->>'handle'=s[2]);end if;
 return new and d->>'owner_uid'=uid and s[2]~'^[a-z0-9_-]{3,40}$' and gen_private.keys(d,array['channel_id','owner_uid']) and parent->>'owner_uid'=uid and parent->>'handle'=s[2];
 when 'channels' then
 if del then return gen_private.admin() and gen_private.after_doc('channel_takedowns/'||s[2],a)->>'channel_id'=s[2];end if;
 if not gen_private.channel_meta(d) then return false;end if;
 if new then return d->>'owner_uid'=uid and gen_private.doc('channel_takedowns/'||s[2]) is null and gen_private.str(d,'name',1,100) and gen_private.after_doc('handles/'||(d->>'handle'),a)->>'channel_id'=s[2];end if;
 return (gen_private.owns(s[2]) and d->>'owner_uid'=o->>'owner_uid' and gen_private.str(d,'name',1,100) and gen_private.after_doc('handles/'||(d->>'handle'),a)->>'channel_id'=s[2]) or gen_private.accept_invite(s[2],o,d,a) or (gen_private.admin() and gen_private.changed(o,d,array['handle']) and gen_private.after_doc('handles/'||(d->>'handle'),a)->>'channel_id'=s[2]);
 when 'links' then
 if del then return gen_private.owns(o->>'follower');end if;
 return gen_private.owns(d->>'follower') and d->>'follower'<>d->>'target' and gen_private.doc('channels/'||(d->>'target')) is not null and s[2]=(d->>'follower')||'__'||(d->>'target') and gen_private.keys(d,array['follower','target','mode']) and d->>'mode' in ('all','personalized','off','close_friends','for_you') and (new or d->>'follower'=o->>'follower');
 when 'content' then
 if del then return gen_private.owns(o->>'channel_id');end if;
 return gen_private.content_valid(d) and ((new and d->>'owner_uid'=uid) or (not new and d->>'channel_id'=o->>'channel_id' and d->>'owner_uid'=o->>'owner_uid'));
 when 'catalog' then
 if del then return o is null or gen_private.edit(o->>'channel_id');end if;
 if not (gen_private.edit(d->>'channel_id') and gen_private.keys(d,array['channel_id','kind','listed_at','search_terms','search_v']) and (not d ? 'search_terms' or gen_private.arr(d,'search_terms',0,192)) and (not d ? 'search_v' or d->>'search_v' in ('0','1')) and (not d ? 'listed_at' or (gen_private.num(d,'listed_at',-1)>=0 and gen_private.num(d,'listed_at')<=gen_private.ms()+60000))) then return false;end if;
 parent:=gen_private.after_doc('content/'||s[2],a);
 if parent is not null then return parent->>'visibility'='public' and not coalesce((parent->>'draft')::boolean,false) and parent->>'channel_id'=d->>'channel_id' and (not d ? 'search_terms' or d->'search_terms'='[]' or (gen_private.num(parent,'publish_at')<=gen_private.ms() and (gen_private.num(parent,'expires')=0 or gen_private.num(parent,'expires')>gen_private.ms())));end if;
 parent:=gen_private.after_doc('remixes/'||s[2],a);if parent is not null then v:=gen_private.doc('content/'||(parent->>'source_id'));return parent->>'channel_id'=d->>'channel_id' and parent->>'owner_uid'=uid and gen_private.public_source(v) and d->>'kind'=v->>'kind';end if;
 parent:=gen_private.after_doc('status_refs/'||s[2],a);return d->>'kind'='status' and parent->>'channel_id'=d->>'channel_id' and parent->>'owner_uid'=uid and gen_private.ts(parent->'expires_at')>gen_private.ms() and gen_private.public_source(gen_private.doc('content/'||(parent->>'source_id')));
 when 'collections' then
 if del then return gen_private.owns(o->>'channel_id');end if;
 return gen_private.edit(d->>'channel_id') and d->>'kind' in ('playlist','course','show','podcast','broadcast') and gen_private.arr(d,'items',0,100) and ((new and d->>'owner_uid'=uid) or (not new and d->>'owner_uid'=o->>'owner_uid' and d->>'channel_id'=o->>'channel_id'));
 when 'remixes' then
 if del then return gen_private.owns(o->>'channel_id');end if;
 parent:=gen_private.doc('content/'||(d->>'source_id'));
 return new and gen_private.keys(d,array['source_id','channel_id','channel_name','owner_uid','created']) and gen_private.edit(d->>'channel_id') and d->>'owner_uid'=uid and d->>'channel_name'=gen_private.doc('channels/'||(d->>'channel_id'))->>'name' and gen_private.str(d,'source_id',1,100) and s[2]='rx_'||(d->>'channel_id')||'__'||(d->>'source_id') and abs(gen_private.num(d,'created')-gen_private.ms())<=60000 and gen_private.public_source(parent) and parent->>'channel_id'<>d->>'channel_id';
 when 'status_refs' then
 if del then return gen_private.owns(o->>'channel_id');end if;
 if not (gen_private.num(d,'start',-1)>=0 and (d->'end'='null' or gen_private.num(d,'end',-1)>gen_private.num(d,'start')) and gen_private.str(d,'chapter_label',0,300)) then return false;end if;
 if not new then return gen_private.edit(o->>'channel_id') and gen_private.changed(o,d,array['start','end','chapter_label']);end if;
 return s[2]~'^st_[a-zA-Z0-9_-]{20,80}$' and gen_private.keys(d,array['source_id','owner_uid','channel_id','created_at','expires_at','start','end','chapter_label']) and d->>'owner_uid'=uid and gen_private.owns(d->>'channel_id') and gen_private.public_source(gen_private.doc('content/'||(d->>'source_id'))) and abs(gen_private.ts(d->'created_at')-gen_private.ms())<=60000 and gen_private.ts(d->'expires_at')=gen_private.ts(d->'created_at')+86400000;
 when 'channel_invitations' then
 if del then return false;end if;
 if new then return gen_private.owns(d->>'channel_id') and gen_private.keys(d,array['channel_id','from_uid','email','role','status','created_at','expires_at']) and d->>'from_uid'=uid and gen_private.str(d,'email',3,254) and d->>'email'=lower(d->>'email') and d->>'email'~'^[^ /]+@[^ /]+[.][^ /]+$' and d->>'role' in ('owner','editor') and d->>'status'='pending' and gen_private.stamped(d,'created_at') and gen_private.ts(d->'expires_at') between gen_private.ms()+1 and gen_private.ms()+604800000;end if;
 parent:=gen_private.after_doc('channels/'||(o->>'channel_id'),a);
 return (gen_private.owns(o->>'channel_id') and d->>'status'='cancelled' and gen_private.changed(o,d,array['status'])) or (o->>'status'='pending' and gen_private.ts(o->'expires_at')>gen_private.ms() and gen_private.verified_email(o->>'email') and d->>'status'='accepted' and d->>'accepted_uid'=uid and gen_private.stamped(d,'accepted_at') and gen_private.changed(o,d,array['status','accepted_uid','accepted_at']) and ((o->>'role'='owner' and parent->>'owner_uid'=uid) or (o->>'role'='editor' and parent->'editors' ? uid)));
 when 'chats' then
 if del then return false;end if;
 if not new then return gen_private.room_owner(s[2]) and o->>'mode' in ('group','channel') and gen_private.changed(o,d,array['name','description']) and gen_private.str(d,'name',1,80) and gen_private.str(d,'description',0,1000);end if;
 if gen_private.keys(d,array['participants','created_at']) then return gen_private.arr(d,'participants',2,2) and (gen_private.owns(d->'participants'->>0) or gen_private.owns(d->'participants'->>1)) and gen_private.mutual(d->'participants'->>0,d->'participants'->>1) and s[2]=(d->'participants'->>0)||'__'||(d->'participants'->>1) and gen_private.stamped(d,'created_at');end if;
 return gen_private.keys(d,array['mode','owner','name','description','created_at']) and gen_private.owns(d->>'owner') and d->>'mode' in ('group','channel') and s[2]~'^room_[a-zA-Z0-9_-]{20,80}$' and gen_private.str(d,'name',1,80) and gen_private.str(d,'description',0,1000) and gen_private.stamped(d,'created_at');
 when 'room_members' then
 parent:=gen_private.after_doc('chats/'||coalesce(d->>'room',o->>'room'),a);
 if del then return (gen_private.owns(o->>'channel') or gen_private.room_owner(o->>'room')) and o->>'channel'<>parent->>'owner';end if;
 return new and gen_private.keys(d,array['room','channel','joined_at','invite']) and s[2]=(d->>'room')||'__'||(d->>'channel') and gen_private.owns(d->>'channel') and gen_private.stamped(d,'joined_at') and parent->>'mode' in ('group','channel') and (parent->>'owner'=d->>'channel' or gen_private.doc('room_invites/'||(d->>'invite'))->>'room'=d->>'room');
 when 'room_invites' then
 if del then return gen_private.owns(o->>'owner');end if;
 return new and s[2]~'^[a-zA-Z0-9_-]{32,128}$' and gen_private.keys(d,array['room','owner','created_at']) and gen_private.owns(d->>'owner') and d->>'owner'=gen_private.doc('chats/'||(d->>'room'))->>'owner' and gen_private.stamped(d,'created_at');
 when 'calls' then
 if del then return false;end if;
 if new then return gen_private.keys(d,array['caller_channel','callee_channel','caller_uid','callee_uid','kind','room','status','created_at','updated_at','accepted_at','ended_at','ended_reason']) and gen_private.owns(d->>'caller_channel') and d->>'caller_uid'=uid and d->>'callee_uid'=gen_private.doc('channels/'||(d->>'callee_channel'))->>'owner_uid' and gen_private.mutual(d->>'caller_channel',d->>'callee_channel') and d->>'kind' in ('audio','video') and d->>'room'='zc_'||s[2] and d->>'status'='ringing' and gen_private.stamped(d,'created_at') and gen_private.stamped(d,'updated_at') and d->'accepted_at'='null' and d->'ended_at'='null' and d->>'ended_reason'='' and gen_private.after_doc('call_locks/'||(d->>'caller_channel'),a)->>'call_id'=s[2] and gen_private.after_doc('call_locks/'||(d->>'callee_channel'),a)->>'call_id'=s[2];end if;
 if not (uid in (o->>'caller_uid',o->>'callee_uid') and gen_private.stamped(d,'updated_at')) then return false;end if;
 if o->>'status'='ringing' and d->>'status'='accepted' then return gen_private.owns(o->>'callee_channel') and gen_private.mutual(o->>'caller_channel',o->>'callee_channel') and gen_private.ts(o->'created_at')>gen_private.ms()-65000 and gen_private.stamped(d,'accepted_at') and gen_private.changed(o,d,array['status','updated_at','accepted_at']);end if;
 return o->>'status' in ('ringing','accepted') and d->>'status' in ('ended','cancelled','rejected','busy','missed','failed') and gen_private.stamped(d,'ended_at') and d->>'ended_reason' in ('normal','media_error','network','membership_ended','account_changed','timeout','unavailable') and gen_private.changed(o,d,array['status','updated_at','ended_at','ended_reason']) and ((o->>'status'='accepted' and d->>'status' in ('ended','failed')) or (o->>'status'='ringing' and ((gen_private.owns(o->>'caller_channel') and d->>'status' in ('cancelled','failed')) or (gen_private.owns(o->>'callee_channel') and d->>'status' in ('rejected','busy','failed')) or (d->>'status'='missed' and gen_private.ts(o->'created_at')<=gen_private.ms()-60000))));
 when 'call_locks' then
 parent:=gen_private.after_doc('calls/'||coalesce(d->>'call_id',o->>'call_id'),a);
 if del then return uid in (gen_private.doc('calls/'||(o->>'call_id'))->>'caller_uid',gen_private.doc('calls/'||(o->>'call_id'))->>'callee_uid') and parent->>'status' in ('ended','cancelled','rejected','busy','missed','failed');end if;
 if not (gen_private.keys(d,array['call_id','touched_at']) and gen_private.stamped(d,'touched_at') and uid in (parent->>'caller_uid',parent->>'callee_uid') and s[2] in (parent->>'caller_channel',parent->>'callee_channel') and gen_private.mutual(parent->>'caller_channel',parent->>'callee_channel') and parent->>'status' in ('ringing','accepted')) then return false;end if;
 return (new and gen_private.stamped(parent,'created_at')) or (not new and ((d->>'call_id'=o->>'call_id' and gen_private.owns(s[2])) or (d->>'call_id'<>o->>'call_id' and gen_private.stamped(parent,'created_at') and (gen_private.ts(o->'touched_at')<=gen_private.ms()-90000 or gen_private.doc('calls/'||(o->>'call_id'))->>'status' in ('ended','cancelled','rejected','busy','missed','failed')))));
 when 'channel_call_tunes' then
 if del then return gen_private.owns(s[2]);end if;return gen_private.edit(s[2]) and gen_private.keys(d,array['owner_uid','asset','updated_at']) and d->>'owner_uid'=uid and gen_private.stamped(d,'updated_at');
 when 'engagement_sessions' then
 if del then return false;end if;
 parent:=gen_private.doc('content/'||coalesce(d->>'content_id',o->>'content_id'));
 if new then
 return gen_private.keys(d,array['uid','channel_id','content_id','watch_id','collection_id','source','seconds','created_at','updated_at','device','country','region','continent']) and d->>'uid'=uid and gen_private.read_content(parent) and (parent->>'channel_id'=d->>'channel_id' or (gen_private.doc('remixes/'||(d->>'watch_id'))->>'channel_id'=d->>'channel_id' and gen_private.doc('remixes/'||(d->>'watch_id'))->>'source_id'=d->>'content_id')) and gen_private.str(d,'collection_id',0,100) and ((d->>'collection_id')='' or (gen_private.visible(gen_private.doc('collections/'||(d->>'collection_id'))->>'channel_id') and gen_private.doc('collections/'||(d->>'collection_id'))->'items' ? (d->>'watch_id'))) and d->>'source' in ('video','short','collection','status') and d->>'device' in ('phone','tablet','desktop') and d->>'country'~'^([A-Z]{2}|unknown)$' and gen_private.str(d,'region',0,80) and gen_private.str(d,'continent',0,10) and gen_private.num(d,'seconds',-1)=0 and gen_private.stamped(d,'created_at') and gen_private.stamped(d,'updated_at');
 end if;
 delta:=gen_private.num(d,'seconds')-gen_private.num(o,'seconds');return o->>'uid'=uid and gen_private.read_content(parent) and gen_private.changed(o,d,array['seconds','updated_at']) and delta between 0 and 60 and delta<=(gen_private.ms()-gen_private.ts(o->'updated_at'))/1000+3 and gen_private.stamped(d,'updated_at');
 when 'subscription_attributions' then
 if del or not new then return false;end if;parent:=gen_private.doc('content/'||(d->>'content_id'));
 return gen_private.keys(d,array['uid','channel_id','subscriber_channel','content_id','watch_id','collection_id','created_at']) and d->>'uid'=uid and gen_private.owns(d->>'subscriber_channel') and d->>'channel_id'<>d->>'subscriber_channel' and gen_private.stamped(d,'created_at') and gen_private.str(d,'collection_id',0,100) and gen_private.doc('links/'||(d->>'subscriber_channel')||'__'||(d->>'channel_id')) is null and gen_private.after_doc('links/'||(d->>'subscriber_channel')||'__'||(d->>'channel_id'),a)->>'target'=d->>'channel_id' and gen_private.read_content(parent) and (parent->>'channel_id'=d->>'channel_id' or (gen_private.doc('remixes/'||(d->>'watch_id'))->>'channel_id'=d->>'channel_id' and gen_private.doc('remixes/'||(d->>'watch_id'))->>'source_id'=d->>'content_id'));
 when 'channel_analytics' then return not del and gen_private.total_valid(o,d,s[2],'channel','',a);
 when 'channel_subscription_totals' then return not del and gen_private.total_valid(o,d,s[2],'channel','',a,true);
 when 'verification_badges' then
 if not gen_private.admin() then return false;end if;if del then return true;end if;
 return gen_private.keys(d,array['channel_id','owner_uid','enabled','updated_at','category','designation','stage','notice']) and d->>'channel_id'=s[2] and d->>'owner_uid'=gen_private.doc('channels/'||s[2])->>'owner_uid' and jsonb_typeof(d->'enabled')='boolean' and gen_private.stamped(d,'updated_at') and coalesce(d->>'category','general') in ('general','music','entertainment','education','news','gaming','esports','technology','travel','lifestyle','comedy','film','science','people_blogs') and coalesce(d->>'designation','standard') in ('standard','official_artist','vip') and coalesce(d->>'stage','official') in ('official','platform_prepared','claim_pending','transferred','fan') and length(coalesce(d->>'notice',''))<=1000 and (d->>'designation' is distinct from 'official_artist' or (d->>'category'='music' and coalesce(d->>'stage','official') in ('official','transferred'))) and (d->>'designation' is distinct from 'vip' or coalesce(d->>'stage','official') in ('official','transferred'));
 when 'verification_requests' then
 if del then return gen_private.admin() or gen_private.owns(s[2]);end if;
 if not new and gen_private.admin() and gen_private.changed(o,d,array['status','review_note','reviewed_by','reviewed_at']) then return o->>'status'='pending' and d->>'status' in ('approved','rejected') and o->>'owner_uid'=gen_private.doc('channels/'||s[2])->>'owner_uid' and gen_private.str(d,'review_note',0,1000) and d->>'reviewed_by'=lower(auth.jwt()->>'email') and gen_private.stamped(d,'reviewed_at');end if;
 return gen_private.owns(s[2]) and gen_private.verified_email(auth.jwt()->>'email') and (new or o->>'status'<>'pending' or o->>'owner_uid'<>uid) and gen_private.keys(d,array['channel_id','owner_uid','applicant_email','reason','links','status','document_count','submitted_at','review_note','reviewed_by','reviewed_at','request_type','artist_name']) and d->>'channel_id'=s[2] and d->>'owner_uid'=uid and d->>'applicant_email'=auth.jwt()->>'email' and gen_private.str(d,'reason',1,3000) and gen_private.arr(d,'links',0,10) and d->>'status'='pending' and gen_private.num(d,'document_count',-1) between 0 and 3 and gen_private.stamped(d,'submitted_at') and d->>'review_note'='' and d->>'reviewed_by'='' and d->'reviewed_at'='null' and coalesce(d->>'request_type','standard') in ('standard','official_artist') and length(coalesce(d->>'artist_name',''))<=150 and (d->>'request_type' is distinct from 'official_artist' or length(d->>'artist_name')>0);
 when 'verification_audit' then return new and not del and gen_private.admin() and gen_private.keys(d,array['channel_id','action','admin_email','admin_uid','created_at']) and gen_private.str(d,'channel_id',1,100) and d->>'action' in ('approve','revoke_or_reject') and d->>'admin_email'=lower(auth.jwt()->>'email') and d->>'admin_uid'=uid and gen_private.stamped(d,'created_at');
 when 'channel_takedowns' then return new and not del and gen_private.admin() and gen_private.keys(d,array['channel_id','owner_uid','handle','reason','admin_uid','created_at']) and d->>'channel_id'=s[2] and d->>'owner_uid'=gen_private.doc('channels/'||s[2])->>'owner_uid' and d->>'handle'=gen_private.doc('channels/'||s[2])->>'handle' and gen_private.after_doc('channels/'||s[2],a) is null and gen_private.str(d,'reason',1,1000) and d->>'admin_uid'=uid and gen_private.stamped(d,'created_at');
 when 'channel_admin_actions' then return new and not del and gen_private.admin() and gen_private.keys(d,array['action','channel_id','target_channel','old_handle','new_handle','reason','admin_uid','created_at']) and d->>'action' in ('handle_reassign','delete_channel') and gen_private.str(d,'reason',1,1000) and d->>'admin_uid'=uid and gen_private.stamped(d,'created_at');
 else return false;end case;
 elsif n=4 then
 case r
 when 'users' then
 if s[2]<>uid then return false;end if;
 if s[3]='library' then return true;end if;
 if s[3]='broadcast_lists' then if del then return gen_private.owns(o->>'channel');end if;return gen_private.owns(d->>'channel') and gen_private.keys(d,array['channel','name','recipients','updated_at']) and gen_private.str(d,'name',1,80) and gen_private.arr(d,'recipients',1,100) and gen_private.stamped(d,'updated_at');end if;
 if s[3]='media_settings' then if not gen_private.owns(s[4]) then return false;end if;if del then return true;end if;return gen_private.keys(d,array['owner_uid','channel_id','updated_at','ring_audio','ring_video','wallpaper','chat_wallpapers','wallpaper_color']) and d->>'owner_uid'=uid and d->>'channel_id'=s[4] and gen_private.stamped(d,'updated_at') and jsonb_typeof(coalesce(d->'chat_wallpapers','{}'))='object' and (select count(*) from jsonb_object_keys(coalesce(d->'chat_wallpapers','{}')))<=50 and coalesce(d->>'wallpaper_color','#0b141a')~'^#[0-9a-fA-F]{6}$';end if;return false;
 when 'channels' then
 if s[3]='video_analytics' then return not del and gen_private.total_valid(o,d,s[2],'video',s[4],a);end if;
 if s[3]='video_subscriptions' then return not del and gen_private.total_valid(o,d,s[2],'video',s[4],a,true);end if;
 if s[3]<>'feed' then return false;end if;
 if del then return gen_private.edit(s[2]);end if;
 if not (gen_private.edit(s[2]) and gen_private.keys(d,array['channel_id','kind','created']) and jsonb_typeof(d->'created')='number' and d->>'channel_id'=s[2]) then return false;end if;
 parent:=gen_private.after_doc('content/'||s[4],a);if parent is not null then return parent->>'channel_id'=s[2] and parent->>'kind'=d->>'kind';end if;
 parent:=gen_private.after_doc('remixes/'||s[4],a);if parent is not null then return parent->>'channel_id'=s[2] and parent->>'owner_uid'=uid and gen_private.doc('content/'||(parent->>'source_id'))->>'kind'=d->>'kind';end if;
 parent:=gen_private.after_doc('status_refs/'||s[4],a);return parent->>'channel_id'=s[2] and parent->>'owner_uid'=uid and d->>'kind'='status';
 when 'collections' then
 parent:=gen_private.doc('collections/'||s[2]);
 if s[3]='analytics' then return not del and s[4]='main' and gen_private.total_valid(o,d,'','collection',s[2],a);end if;
 if s[3]='subscriptions' then return not del and s[4]='main' and gen_private.total_valid(o,d,'','collection',s[2],a,true);end if;
 if s[3]='pages' then if del then return gen_private.owns(parent->>'channel_id');end if;return gen_private.edit(parent->>'channel_id') and gen_private.keys(d,array['items','page']) and gen_private.arr(d,'items',0,100) and gen_private.num(d,'page',-1)>=0;end if;return false;
 when 'presence' then
 if s[3]<>'sessions' or not gen_private.owns(s[2]) then return false;end if;return del or (gen_private.keys(d,array['online','seen_at']) and jsonb_typeof(d->'online')='boolean' and gen_private.stamped(d,'seen_at'));
 when 'call_signals' then
 parent:=gen_private.after_doc('calls/'||s[4],a);return s[3]='incoming' and new and not del and gen_private.keys(d,array['call_id','created_at']) and d->>'call_id'=s[4] and gen_private.stamped(d,'created_at') and parent->>'caller_uid'=uid and parent->>'callee_channel'=s[2] and parent->>'status'='ringing' and gen_private.stamped(parent,'created_at');
 when 'verification_requests' then
 if s[3]<>'documents' then return false;end if;if del then return gen_private.admin() or gen_private.owns(s[2]);end if;
 parent:=gen_private.after_doc('verification_requests/'||s[2],a);return gen_private.owns(s[2]) and s[4] in ('0','1','2') and parent->>'owner_uid'=uid and parent->>'status'='pending' and gen_private.keys(d,array['name','mime','size','data','owner_uid','created_at']) and d->>'owner_uid'=uid and gen_private.stamped(d,'created_at') and gen_private.str(d,'name',1,120) and d->>'mime' in ('image/jpeg','image/png','image/webp','application/pdf') and gen_private.num(d,'size') between 1 and 409600 and gen_private.str(d,'data',1,546136);
 when 'artist_catalog' then
 if s[3]<>'items' or not gen_private.edit(s[2]) then return false;end if;if del then return true;end if;
 parent:=gen_private.doc('content/'||(d->>'content_id'));
 if not (gen_private.artist(s[2]) and gen_private.keys(d,array['channel_id','content_id','kind','release_date','platforms','updated_at']) and d->>'channel_id'=s[2] and d->>'kind' in ('release','music_video') and s[4]=(d->>'kind')||'__'||(d->>'content_id') and parent->>'channel_id'=s[2] and parent->>'visibility'='public' and parent->>'kind' in ('video','short','audio') and (d->>'kind'<>'music_video' or parent->>'kind' in ('video','short')) and (d->>'release_date'='' or d->>'release_date'~'^[0-9]{4}-[0-9]{2}-[0-9]{2}$') and gen_private.arr(d,'platforms',0,5) and gen_private.stamped(d,'updated_at')) then return false;end if;
 for v in select value from jsonb_array_elements(d->'platforms') loop if not (gen_private.keys(v,array['name','url']) and gen_private.str(v,'name',1,80) and gen_private.str(v,'url',0,2048) and (v->>'url'='' or v->>'url'~'^https://[^ ].*')) then return false;end if;end loop;return true;
 when 'chats' then
 if s[3]<>'messages' or del or not gen_private.chat_access(s[2]) then return false;end if;
 parent:=gen_private.doc('chats/'||s[2]);
 if not new then
 if coalesce((o->>'deleted')::boolean,false) then return false;end if;
 if gen_private.owns(o->>'sender') and gen_private.changed(o,d,array['text','edited_at']) then return gen_private.chat_access(s[2],true) and gen_private.stamped(d,'edited_at') and gen_private.str(d,'text',case when o->'media' is null or o->'media'='null' then 1 else 0 end,4000);end if;
 if gen_private.owns(o->>'sender') and gen_private.changed(o,d,array['text','media','reply','reactions','deleted','deleted_at']) then return d->>'text'='' and d->'media'='null' and d->'reply'='null' and d->'reactions'='{}' and d->>'deleted'='true' and gen_private.stamped(d,'deleted_at');end if;
 return gen_private.owns(gen_private.active()) and gen_private.changed(o,d,array['reactions']) and jsonb_typeof(d->'reactions')='object' and (select count(*) from jsonb_object_keys(d->'reactions'))<=300 and gen_private.changed(coalesce(o->'reactions','{}'),d->'reactions',array[gen_private.active()]) and length(coalesce(d->'reactions'->>gen_private.active(),''))<=32;
 end if;
 if not (gen_private.chat_access(s[2],true) and gen_private.keys(d,array['sender','text','created_at','kind','media','reply','forwarded','sticker']) and gen_private.owns(d->>'sender') and (coalesce(parent->>'mode','direct')='direct' and parent->'participants' ? (d->>'sender') or parent->>'mode' in ('group','channel') and d->>'sender'=gen_private.active()) and gen_private.stamped(d,'created_at') and gen_private.str(d,'text',0,4000) and jsonb_typeof(coalesce(d->'forwarded','false'))='boolean' and jsonb_typeof(coalesce(d->'sticker','false'))='boolean' and (d->>'sticker' is distinct from 'true' or d->>'kind'='image')) then return false;end if;
 v:=d->'reply';if v is not null and v<>'null' and not (gen_private.keys(v,array['id','sender','text']) and gen_private.str(v,'id',1,100) and gen_private.str(v,'text',0,180) and gen_private.doc('chats/'||s[2]||'/messages/'||(v->>'id'))->>'sender'=v->>'sender') then return false;end if;
 if coalesce(d->>'kind','text')='text' then return length(d->>'text')>0 and (d->'media' is null or d->'media'='null');end if;
 v:=d->'media';return gen_private.keys(v,array['public_id','resource_type','type','format','bytes','version','kind','role','channel','chat_id','owner_uid','proof']) and v->>'type'='authenticated' and v->>'role'='chat' and v->>'chat_id'=s[2] and v->>'channel'=d->>'sender' and v->>'owner_uid'=uid and v->>'kind'=d->>'kind' and gen_private.str(v,'proof',64,64) and v->>'public_id'~('^zen_g_vid/'||(d->>'sender')||'/chat/[a-zA-Z0-9_-]+$') and gen_private.num(v,'bytes')>0 and ((d->>'kind'='image' and v->>'resource_type'='image' and gen_private.num(v,'bytes')<=8388608 and v->>'format' in ('jpg','jpeg','png','webp','gif')) or (d->>'kind'='video' and v->>'resource_type'='video' and gen_private.num(v,'bytes')<=20971520 and v->>'format' in ('mp4','webm','mov','3gp','m4v')) or (d->>'kind'='audio' and v->>'resource_type'='video' and gen_private.num(v,'bytes')<=8388608 and v->>'format' in ('mp3','wav','ogg','webm','m4a','aac','mp4')));
 when 'content' then
 parent:=gen_private.doc('content/'||s[2]);
 case s[3]
 when 'comments' then
 if del then return o->>'owner_uid'=uid or gen_private.edit(parent->>'channel_id');end if;
 if new then return gen_private.owns(d->>'channel_id') and gen_private.read_content(parent) and d->>'owner_uid'=uid and gen_private.str(d,'text',1,5000);end if;
 return gen_private.edit(parent->>'channel_id') and gen_private.changed(o,d,array['pinned','hearted']) and jsonb_typeof(coalesce(d->'pinned','false'))='boolean' and jsonb_typeof(coalesce(d->'hearted','false'))='boolean';
 when 'reactions' then return gen_private.owns(s[4]) and (del or (gen_private.keys(d,array['value']) and d->>'value' in ('-1','0','1') and gen_private.read_content(parent)));
 when 'votes' then return gen_private.owns(s[4]) and (del or (gen_private.read_content(parent) and parent->>'poll_closed'='false' and gen_private.keys(d,array['choice']) and gen_private.num(d,'choice',-1)>=0 and gen_private.num(d,'choice')<jsonb_array_length(parent->'poll')));
 when 'views' then
 if del or s[4]<>uid or not gen_private.read_content(parent) then return false;end if;
 if new then return gen_private.keys(d,array['owner_uid','started_at','counted']) and d->>'owner_uid'=uid and gen_private.stamped(d,'started_at') and d->>'counted'='false';end if;
 return o->>'counted'='false' and d->>'counted'='true' and gen_private.changed(o,d,array['counted']) and gen_private.ts(o->'started_at')<=gen_private.ms()-30000;
 when 'metrics' then
 if del or s[4]<>'counts' or not gen_private.read_content(parent) then return false;end if;
 v:=gen_private.doc('content/'||s[2]||'/views/'||uid);w:=gen_private.after_doc('content/'||s[2]||'/views/'||uid,a);
 return v->>'counted'='false' and w->>'counted'='true' and gen_private.keys(d,array['views']) and gen_private.num(d,'views')=gen_private.num(o,'views')+1;
 when 'watch_totals' then
 if del or s[4]<>'main' or not gen_private.keys(d,array['seconds','last_session']) then return false;end if;
 v:=gen_private.doc('content/'||s[2]||'/playback_sessions/'||(d->>'last_session'));w:=gen_private.after_doc('content/'||s[2]||'/playback_sessions/'||(d->>'last_session'),a);delta:=gen_private.num(w,'seconds')-gen_private.num(v,'seconds');
 return v->>'owner_uid'=uid and gen_private.stamped(w,'updated_at') and delta>0 and delta<=60 and gen_private.num(d,'seconds')=gen_private.num(o,'seconds')+delta;
 when 'playback_sessions' then
 if del or not gen_private.read_content(parent) then return false;end if;
 if not gen_private.arr(d,'bins',10,10) then return false;end if;
 for v in select value from jsonb_array_elements(d->'bins') loop if jsonb_typeof(v)<>'number' or (v#>>'{}')::numeric<0 or (v#>>'{}')::numeric>gen_private.num(d,'seconds') then return false;end if;end loop;
 if new then return gen_private.keys(d,array['owner_uid','created_at','updated_at','seconds','counted','counted_at','device','source','entry_chapter','bins','country','chapter_seconds']) and d->>'owner_uid'=uid and gen_private.stamped(d,'created_at') and gen_private.stamped(d,'updated_at') and gen_private.num(d,'seconds',-1)=0 and d->>'counted'='false' and d->'counted_at'='null' and d->>'device' in ('phone','tablet','desktop') and d->>'source' in ('home','search','chapter_search','channel','external','direct') and gen_private.num(d,'entry_chapter',-2)>=-1 and d->>'country'='unknown' and d->'chapter_seconds'='{}';end if;
 delta:=gen_private.num(d,'seconds')-gen_private.num(o,'seconds');
 if not (o->>'owner_uid'=uid and gen_private.changed(o,d,array['updated_at','seconds','counted','counted_at','bins','chapter_seconds']) and gen_private.stamped(d,'updated_at') and delta between 0 and 60 and delta<=(gen_private.ms()-gen_private.ts(o->'updated_at'))/1000+5 and jsonb_typeof(d->'chapter_seconds')='object' and (select count(*) from jsonb_object_keys(d->'chapter_seconds'))<=200) then return false;end if;
 v:=gen_private.after_doc('content/'||s[2]||'/watch_totals/main',a);w:=gen_private.doc('content/'||s[2]||'/watch_totals/main');
 if delta>0 and not (gen_private.num(v,'seconds')=gen_private.num(w,'seconds')+delta and v->>'last_session'=s[4]) then return false;end if;
 v:=gen_private.doc('content/'||s[2]||'/views/'||uid);w:=gen_private.after_doc('content/'||s[2]||'/views/'||uid,a);
 return (d->'counted'=o->'counted' and d->'counted_at'=o->'counted_at') or (o->>'counted'='false' and d->>'counted'='true' and gen_private.stamped(d,'counted_at') and v->>'counted'='false' and w->>'counted'='true');
 else return false;end case;
 else return false;end case;
 end if;
 return false;
 exception when others then return false;
end $$;