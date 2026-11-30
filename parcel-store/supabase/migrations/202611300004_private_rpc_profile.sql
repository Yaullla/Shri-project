-- Keep privileged implementation outside exposed REST schemas, explicit invoker wrappers.
begin;
alter function public.sam_submit_request(uuid,jsonb,text) set schema sam_private;
create function public.sam_submit_request(p_request_id uuid,p_items jsonb,p_note text default '') returns uuid language sql security invoker set search_path='' as $$ select sam_private.sam_submit_request(p_request_id,p_items,p_note) $$;
revoke all on function public.sam_submit_request(uuid,jsonb,text) from public,anon,authenticated;
grant execute on function public.sam_submit_request(uuid,jsonb,text) to authenticated;
alter function public.sam_marketing_approve(text,bigint,text,timestamptz,integer) set schema sam_private;
create function public.sam_marketing_approve(p_community text,p_chat bigint,p_evidence text,p_until timestamptz,p_interval integer default 72) returns void language sql security invoker set search_path='' as $$ select sam_private.sam_marketing_approve(p_community,p_chat,p_evidence,p_until,p_interval) $$;
revoke all on function public.sam_marketing_approve(text,bigint,text,timestamptz,integer) from public,anon,authenticated;
grant execute on function public.sam_marketing_approve(text,bigint,text,timestamptz,integer) to authenticated;
alter function public.sam_marketing_revoke(text) set schema sam_private;
create function public.sam_marketing_revoke(p_community text) returns void language sql security invoker set search_path='' as $$ select sam_private.sam_marketing_revoke(p_community) $$;
revoke all on function public.sam_marketing_revoke(text) from public,anon,authenticated;
grant execute on function public.sam_marketing_revoke(text) to authenticated;
alter function public.sam_marketing_schedule(uuid,text,text,text,timestamptz,text) set schema sam_private;
create function public.sam_marketing_schedule(p_request uuid,p_community text,p_campaign text,p_body text,p_when timestamptz,p_photo text default null) returns uuid language sql security invoker set search_path='' as $$ select sam_private.sam_marketing_schedule(p_request,p_community,p_campaign,p_body,p_when,p_photo) $$;
revoke all on function public.sam_marketing_schedule(uuid,text,text,text,timestamptz,text) from public,anon,authenticated;
grant execute on function public.sam_marketing_schedule(uuid,text,text,text,timestamptz,text) to authenticated;
-- Profile upsert uses a fixed owner; never accepts a user ID from the client.
create function public.sam_save_profile(p_name text,p_city text,p_contact text)
returns void language plpgsql security invoker set search_path='' as $$
begin
 if auth.uid() is null then raise exception 'Authentication required';end if;
 if p_name is null or char_length(p_name)>100 or p_city is null or char_length(p_city)>100 or p_contact is null or char_length(p_contact)>120 then raise exception 'Invalid profile';end if;
 update public.sam_profiles set display_name=p_name,city=p_city,contact=p_contact where user_id=auth.uid();
 if not found then
   insert into public.sam_profiles(display_name,city,contact) values(p_name,p_city,p_contact);
 end if;
end $$;
revoke all on function public.sam_save_profile(text,text,text) from public,anon,authenticated;
grant execute on function public.sam_save_profile(text,text,text) to authenticated;
commit;
