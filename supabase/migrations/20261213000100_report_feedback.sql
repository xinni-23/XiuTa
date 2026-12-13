begin;

create table public.report_feedback (
  report_id uuid primary key references public.facility_reports(id) on delete cascade,
  rating smallint not null check (rating between 1 and 5),
  comment text check (char_length(comment) <= 1000)
);

alter table public.report_feedback enable row level security;
revoke all on public.report_feedback from public, anon, authenticated, service_role;
grant select on public.report_feedback to authenticated;
grant insert (report_id, rating, comment) on public.report_feedback to authenticated;

create policy report_feedback_read on public.report_feedback
for select to authenticated
using (
  exists (
    select 1 from public.profiles p
    where p.id = (select auth.uid()) and p.is_active
      and (
        p.role = 'admin'
        or (p.role in ('student', 'staff') and exists (
          select 1 from public.facility_reports r
          where r.id = report_feedback.report_id and r.reporter_id = p.id
        ))
      )
  )
);

create policy report_feedback_submit on public.report_feedback
for insert to authenticated
with check (
  exists (
    select 1 from public.profiles p
    join public.facility_reports r on r.reporter_id = p.id
    where p.id = (select auth.uid()) and p.is_active
      and p.role in ('student', 'staff')
      and r.id = report_feedback.report_id and r.status = 'completed'
  )
);

commit;
