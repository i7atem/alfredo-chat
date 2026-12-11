-- Allow authenticated users to update only their own profile frame.
-- Row ownership remains enforced by the existing profiles RLS policies.
grant update (profile_frame) on public.profiles to authenticated;
