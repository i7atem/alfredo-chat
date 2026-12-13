alter table public.rooms
  add column if not exists background_key text not null default 'aurora';

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'rooms_background_key_allowed'
      and conrelid = 'public.rooms'::regclass
  ) then
    alter table public.rooms
      add constraint rooms_background_key_allowed
      check (background_key in (
        'aurora','mountains','night_sky','ocean','forest',
        'desert','city','purple','lake','galaxy'
      ));
  end if;
end $$;
