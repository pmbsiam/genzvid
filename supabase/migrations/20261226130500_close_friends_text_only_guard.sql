begin;

create or replace function gen_private.content_valid(d jsonb)
returns boolean
language sql
stable
security definer
set search_path to ''
as $function$
  select gen_private.edit(d->>'channel_id')
    and gen_private.str(d,'owner_uid',1,128)
    and d->>'kind' in ('video','short','status','community')
    and d->>'visibility' in ('public','unlisted','friends','members','only_you','close_friends')
    and gen_private.str(d,'title',0,300)
    and gen_private.str(d,'description',0,20000)
    and jsonb_typeof(d->'publish_at')='number'
    and gen_private.num(d,'publish_at')>=0
    and jsonb_typeof(d->'expires')='number'
    and gen_private.num(d,'expires')>=0
    and jsonb_typeof(coalesce(d->'draft','false'))='boolean'
    and jsonb_typeof(coalesce(d->'chapter_search','true'))='boolean'
    and jsonb_typeof(coalesce(d->'remix_allowed','true'))='boolean'
    and not d ?| array['source_id','source_channel','source_channel_name','source_owner_uid','remix_created']
    and coalesce(d->>'category','other') in ('other','music','entertainment','education','news','gaming','sports','technology','travel','lifestyle','comedy','film','science','howto','people')
    and gen_private.arr(d,'poll',0,10)
    and (d->>'media_url'='' or d->>'visibility' in ('public','unlisted'))
    and (
      d->>'visibility' <> 'close_friends'
      or (
        coalesce(d->>'media_url','')=''
        and coalesce(d->>'thumbnail','')=''
        and (
          d->'media_gallery' is null
          or (jsonb_typeof(d->'media_gallery')='array' and jsonb_array_length(d->'media_gallery')=0)
        )
      )
    )
$function$;

commit;
