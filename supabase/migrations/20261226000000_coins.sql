-- 일반인과 회원, 코인, 주문, 열람, 광고 제거, 판매 설정.
-- 회원(approved)은 상담사로, 모든 결과를 무료로 보고 기록을 남긴다.
-- 일반인(pending)은 로그인만 한 사람으로, 내 기본 결과는 무료이고 나머지는 코인으로 연다.
-- 코인이 움직이는 일은 모두 아래 함수로만 한다. 화면에서 표를 직접 바꿀 수 없다.

-- 판매 설정 (한 줄). 판매자와 계좌 정보는 관리자가 화면에서 넣으며 저장소에는 적지 않는다.
alter table public.profiles add column applied_at timestamptz; -- 상담사 회원을 신청한 때
alter table public.profiles add column no_ads boolean not null default false;

create table public.settings (
  id boolean primary key default true check (id),
  shop_open boolean not null default false,
  bank text not null default '' check (char_length(bank) <= 200),
  seller text not null default '' check (char_length(seller) <= 600),
  contact text not null default '' check (char_length(contact) <= 200),
  ad_unit text not null default '' check (ad_unit ~ '^(DAN-[A-Za-z0-9]{1,40})?$'), -- 카카오 애드핏 광고단위
  check (not shop_open or (btrim(bank) <> '' and btrim(seller) <> '' and btrim(contact) <> ''))
);
insert into public.settings default values;

create table public.packs (
  id text primary key,
  coins int not null check (coins >= 0), -- 0이면 광고 제거
  bonus int not null default 0 check (bonus >= 0),
  price int not null check (price > 0)
);
insert into public.packs values ('c5', 5, 0, 4500), ('c10', 10, 0, 8500), ('c15', 15, 0, 12000), ('c20', 20, 2, 16000), ('noads', 0, 0, 10000);

create table public.wallets (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  balance int not null default 0 check (balance >= 0)
);
insert into public.wallets (user_id) select id from public.profiles;

create table public.orders (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references public.profiles (id) on delete set null, -- 결제 기록은 탈퇴 뒤에도 법정 기간 동안 남는다
  coins int not null, -- 0이면 광고 제거
  price int not null,
  payer text not null check (char_length(payer) between 1 and 30),
  status text not null default 'waiting' check (status in ('waiting', 'paid', 'canceled')),
  created_at timestamptz not null default now(),
  settled_at timestamptz,
  settled_by uuid references public.profiles (id) on delete set null
);
create index orders_user on public.orders (user_id, created_at desc);
create index orders_waiting on public.orders (created_at) where status = 'waiting';
create index orders_settled_by on public.orders (settled_by);

create table public.coin_log (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles (id) on delete cascade,
  delta int not null,
  memo text not null check (char_length(memo) <= 100),
  created_at timestamptz not null default now()
);
create index coin_log_user on public.coin_log (user_id, id desc);

-- 회원 본인의 생년월일. 자세한 풀이를 연 뒤에는 바꿀 수 없다.
create table public.selves (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 30),
  year smallint not null, month smallint not null, day smallint not null
);

-- 코인을 내고 연 생년월일. 한 번 열면 계속 볼 수 있다.
create table public.unlocks (
  user_id uuid not null references public.profiles (id) on delete cascade,
  year smallint not null, month smallint not null, day smallint not null,
  name text not null check (char_length(name) between 1 and 30),
  cost int not null,
  created_at timestamptz not null default now(),
  primary key (user_id, year, month, day)
);

-- 자세한 풀이 글. 유료라서 본문은 저장소에 두지 않고 데이터베이스에만 있다.
create table public.texts (
  key text primary key, -- 'n1'~'n22', '검 왕' 등
  title text not null,
  keywords text not null default '',
  nature text not null default '',
  strength text not null default '',
  care text not null default '',
  advice text not null default ''
);

alter table public.settings enable row level security;
alter table public.packs enable row level security;
alter table public.wallets enable row level security;
alter table public.orders enable row level security;
alter table public.coin_log enable row level security;
alter table public.selves enable row level security;
alter table public.unlocks enable row level security;
alter table public.texts enable row level security;
revoke all on public.settings, public.packs, public.wallets, public.orders, public.coin_log,
  public.selves, public.unlocks, public.texts from anon, authenticated;

grant select (id, shop_open, seller, contact, ad_unit) on public.settings to anon;
grant select on public.settings, public.packs, public.wallets, public.orders, public.coin_log,
  public.selves, public.unlocks, public.texts to authenticated;
grant select on public.packs to anon;
grant update (shop_open, bank, seller, contact, ad_unit) on public.settings to authenticated;
grant update (title, keywords, nature, strength, care, advice) on public.texts to authenticated;

create policy "누구나 설정 조회" on public.settings for select to anon, authenticated using (true);
create policy "관리자가 설정 변경" on public.settings for update to authenticated
  using ((select private.is_admin())) with check ((select private.is_admin()));
create policy "누구나 상품 조회" on public.packs for select to anon, authenticated using (true);
create policy "본인 또는 관리자가 잔액 조회" on public.wallets for select to authenticated
  using (user_id = (select auth.uid()) or (select private.is_admin()));
create policy "본인 또는 관리자가 주문 조회" on public.orders for select to authenticated
  using (user_id = (select auth.uid()) or (select private.is_admin()));
create policy "본인 또는 관리자가 코인 내역 조회" on public.coin_log for select to authenticated
  using (user_id = (select auth.uid()) or (select private.is_admin()));
create policy "본인 생년월일 조회" on public.selves for select to authenticated using (user_id = (select auth.uid()));
create policy "본인 열람 조회" on public.unlocks for select to authenticated using (user_id = (select auth.uid()));
create policy "관리자가 풀이 글 조회" on public.texts for select to authenticated using ((select private.is_admin()));
create policy "관리자가 풀이 글 수정" on public.texts for update to authenticated
  using ((select private.is_admin())) with check ((select private.is_admin()));

create or replace function private.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, email, name)
  values (new.id, coalesce(new.email, ''), left(coalesce(new.raw_user_meta_data ->> 'name', ''), 30));
  insert into public.wallets (user_id) values (new.id);
  return new;
end $$;

create function private.need_user() returns uuid
language plpgsql stable security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.profiles where id = auth.uid() and status <> 'blocked') then raise exception 'not_user'; end if;
  return auth.uid();
end $$;
create function private.need_admin() returns uuid
language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.is_admin() then raise exception 'not_admin'; end if;
  return auth.uid();
end $$;

create function private.move_coins(who uuid, amount int, why text) returns int
language plpgsql security definer set search_path = '' as $$
declare left_over int;
begin
  update public.wallets set balance = balance + amount
    where user_id = who and balance + amount >= 0 returning balance into left_over;
  if not found then raise exception 'no_coins'; end if;
  insert into public.coin_log (user_id, delta, memo) values (who, amount, why);
  return left_over;
end $$;

-- 탄생수와 별자리. index.html의 계산과 같은 규칙이다.
create function private.birth_number(source text) returns int
language sql immutable set search_path = '' as $$
  with s as (select sum(c::int)::int v from regexp_split_to_table(source, '') c)
  select case when v >= 23 then (select sum(c::int)::int from regexp_split_to_table(v::text, '') c) else v end from s;
$$;
create function private.court(m int, d int) returns text
language sql immutable set search_path = '' as $$
  select coalesce((select t.card from (values
    (120, '검 왕'), (219, '컵 기사'), (321, '지팡이 여왕'), (420, '동전 왕'), (521, '검 기사'), (621, '컵 여왕'),
    (723, '지팡이 왕'), (823, '동전 기사'), (923, '검 여왕'), (1023, '컵 왕'), (1122, '지팡이 기사'), (1222, '동전 여왕')
  ) t(start, card) where t.start <= m * 100 + d order by t.start desc limit 1), '동전 여왕');
$$;
create function private.reading(y int, m int, d int) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'numbers', (select jsonb_agg(jsonb_build_object('value', v) || coalesce(to_jsonb(t) - 'key', '{}') order by o)
      from unnest(array[private.birth_number((y + m + d)::text), private.birth_number(y::text || m || d),
        private.birth_number(m::text || d)]) with ordinality u(v, o)
      left join public.texts t on t.key = 'n' || v),
    'court', (select to_jsonb(t) - 'key' from public.texts t where t.key = private.court(m, d)));
$$;

-- 자세한 풀이. 회원이거나 이미 연 생년월일이면 돌려주고, 아니면 null이다.
create function public.get_reading(y int, m int, d int) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare who uuid := private.need_user();
begin
  if private.is_approved() or exists (select 1 from public.unlocks u
    where u.user_id = who and u.year = y and u.month = m and u.day = d) then
    return private.reading(y, m, d);
  end if;
  return null;
end $$;

-- 코인을 내고 연다. 내 생년월일은 1코인, 다른 사람은 2코인. 이미 연 것은 다시 받지 않는다.
-- expected는 화면이 보여준 값이다. 실제 값과 다르면 받지 않는다.
create function public.unlock(y int, m int, d int, who_name text, expected int) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare who uuid := private.need_user(); price int; mine boolean;
begin
  if private.is_approved() then return private.reading(y, m, d); end if;
  perform make_date(y, m, d);
  perform 1 from public.wallets where user_id = who for update; -- 두 번 눌러도 한 번만 받는다
  if not exists (select 1 from public.unlocks u where u.user_id = who and u.year = y and u.month = m and u.day = d) then
    mine := exists (select 1 from public.selves s where s.user_id = who and s.year = y and s.month = m and s.day = d);
    price := case when mine then 1 else 2 end;
    if price is distinct from expected then raise exception 'price_changed'; end if;
    perform private.move_coins(who, -price, case when mine then '내 자세한 풀이' else '다른 사람 결과' end);
    insert into public.unlocks (user_id, year, month, day, name, cost) values (who, y, m, d, btrim(who_name), price);
  end if;
  return private.reading(y, m, d);
end $$;

create function public.save_self(new_name text, y int, m int, d int) returns void
language plpgsql security definer set search_path = '' as $$
declare who uuid := private.need_user();
begin
  perform make_date(y, m, d);
  perform 1 from public.wallets where user_id = who for update;
  if exists (select 1 from public.selves s join public.unlocks u using (user_id, year, month, day) where s.user_id = who) then
    raise exception 'self_locked';
  end if;
  insert into public.selves values (who, btrim(new_name), y, m, d)
  on conflict (user_id) do update set name = excluded.name, year = excluded.year, month = excluded.month, day = excluded.day;
end $$;

create function public.create_order(pack text, payer_name text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare who uuid := private.need_user(); made uuid;
begin
  if not (select shop_open from public.settings) then raise exception 'shop_closed'; end if;
  if pack = 'noads' and ((select ad_unit = '' from public.settings) or (select no_ads from public.profiles where id = who)) then
    raise exception 'no_need';
  end if;
  if pack <> 'noads' and private.is_approved() then raise exception 'no_need'; end if;
  perform 1 from public.wallets where user_id = who for update;
  if (select count(*) from public.orders where user_id = who and status = 'waiting') >= 3 then raise exception 'too_many'; end if;
  insert into public.orders (user_id, coins, price, payer)
    select who, p.coins + p.bonus, p.price, btrim(payer_name) from public.packs p where p.id = pack returning id into made;
  if made is null then raise exception 'no_pack'; end if;
  return made;
end $$;
create function public.cancel_order(target uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  update public.orders set status = 'canceled', settled_at = now()
    where id = target and status = 'waiting' and user_id = auth.uid();
  if not found then raise exception 'already_settled'; end if;
end $$;

-- 관리자: 입금 확인 또는 취소. 한 주문은 한 번만 처리된다.
create function public.settle_order(target uuid, paid boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare boss uuid := private.need_admin(); o public.orders;
begin
  update public.orders set status = case when paid then 'paid' else 'canceled' end, settled_at = now(), settled_by = boss
    where id = target and status = 'waiting' and user_id is not null returning * into o;
  if not found then raise exception 'already_settled'; end if;
  if not paid then return; end if;
  if o.coins = 0 then update public.profiles set no_ads = true where id = o.user_id;
  else perform private.move_coins(o.user_id, o.coins, '코인 충전');
  end if;
end $$;
-- 관리자: 선물, 환불처럼 직접 넣고 빼기
create function public.adjust_coins(target uuid, amount int, why text) returns int
language plpgsql security definer set search_path = '' as $$
begin
  perform private.need_admin();
  if amount = 0 or abs(amount) > 1000 or btrim(coalesce(why, '')) = '' then raise exception 'bad_input'; end if;
  return private.move_coins(target, amount, btrim(why));
end $$;

-- 상담사 회원 신청. 관리자가 승인하면 회원이 된다.
create function public.apply_member() returns void
language plpgsql security definer set search_path = '' as $$
begin
  update public.profiles set applied_at = now() where id = auth.uid() and status = 'pending' and applied_at is null;
end $$;

-- 탈퇴: 회원 정보, 기록, 코인, 열람을 모두 지운다. 관리자는 먼저 관리자에서 빠져야 한다.
create function public.leave() returns void
language plpgsql security definer set search_path = '' as $$
declare who uuid := auth.uid();
begin
  if who is null or private.is_admin() then raise exception 'not_allowed'; end if;
  if exists (select 1 from public.orders where user_id = who and status = 'waiting') then raise exception 'order_waiting'; end if;
  delete from auth.users where id = who;
end $$;

revoke all on all functions in schema private from public, anon;
revoke all on function public.get_reading(int, int, int), public.unlock(int, int, int, text, int),
  public.save_self(text, int, int, int), public.create_order(text, text), public.cancel_order(uuid),
  public.settle_order(uuid, boolean), public.adjust_coins(uuid, int, text), public.apply_member(), public.leave() from public, anon;
grant execute on function public.get_reading(int, int, int), public.unlock(int, int, int, text, int),
  public.save_self(text, int, int, int), public.create_order(text, text), public.cancel_order(uuid),
  public.settle_order(uuid, boolean), public.adjust_coins(uuid, int, text), public.apply_member(), public.leave() to authenticated;

-- 알림은 로그인할 때가 아니라 회원 신청과 주문이 들어올 때 보낸다.
drop trigger on_profile_pending on public.profiles;
create trigger on_member_applied after update of applied_at on public.profiles
  for each row when (old.applied_at is null and new.applied_at is not null) execute function private.notify_signup();
create trigger on_order_created after insert on public.orders
  for each row execute function private.notify_signup();
