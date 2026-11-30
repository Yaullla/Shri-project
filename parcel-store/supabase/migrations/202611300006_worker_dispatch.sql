begin;
create table sam_private.worker_secret(singleton boolean primary key default true check(singleton), secret text not null);
insert into sam_private.worker_secret(singleton,secret) values(true,replace(gen_random_uuid()::text||gen_random_uuid()::text,'-',''));
alter table sam_private.worker_secret enable row level security;
revoke all on sam_private.worker_secret from public,anon,authenticated;
create function public.sam_worker_auth(p_secret text) returns boolean language sql stable security definer set search_path='' as $$ select coalesce((select secret=p_secret from sam_private.worker_secret where singleton),false) $$;
revoke all on function public.sam_worker_auth(text) from public,anon,authenticated;
grant execute on function public.sam_worker_auth(text) to service_role;
create function public.sam_worker_can_send(p_id uuid,p_chat text) returns boolean language sql stable security definer set search_path='' as $$
select exists(select 1 from public.sam_publication_log l join public.sam_communities c on c.id=l.community_id join sam_private.marketing_destinations d on d.community_id=c.id join sam_private.staff s on s.user_id=l.created_by and s.role='admin' cross join sam_private.settings f where l.id=p_id and l.state='attempted' and l.expires_at>now() and c.review_status='approved' and c.free_confirmed and c.approval_expires_at>now() and d.chat_id::text=p_chat and f.singleton and f.marketing_enabled)
$$;
revoke all on function public.sam_worker_can_send(uuid,text) from public,anon,authenticated;
grant execute on function public.sam_worker_can_send(uuid,text) to service_role;
create function sam_private.marketing_tick() returns bigint language plpgsql security definer set search_path='' as $$
declare request_id bigint;
begin
 perform sam_private.enqueue_recurring();
 if not exists(select 1 from sam_private.settings where singleton and marketing_enabled) then return null;end if;
 if not exists(select 1 from public.sam_publication_log where state='queued' and scheduled_at<=now() and expires_at>now()) then return null;end if;
 select net.http_post(url:='https://dhjgdryhfzlmfobaievm.supabase.co/functions/v1/sam-marketing-worker',headers:=jsonb_build_object('Content-Type','application/json','X-Sam-Worker',(select secret from sam_private.worker_secret where singleton)),body:='{}'::jsonb,timeout_milliseconds:=90000) into request_id;
 return request_id;
end $$;
revoke all on function sam_private.marketing_tick() from public,anon,authenticated;
-- Network queue can contain the private worker header; never expose it to browser roles.
revoke all on net.http_request_queue,net._http_response from public,anon,authenticated;
commit;
