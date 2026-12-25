-- 회원(승인 대기/승인/차단)과 수비학 기록.
-- 기록은 관리자를 포함해 누구도 남의 것을 볼 수 없다.

create schema private;
grant usage on schema private to authenticated;

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  email text not null,
  name text not null default '' check (char_length(name) <= 30),
  status text not null default 'pending' check (status in ('pending', 'approved', 'blocked')),
  is_admin boolean not null default false,
  created_at timestamptz not null default now()
);

create table public.records (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 30),
  job text not null default '' check (char_length(job) <= 30),
  year smallint not null check (year between 1 and 9999),
  month smallint not null check (month between 1 and 12),
  day smallint not null check (day between 1 and 31),
  created_at timestamptz not null default now()
);
create index records_user_created on public.records (user_id, created_at desc);

-- 가입하면 승인 대기 상태의 회원이 자동으로 생긴다.
create function private.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, email, name)
  values (new.id, coalesce(new.email, ''), left(coalesce(new.raw_user_meta_data ->> 'name', ''), 30));
  return new;
end $$;
revoke all on function private.handle_new_user() from public;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function private.handle_new_user();

create function private.is_approved() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles where id = (select auth.uid()) and status = 'approved');
$$;
create function private.is_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles where id = (select auth.uid()) and status = 'approved' and is_admin);
$$;
revoke all on function private.is_approved(), private.is_admin() from public;
grant execute on function private.is_approved(), private.is_admin() to authenticated;

alter table public.profiles enable row level security;
alter table public.records enable row level security;
revoke all on public.profiles, public.records from anon, authenticated;
grant select on public.profiles to authenticated;
grant update (status) on public.profiles to authenticated; -- is_admin은 화면에서 바꿀 수 없다
grant select, insert, delete on public.records to authenticated;

create policy "본인 또는 관리자가 회원 조회" on public.profiles for select to authenticated
  using (id = (select auth.uid()) or (select private.is_admin()));
create policy "관리자가 다른 회원의 상태 변경" on public.profiles for update to authenticated
  using ((select private.is_admin()) and id <> (select auth.uid()))
  with check ((select private.is_admin()) and id <> (select auth.uid()));

create policy "승인된 본인 기록 조회" on public.records for select to authenticated
  using (user_id = (select auth.uid()) and (select private.is_approved()));
create policy "승인된 본인 기록 추가" on public.records for insert to authenticated
  with check (user_id = (select auth.uid()) and (select private.is_approved()));
create policy "승인된 본인 기록 삭제" on public.records for delete to authenticated
  using (user_id = (select auth.uid()) and (select private.is_approved()));
