begin;
create table sam_private.recurring_posts (
 community_id text primary key references public.sam_communities(id),
 body text not null check(char_length(body) between 1 and 4096),
 local_time time not null,
 until_at timestamptz not null,
 next_at timestamptz not null,
 enabled boolean not null default true,
 created_by uuid not null references auth.users(id)
);
alter table sam_private.recurring_posts enable row level security;
revoke all on sam_private.recurring_posts from public,anon,authenticated;
create function sam_private.configure_recurring(p_community text,p_body text,p_time time,p_until timestamptz,p_confirm boolean)
returns void language plpgsql security definer set search_path='' as $$
declare expiry timestamptz; next_run timestamptz;
begin
 if not sam_private.is_admin() then raise exception 'Forbidden';end if;
 if p_confirm is distinct from true or p_body is null or char_length(p_body) not between 1 and 4096 or p_time is null or p_time='24:00'::time or p_until is null or p_until<=now() or p_until>now()+interval '30 days' then raise exception 'Invalid recurring permission';end if;
 perform pg_advisory_xact_lock(hashtextextended('sam_marketing',0));
 select c.approval_expires_at into expiry from public.sam_communities c join sam_private.marketing_destinations d on d.community_id=c.id where c.id=p_community and c.review_status='approved' and c.free_confirmed and c.approval_expires_at>now();
 if not found or p_until>expiry then raise exception 'No valid recurring approval';end if;
 next_run:=((now() at time zone 'Asia/Colombo')::date+p_time) at time zone 'Asia/Colombo';
 if next_run<=now() then next_run:=next_run+interval '1 day';end if;
 if next_run>=p_until then raise exception 'No publication window';end if;
 update public.sam_publication_log set state='cancelled' where community_id=p_community and state='queued' and campaign='Recurring campaign';
 insert into sam_private.recurring_posts(community_id,body,local_time,until_at,next_at,enabled,created_by) values(p_community,p_body,p_time,p_until,next_run,true,auth.uid())
 on conflict(community_id) do update set body=excluded.body,local_time=excluded.local_time,until_at=excluded.until_at,next_at=excluded.next_at,enabled=true,created_by=excluded.created_by;
end $$;
create function public.sam_configure_recurring(p_community text,p_body text,p_time time,p_until timestamptz,p_confirm boolean) returns void language sql security invoker set search_path='' as $$ select sam_private.configure_recurring(p_community,p_body,p_time,p_until,p_confirm) $$;
create function sam_private.stop_recurring(p_community text) returns void language plpgsql security definer set search_path='' as $$
begin
 if not sam_private.is_admin() then raise exception 'Forbidden';end if;
 perform pg_advisory_xact_lock(hashtextextended('sam_marketing',0));
 update sam_private.recurring_posts set enabled=false where community_id=p_community;
 update public.sam_publication_log set state='cancelled' where community_id=p_community and state='queued' and campaign='Recurring campaign';
end $$;
create function public.sam_stop_recurring(p_community text) returns void language sql security invoker set search_path='' as $$select sam_private.stop_recurring(p_community)$$;
create function sam_private.recurring_status() returns jsonb language plpgsql security definer set search_path='' as $$
begin
 if not sam_private.is_admin() then raise exception 'Forbidden';end if;
 return coalesce((select jsonb_agg(jsonb_build_object('community_id',community_id,'local_time',local_time,'until_at',until_at,'next_at',next_at,'enabled',enabled)) from sam_private.recurring_posts),'[]'::jsonb);
end $$;
create function public.sam_recurring_status() returns jsonb language sql security invoker set search_path='' as $$select sam_private.recurring_status()$$;
create function sam_private.disable_changed_permission() returns trigger language plpgsql security definer set search_path='' as $$
begin
 update sam_private.recurring_posts set enabled=false where community_id=new.id;
 update public.sam_publication_log set state='cancelled' where community_id=new.id and state='queued' and campaign='Recurring campaign';
 return new;
end $$;
create trigger sam_recurring_permission_change after update of review_status,free_confirmed,approval_expires_at on public.sam_communities for each row execute function sam_private.disable_changed_permission();
create function sam_private.enqueue_recurring() returns integer language plpgsql security definer set search_path='' as $$
declare r record; n integer:=0; t timestamptz:=now();
begin
 perform pg_advisory_xact_lock(hashtextextended('sam_marketing',0));
 update sam_private.recurring_posts p set enabled=false where enabled and (until_at<=t or not exists(select 1 from sam_private.staff s where s.user_id=p.created_by and s.role='admin') or not exists(select 1 from public.sam_communities c where c.id=p.community_id and c.review_status='approved' and c.free_confirmed and c.approval_expires_at>t));
 if not exists(select 1 from sam_private.settings where singleton and marketing_enabled) then return 0;end if;
 for r in select p.*,d.minimum_interval_hours,c.approval_expires_at from sam_private.recurring_posts p join public.sam_communities c on c.id=p.community_id join sam_private.marketing_destinations d on d.community_id=p.community_id where p.enabled and p.next_at<=t and p.until_at>t and c.review_status='approved' and c.free_confirmed and c.approval_expires_at>t order by p.community_id loop
   update sam_private.recurring_posts set next_at=((t at time zone 'Asia/Colombo')::date+1+r.local_time) at time zone 'Asia/Colombo' where community_id=r.community_id;
   if t-r.next_at>interval '15 minutes' then continue;end if;
   if exists(select 1 from public.sam_publication_log l where l.community_id=r.community_id and (l.state in ('queued','attempted','needs_review') or (l.state='sent' and coalesce(l.attempted_at,l.scheduled_at)>t-make_interval(hours=>r.minimum_interval_hours)))) then continue;end if;
   insert into public.sam_publication_log(community_id,campaign,state,scheduled_at,body,expires_at,created_by,request_id) values(r.community_id,'Recurring campaign','queued',t,r.body,least(r.until_at,r.approval_expires_at,t+interval '15 minutes'),r.created_by,gen_random_uuid());
   n:=n+1;
 end loop;
 return n;
end $$;
revoke all on function sam_private.configure_recurring(text,text,time,timestamptz,boolean),sam_private.stop_recurring(text),sam_private.recurring_status(),sam_private.disable_changed_permission(),sam_private.enqueue_recurring(),public.sam_configure_recurring(text,text,time,timestamptz,boolean),public.sam_stop_recurring(text),public.sam_recurring_status() from public,anon,authenticated;
grant execute on function sam_private.configure_recurring(text,text,time,timestamptz,boolean),sam_private.stop_recurring(text),sam_private.recurring_status(),public.sam_configure_recurring(text,text,time,timestamptz,boolean),public.sam_stop_recurring(text),public.sam_recurring_status() to authenticated;
commit;
