-- Advisory AI triage for the moderator queue. Rows are written only by the `assess-content` Edge
-- Function (service role). They never change a status: publication still requires moderate_place()
-- or moderate_place_post() by a human moderator. English content only for now; anything else is
-- recorded as 'unsupported_language' with no risk.

create table public.moderation_assessments (
  id uuid primary key default gen_random_uuid(),
  target_type text not null check (target_type in ('place', 'place_post', 'review')),
  target_id uuid not null,
  outcome text not null check (outcome in ('assessed', 'unsupported_language', 'failed')),
  risk text check (risk in ('low', 'medium', 'high')),
  categories text[] not null default '{}',
  reason text check (char_length(reason) <= 500),
  model text not null,
  created_at timestamptz not null default now(),
  unique (target_type, target_id),
  -- A risk exists only when the content was actually assessed.
  check ((outcome = 'assessed') = (risk is not null))
);
create index moderation_assessments_created_idx on public.moderation_assessments (created_at desc);

alter table public.moderation_assessments enable row level security;

-- Moderators read; nobody writes through the API. The service role bypasses RLS.
create policy "moderators read assessments" on public.moderation_assessments for select to authenticated
  using (public.is_moderator());

revoke all on public.moderation_assessments from anon, authenticated;
grant select on public.moderation_assessments to authenticated;
