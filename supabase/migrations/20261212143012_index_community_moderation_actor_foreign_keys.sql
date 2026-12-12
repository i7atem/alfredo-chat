create index if not exists posts_moderated_by_idx on public.posts(moderated_by);
create index if not exists post_comments_moderated_by_idx on public.post_comments(moderated_by);