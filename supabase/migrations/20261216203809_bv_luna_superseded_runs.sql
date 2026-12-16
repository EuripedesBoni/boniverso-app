create table private.bv_luna_superseded_runs (
  submission_id uuid not null references public.submissions(id) on delete cascade,
  replacement_profile text not null,
  archived_at timestamptz not null default clock_timestamp(),
  previous_draft jsonb not null,
  previous_attempt jsonb not null,
  previous_snapshot jsonb,
  primary key (submission_id,replacement_profile)
);
alter table private.bv_luna_superseded_runs enable row level security;
revoke all on table private.bv_luna_superseded_runs from public,anon,authenticated,service_role;
