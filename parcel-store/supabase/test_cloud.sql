\set ON_ERROR_STOP on
-- Isolated CI database only. Simulates Supabase auth identity and roles.
create role anon nologin;
create role authenticated nologin;
create role service_role nologin bypassrls;
create schema auth;
create table auth.users(id uuid primary key);
create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
grant usage on schema auth to anon,authenticated,service_role;
grant execute on function auth.uid() to anon,authenticated,service_role;
\ir migrations/202611300001_cloud_pilot.sql
\ir migrations/202611300002_marketing_queue.sql
\ir migrations/202611300003_candidate_registry.sql
\ir migrations/202611300004_private_rpc_profile.sql
\ir migrations/202611300005_recurring_publications.sql
insert into auth.users values('00000000-0000-0000-0000-000000000001'),('00000000-0000-0000-0000-000000000002'),('00000000-0000-0000-0000-000000000003');
insert into sam_private.staff values('00000000-0000-0000-0000-000000000001','admin');
insert into public.sam_products(sku,name,category,visible) values('buck','Гречка','Крупы',true),('hidden','Hidden','Крупы',false);
insert into public.sam_communities(id,name,url) values('test','Synthetic group','https://t.me/synthetic_group');
set role anon;
do $$begin
 if (select count(*) from public.sam_products)<>1 then raise exception 'catalog privacy';end if;
 begin perform public.sam_marketing_claim();raise exception 'anon claim allowed';exception when insufficient_privilege then null;end;
end$$;
reset role;
set role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
do $$begin
 if public.sam_my_role()<>'customer' then raise exception 'wrong role';end if;
 begin perform public.sam_marketing_approve('test',-100123,'synthetic',now()+interval '1 day',72);raise exception 'customer approval allowed';exception when raise_exception then if sqlerrm<>'Forbidden' then raise;end if;end;
 begin perform public.sam_submit_request('00000000-0000-0000-0000-000000000004','{"buck":1}','');raise exception 'gate allowed';exception when raise_exception then if sqlerrm<>'Requests disabled' then raise;end if;end;
 begin update public.sam_communities set review_status='approved';raise exception 'direct permission update allowed';exception when insufficient_privilege then null;end;
 begin perform public.sam_marketing_claim();raise exception 'customer claim allowed';exception when insufficient_privilege then null;end;
end$$;
reset role;
update sam_private.settings set accept_requests=true;
set role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
select public.sam_save_profile('Synthetic buyer','Hikkaduwa','test only');
select public.sam_save_profile('Updated buyer','Hikkaduwa','test only');
select public.sam_submit_request('00000000-0000-0000-0000-000000000004','{"buck":1}','');
select public.sam_submit_request('00000000-0000-0000-0000-000000000004','{"buck":1}','');
do $$begin
 if (select count(*) from public.sam_orders)<>1 or (select count(*) from public.sam_order_items)<>1 then raise exception 'duplicate or missing';end if;
 begin perform public.sam_submit_request('00000000-0000-0000-0000-000000000004','{"buck":2}','');raise exception 'key conflict allowed';exception when raise_exception then if sqlerrm<>'Request key conflict' then raise;end if;end;
end$$;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000003',false);
do $$begin
 if exists(select 1 from public.sam_profiles) or exists(select 1 from public.sam_orders) or exists(select 1 from public.sam_order_items) then raise exception 'cross-customer leak';end if;
 if exists(select 1 from public.sam_communities) then raise exception 'marketing leak';end if;
end$$;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
do $$begin
 if public.sam_my_role()<>'admin' or (select count(*) from public.sam_orders)<>1 then raise exception 'admin view';end if;
 begin perform public.sam_marketing_schedule('00000000-0000-0000-0000-000000000005','test','test','synthetic post',now());raise exception 'unapproved schedule allowed';exception when raise_exception then if sqlerrm<>'No valid permission or schedule' then raise;end if;end;
end$$;
select public.sam_marketing_approve('test',-100123,'synthetic approval',now()+interval '10 days',72);
select public.sam_marketing_schedule('00000000-0000-0000-0000-000000000005','test','test','synthetic post',now());
reset role;
set role service_role;
do $$begin if public.sam_marketing_claim() is not null then raise exception 'disabled queue claimed';end if;end$$;
reset role;
update sam_private.settings set marketing_enabled=true;
set role service_role;
do $$declare job jsonb;begin
 job=public.sam_marketing_claim();
 if job is null or job->>'chat_id'<>'-100123' then raise exception 'claim failed';end if;
 if public.sam_marketing_claim() is not null then raise exception 'duplicate claim';end if;
 perform public.sam_marketing_finish((job->>'id')::uuid,true,123);
end$$;
reset role;
set role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
do $$begin
 begin perform public.sam_marketing_schedule('00000000-0000-0000-0000-000000000006','test','test','duplicate',now());raise exception 'interval bypass';exception when raise_exception then if sqlerrm<>'Posting interval' then raise;end if;end;
end$$;
select public.sam_marketing_schedule('00000000-0000-0000-0000-000000000007','test','later','synthetic later',now()+interval '4 days');
select public.sam_marketing_revoke('test');
do $$begin
 if exists(select 1 from public.sam_publication_log where state='queued') then raise exception 'revoke did not cancel';end if;
end$$;
reset role;
\echo RLS and queue tests passed

-- Recurring campaign tests use synthetic permissions and never call Telegram.
insert into public.sam_communities(id,name,url) values('rec_test','Synthetic recurring','https://t.me/rec_test');
set role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
do $$begin
 begin perform public.sam_configure_recurring('rec_test','test','10:00',now()+interval '5 days',true);raise exception 'customer recurring allowed';exception when raise_exception then if sqlerrm<>'Forbidden' then raise;end if;end;
end$$;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
select public.sam_marketing_approve('rec_test',-100124,'synthetic recurring consent',now()+interval '10 days',72);
select public.sam_configure_recurring('rec_test','test','10:00',now()+interval '5 days',true);
reset role;
update sam_private.recurring_posts set next_at=now() where community_id='rec_test';
do $$begin
 if sam_private.enqueue_recurring()<>1 then raise exception 'recurrence not queued';end if;
 if sam_private.enqueue_recurring()<>0 then raise exception 'duplicate recurrence';end if;
end$$;
set role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
select public.sam_stop_recurring('rec_test');
do $$begin
 if exists(select 1 from public.sam_publication_log where community_id='rec_test' and state='queued') then raise exception 'stop failed';end if;
end$$;
reset role;
\echo Recurring campaign tests passed
