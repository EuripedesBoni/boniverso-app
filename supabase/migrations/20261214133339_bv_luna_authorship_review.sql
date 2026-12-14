set local lock_timeout = '3s';

-- This column belongs to the existing private teacher draft, never the student submission.
alter table public.ai_review_drafts add column authorship_review jsonb;
alter table public.ai_review_drafts add constraint bv_luna_authorship_review_shape
check (authorship_review is null or (
  jsonb_typeof(authorship_review) = 'object'
  and authorship_review->>'source' in ('text','pdf')
  and authorship_review->>'status' in ('review','no_markers','unavailable')
  and jsonb_typeof(authorship_review->'signals') = 'array'
) is true);
