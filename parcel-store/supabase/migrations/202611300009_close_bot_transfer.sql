begin;
revoke execute on function public.sam_accept_bot_transfer(text,text) from service_role;
commit;
