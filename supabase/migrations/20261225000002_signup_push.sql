create extension if not exists pg_net;

-- 알림을 켠 관리자 기기
create table public.push_subscriptions (
  endpoint text primary key check (endpoint like 'https://%' and char_length(endpoint) <= 1000),
  user_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now()
);
create index push_subscriptions_user on public.push_subscriptions (user_id);
alter table public.push_subscriptions enable row level security;
revoke all on public.push_subscriptions from anon, authenticated;
grant select, insert, delete on public.push_subscriptions to authenticated;
create policy "본인 알림 기기 조회" on public.push_subscriptions for select to authenticated
  using (user_id = (select auth.uid()));
create policy "관리자가 본인 알림 기기 추가" on public.push_subscriptions for insert to authenticated
  with check (user_id = (select auth.uid()) and (select private.is_admin()));
create policy "본인 알림 기기 삭제" on public.push_subscriptions for delete to authenticated
  using (user_id = (select auth.uid()));

-- 서명 키와 함수 호출용 암호. 값은 서버 안에서 만들어지고 화면이나 저장소에는 나오지 않는다.
create table private.push_config (
  id boolean primary key default true check (id),
  hook_secret text not null default (gen_random_uuid()::text || gen_random_uuid()::text),
  private_jwk jsonb,
  public_key text
);
alter table private.push_config enable row level security;
revoke all on private.push_config from anon, authenticated;
insert into private.push_config default values;

-- 가입 신청이 들어오면 알림 함수를 부른다. 알림이 실패해도 가입은 막지 않는다.
create function private.notify_signup() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform net.http_post(
    url := 'https://ingqlspgxwgxivdzgacg.supabase.co/functions/v1/notify-signup',
    body := '{}'::jsonb,
    headers := jsonb_build_object('Content-Type', 'application/json',
      'x-hook-secret', (select hook_secret from private.push_config)));
  return new;
exception when others then
  raise warning '가입 알림 실패: %', sqlerrm;
  return new;
end $$;
revoke all on function private.notify_signup() from public;
create trigger on_profile_pending after insert on public.profiles
  for each row when (new.status = 'pending') execute function private.notify_signup();
