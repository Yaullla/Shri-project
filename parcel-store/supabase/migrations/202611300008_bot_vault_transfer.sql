begin;
-- The credential itself is stored only in encrypted Vault, never in this migration.
create table sam_private.bot_transfer (
 singleton boolean primary key default true check(singleton),
 challenge_hash bytea not null,
 expires_at timestamptz not null,
 consumed boolean not null default false
);
alter table sam_private.bot_transfer enable row level security;
revoke all on sam_private.bot_transfer from public,anon,authenticated;
create function public.sam_accept_bot_transfer(p_transfer text,p_token text) returns boolean
language plpgsql security definer set search_path='' as $$
begin
 if p_transfer is null or p_transfer !~ '^[a-f0-9]{64}$' or p_token is null or p_token !~ '^[0-9]+:[A-Za-z0-9_-]+$' then return false;end if;
 perform pg_advisory_xact_lock(hashtextextended('sam_bot_transfer',0));
 if not exists(select 1 from sam_private.bot_transfer where singleton and not consumed and expires_at>now() and challenge_hash=sha256(convert_to(p_transfer,'UTF8'))) then return false;end if;
 if exists(select 1 from vault.secrets where name='samobranka_telegram_bot_token') or exists(select 1 from sam_private.settings where marketing_enabled) then return false;end if;
 perform vault.create_secret(p_token,'samobranka_telegram_bot_token','Telegram credential for private marketing worker');
 update sam_private.bot_transfer set consumed=true where singleton;
 return true;
end $$;
create function public.sam_get_bot_token() returns text
language sql stable security definer set search_path='' as $$
 select decrypted_secret from vault.decrypted_secrets where name='samobranka_telegram_bot_token'
$$;
revoke all on function public.sam_accept_bot_transfer(text,text),public.sam_get_bot_token() from public,anon,authenticated;
grant execute on function public.sam_accept_bot_transfer(text,text),public.sam_get_bot_token() to service_role;
commit;
