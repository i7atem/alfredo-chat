-- Add a presentation-only background key to community posts.
-- Existing posts remain unchanged and receive the neutral default.
alter table public.posts
  add column if not exists background_key text not null default 'none';

do $$
begin
  if not exists (
    select 1
    from pg_constraint
    where conname = 'posts_background_key_check'
      and conrelid = 'public.posts'::regclass
  ) then
    alter table public.posts
      add constraint posts_background_key_check
      check (background_key in ('none', 'gold_post', 'purple_post'));
  end if;
end
$$;
