grant update (name, job, year, month, day) on public.records to authenticated;
create policy "승인된 본인 기록 수정" on public.records for update to authenticated
  using (user_id = (select auth.uid()) and (select private.is_approved()))
  with check (user_id = (select auth.uid()) and (select private.is_approved()));
