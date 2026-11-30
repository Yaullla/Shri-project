begin;
create table sam_private.worker_health(singleton boolean primary key default true check(singleton), state text not null default 'not_checked' check(state in ('not_checked','ready','bot_secret_missing','bot_identity','telegram_unavailable')), checked_at timestamptz);
insert into sam_private.worker_health(singleton) values(true);
alter table sam_private.worker_health enable row level security;
revoke all on sam_private.worker_health from public,anon,authenticated;
create function public.sam_worker_report(p_state text) returns void language sql security definer set search_path='' as $$update sam_private.worker_health set state=p_state,checked_at=now() where singleton$$;
revoke all on function public.sam_worker_report(text) from public,anon,authenticated;
grant execute on function public.sam_worker_report(text) to service_role;
create function sam_private.marketing_runtime() returns jsonb language plpgsql security definer set search_path='' as $$
begin
 if not sam_private.is_admin() then raise exception 'Forbidden';end if;
 return (select jsonb_build_object('enabled',s.marketing_enabled,'worker_state',h.state,'checked_at',h.checked_at,'ready',h.state='ready' and h.checked_at>now()-interval '30 minutes') from sam_private.settings s cross join sam_private.worker_health h where s.singleton and h.singleton);
end $$;
create function public.sam_marketing_runtime() returns jsonb language sql security invoker set search_path='' as $$select sam_private.marketing_runtime()$$;
create function sam_private.set_marketing_enabled(p_enabled boolean) returns void language plpgsql security definer set search_path='' as $$
begin
 if not sam_private.is_admin() then raise exception 'Forbidden';end if;
 if p_enabled is null then raise exception 'Invalid setting';end if;
 perform pg_advisory_xact_lock(hashtextextended('sam_marketing',0));
 if p_enabled and not exists(select 1 from sam_private.worker_health where singleton and state='ready' and checked_at>now()-interval '30 minutes') then raise exception 'Worker not ready';end if;
 update sam_private.settings set marketing_enabled=p_enabled where singleton;
 if not p_enabled then update public.sam_publication_log set state='cancelled' where state='queued';end if;
end $$;
create function public.sam_set_marketing_enabled(p_enabled boolean) returns void language sql security invoker set search_path='' as $$select sam_private.set_marketing_enabled(p_enabled)$$;
revoke all on function sam_private.marketing_runtime(),public.sam_marketing_runtime(),sam_private.set_marketing_enabled(boolean),public.sam_set_marketing_enabled(boolean) from public,anon,authenticated;
grant execute on function sam_private.marketing_runtime(),public.sam_marketing_runtime(),sam_private.set_marketing_enabled(boolean),public.sam_set_marketing_enabled(boolean) to authenticated;
create or replace function public.sam_worker_can_send(p_id uuid,p_chat text) returns boolean language sql stable security definer set search_path='' as $$
select exists(select 1 from public.sam_publication_log l join public.sam_communities c on c.id=l.community_id join sam_private.marketing_destinations d on d.community_id=c.id join sam_private.staff s on s.user_id=l.created_by and s.role='admin' cross join sam_private.settings f where l.id=p_id and l.state='attempted' and l.expires_at>now() and c.review_status='approved' and c.free_confirmed and c.approval_expires_at>now() and d.chat_id::text=p_chat and f.singleton and f.marketing_enabled and (l.campaign<>'Recurring campaign' or exists(select 1 from sam_private.recurring_posts p where p.community_id=l.community_id and p.enabled and p.until_at>now() and p.body=l.body and p.created_by=l.created_by)))
$$;
create or replace function sam_private.marketing_tick() returns bigint language plpgsql security definer set search_path='' as $$
declare request_id bigint; due boolean;
begin
 perform sam_private.enqueue_recurring();
 select s.marketing_enabled and exists(select 1 from public.sam_publication_log where state='queued' and scheduled_at<=now() and expires_at>now()) into due from sam_private.settings s where singleton;
 if not due and exists(select 1 from sam_private.worker_health where singleton and checked_at>now()-interval '15 minutes') then return null;end if;
 select net.http_post(url:='https://dhjgdryhfzlmfobaievm.supabase.co/functions/v1/sam-marketing-worker',headers:=jsonb_build_object('Content-Type','application/json','X-Sam-Worker',(select secret from sam_private.worker_secret where singleton)),body:='{}'::jsonb,timeout_milliseconds:=90000) into request_id;
 return request_id;
end $$;
commit;
