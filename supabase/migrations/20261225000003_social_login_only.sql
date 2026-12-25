-- 새 회원은 구글이나 카카오로만 들어온다. 이메일과 비밀번호로 가입하는 요청은 서버에서 거절한다.
create function private.require_social_signup() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if coalesce(new.raw_app_meta_data ->> 'provider', '') not in ('google', 'kakao') then
    raise exception 'social login only';
  end if;
  return new;
end $$;
revoke all on function private.require_social_signup() from public;
create trigger on_auth_user_require_social before insert on auth.users
  for each row execute function private.require_social_signup();
