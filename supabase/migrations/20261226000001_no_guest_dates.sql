-- 내 생년월일은 한 번만 고칠 수 있다. 계속 바꿔 가며 무료 결과를 보는 것을 막는다.
alter table public.selves add column changed boolean not null default false;

create or replace function public.save_self(new_name text, y int, m int, d int) returns void
language plpgsql security definer set search_path = '' as $$
declare who uuid := private.need_user(); old public.selves; moved boolean;
begin
  perform make_date(y, m, d);
  perform 1 from public.wallets where user_id = who for update;
  if exists (select 1 from public.selves s join public.unlocks u using (user_id, year, month, day) where s.user_id = who) then
    raise exception 'self_locked';
  end if;
  select * into old from public.selves where user_id = who;
  moved := old.user_id is not null and (old.year, old.month, old.day) is distinct from (y::smallint, m::smallint, d::smallint);
  if moved and old.changed then raise exception 'self_locked'; end if;
  insert into public.selves (user_id, name, year, month, day) values (who, btrim(new_name), y, m, d)
  on conflict (user_id) do update set name = excluded.name, year = excluded.year, month = excluded.month, day = excluded.day,
    changed = public.selves.changed or moved;
end $$;

-- 별자리 날짜를 공감타로 표에 맞춘다. index.html의 SIGNS와 같아야 한다.
create or replace function private.court(m int, d int) returns text
language sql immutable set search_path = '' as $$
  select coalesce((select t.card from (values
    (120, '검 왕'), (219, '컵 기사'), (321, '지팡이 여왕'), (420, '동전 왕'), (521, '검 기사'), (622, '컵 여왕'),
    (723, '지팡이 왕'), (823, '동전 기사'), (924, '검 여왕'), (1023, '컵 왕'), (1123, '지팡이 기사'), (1225, '동전 여왕')
  ) t(start, card) where t.start <= m * 100 + d order by t.start desc limit 1), '동전 여왕');
$$;
