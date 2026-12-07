-- Run this once in Supabase: SQL Editor -> New query -> paste -> Run.

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  account_id text unique not null,
  first_name text not null default '',
  last_name text not null default '',
  email text not null default '',
  country text not null default '',
  balance numeric(18,2) not null default 0,
  created_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

-- Each person can read only their own row.
drop policy if exists "read own profile" on public.profiles;
create policy "read own profile" on public.profiles for select using (auth.uid() = id);

-- Each person can edit only their own name, never their balance or account id.
drop policy if exists "update own profile" on public.profiles;
create policy "update own profile" on public.profiles for update using (auth.uid() = id) with check (auth.uid() = id);
revoke update on public.profiles from anon, authenticated;
grant update (first_name, last_name) on public.profiles to authenticated;
revoke insert, delete on public.profiles from anon, authenticated;

-- New sign-ups get a profile with a unique id like HD-473187 and a balance of 0.
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare new_id text;
begin
  loop
    new_id := 'HD-' || (100000 + floor(random() * 900000))::int;
    exit when not exists (select 1 from public.profiles where account_id = new_id);
  end loop;
  insert into public.profiles (id, account_id, first_name, last_name, email, country)
  values (new.id, new_id,
          coalesce(new.raw_user_meta_data->>'first_name', ''),
          coalesce(new.raw_user_meta_data->>'last_name', ''),
          coalesce(new.email, ''),
          coalesce(new.raw_user_meta_data->>'country', ''));
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();
