-- MisFrame v0.3.2: unlock all 15 creatures. Apply after v0.3.1.
-- Existing rooms, players, saved scenes, and policies are unchanged.
begin;
create or replace function public.mf_update(p_room text,p_token uuid,p_avatar int,p_ready boolean)
returns void language sql security definer set search_path='' as $$
  update public.mf_players set avatar=greatest(0,least(14,p_avatar)),ready=p_ready
  where room=p_room and token=p_token
$$;
commit;
