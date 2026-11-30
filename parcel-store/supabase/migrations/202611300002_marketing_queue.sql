-- Marketing permission and scheduling boundary. No automatic recurrence.
begin;
create table sam_private.marketing_destinations(
 community_id text primary key references public.sam_communities(id),
 chat_id bigint not null unique check(chat_id<0),
 approval_reference text not null check(char_length(approval_reference) between 1 and 1000),
 minimum_interval_hours integer not null default 72 check(minimum_interval_hours between 72 and 8760),
 approved_by uuid not null references auth.users(id),
 updated_at timestamptz not null default now()
);
alter table sam_private.marketing_destinations enable row level security;
revoke all on sam_private.marketing_destinations from public,anon,authenticated;
alter table public.sam_publication_log add column body text check(char_length(body) between 1 and 4096);
alter table public.sam_publication_log add column photo_file_id text check(photo_file_id ~ '^[A-Za-z0-9_-]{1,500}$');
alter table public.sam_publication_log add column attempted_at timestamptz;
alter table public.sam_publication_log add column expires_at timestamptz;
alter table public.sam_publication_log add column created_by uuid references auth.users(id);
alter table public.sam_publication_log add column request_id uuid unique;
alter table sam_private.settings add column marketing_enabled boolean not null default false;
-- Only the approval RPC can change permission status and expiry.
revoke insert,update on public.sam_communities from authenticated;
grant insert(id,name,url),update(name,url) on public.sam_communities to authenticated;
-- Admin explicitly records external permission, not just bot membership.
create function public.sam_marketing_approve(p_community text,p_chat bigint,p_evidence text,p_until timestamptz,p_interval integer default 72)
returns void language plpgsql security definer set search_path='' as $$
begin
 if not sam_private.is_admin() then raise exception 'Forbidden'; end if;
 if p_chat is null or p_chat>=0 or p_evidence is null or btrim(p_evidence)='' or p_until is null or p_until<=now() or p_interval is null or p_interval<72 then raise exception 'Invalid permission'; end if;
 perform pg_advisory_xact_lock(hashtextextended('sam_marketing',0));
 if exists(select 1 from public.sam_publication_log where community_id=p_community and state in ('attempted','needs_review')) then raise exception 'Unresolved attempt';end if;
 update public.sam_publication_log set state='cancelled' where community_id=p_community and state='queued';
 update public.sam_communities set review_status='approved',free_confirmed=true,approval_expires_at=p_until where id=p_community;
 if not found then raise exception 'Unknown community';end if;
 insert into sam_private.marketing_destinations(community_id,chat_id,approval_reference,minimum_interval_hours,approved_by)
 values(p_community,p_chat,p_evidence,p_interval,auth.uid())
 on conflict(community_id) do update set chat_id=excluded.chat_id,approval_reference=excluded.approval_reference,minimum_interval_hours=excluded.minimum_interval_hours,approved_by=excluded.approved_by,updated_at=now();
end $$;
create function public.sam_marketing_revoke(p_community text) returns void language plpgsql security definer set search_path='' as $$
begin
 if not sam_private.is_admin() then raise exception 'Forbidden';end if;
 perform pg_advisory_xact_lock(hashtextextended('sam_marketing',0));
 update public.sam_communities set review_status='declined',free_confirmed=false,approval_expires_at=null where id=p_community;
 update public.sam_publication_log set state='cancelled' where community_id=p_community and state='queued';
end $$;
create function public.sam_marketing_schedule(p_request uuid,p_community text,p_campaign text,p_body text,p_when timestamptz,p_photo text default null)
returns uuid language plpgsql security definer set search_path='' as $$
declare jid uuid; expiry timestamptz;
begin
 if not sam_private.is_admin() then raise exception 'Forbidden';end if;
 if p_request is null or p_campaign is null or char_length(p_campaign) not between 1 and 100 or p_body is null or char_length(p_body) not between 1 and 4096 or p_when is null then raise exception 'Invalid job';end if;
 if p_photo is not null and (char_length(p_body)>1024 or p_photo !~ '^[A-Za-z0-9_-]{1,500}$') then raise exception 'Invalid photo or caption';end if;
 perform pg_advisory_xact_lock(hashtextextended('sam_marketing',0));
 select id into jid from public.sam_publication_log where request_id=p_request;
 if found then
  if not exists(select 1 from public.sam_publication_log where id=jid and community_id=p_community and campaign=p_campaign and body=p_body and scheduled_at=p_when and photo_file_id is not distinct from p_photo) then raise exception 'Request key conflict';end if;
  return jid;
 end if;
 select c.approval_expires_at into expiry from public.sam_communities c join sam_private.marketing_destinations d on d.community_id=c.id where c.id=p_community and c.review_status='approved' and c.free_confirmed and c.approval_expires_at>now();
 if not found or p_when<now()-interval '1 minute' or p_when>=expiry then raise exception 'No valid permission or schedule';end if;
 if exists(select 1 from public.sam_publication_log l join sam_private.marketing_destinations d on d.community_id=l.community_id where l.community_id=p_community and l.state in ('queued','attempted','sent','needs_review') and abs(extract(epoch from (coalesce(l.attempted_at,l.scheduled_at)-p_when)))<d.minimum_interval_hours*3600) then raise exception 'Posting interval';end if;
 insert into public.sam_publication_log(community_id,campaign,state,scheduled_at,body,photo_file_id,expires_at,created_by,request_id) values(p_community,p_campaign,'queued',p_when,p_body,p_photo,least(expiry,p_when+interval '6 hours'),auth.uid(),p_request) returning id into jid;
 return jid;
end $$;
-- Only a trusted worker can claim. Claim BEFORE network send; never requeue an ambiguous attempt.
create function public.sam_marketing_claim() returns jsonb language plpgsql security definer set search_path='' as $$
declare job public.sam_publication_log%rowtype; dest sam_private.marketing_destinations%rowtype;
begin
 perform pg_advisory_xact_lock(hashtextextended('sam_marketing',0));
 if not exists(select 1 from sam_private.settings where singleton and marketing_enabled) then return null;end if;
 update public.sam_publication_log set state='cancelled' where state='queued' and expires_at<=now();
 select l.* into job from public.sam_publication_log l join public.sam_communities c on c.id=l.community_id join sam_private.marketing_destinations d on d.community_id=c.id
 where l.state='queued' and l.scheduled_at<=now() and l.expires_at>now() and c.review_status='approved' and c.free_confirmed and c.approval_expires_at>now()
 and not exists(select 1 from public.sam_publication_log old where old.community_id=l.community_id and old.id<>l.id and (old.state in ('attempted','needs_review') or (old.state='sent' and old.attempted_at>now()-make_interval(hours=>d.minimum_interval_hours))))
 order by l.scheduled_at,l.id limit 1 for update of l skip locked;
 if not found then return null;end if;
 select * into dest from sam_private.marketing_destinations where community_id=job.community_id;
 update public.sam_publication_log set state='attempted',attempted_at=now() where id=job.id;
 return jsonb_build_object('id',job.id,'chat_id',dest.chat_id::text,'body',job.body,'photo_file_id',job.photo_file_id);
end $$;
create function public.sam_marketing_finish(p_id uuid,p_sent boolean,p_message bigint default null) returns void language plpgsql security definer set search_path='' as $$
begin
 if p_sent is null or (p_sent and (p_message is null or p_message<=0)) then raise exception 'Invalid result';end if;
 update public.sam_publication_log set state=case when p_sent then 'sent' else 'needs_review' end,sent_at=case when p_sent then now() end,message_id=case when p_sent then p_message end where id=p_id and state='attempted';
 if not found then raise exception 'No pending attempt';end if;
end $$;
revoke all on function public.sam_marketing_approve(text,bigint,text,timestamptz,integer),public.sam_marketing_revoke(text),public.sam_marketing_schedule(uuid,text,text,text,timestamptz,text),public.sam_marketing_claim(),public.sam_marketing_finish(uuid,boolean,bigint) from public,anon,authenticated;
grant execute on function public.sam_marketing_approve(text,bigint,text,timestamptz,integer),public.sam_marketing_revoke(text),public.sam_marketing_schedule(uuid,text,text,text,timestamptz,text) to authenticated;
grant execute on function public.sam_marketing_claim(),public.sam_marketing_finish(uuid,boolean,bigint) to service_role;
commit;
