-- Increase custom scene allowance for artwork; no data deleted.
begin;
create or replace function public.mf3_begin(p_room text,p_host uuid,p_scene jsonb,p_mode text,p_voice text,p_countdown integer) returns void language plpgsql security definer set search_path='' as $$
declare r public.mf_rooms; ps uuid[]; pn text[]; roles jsonb[]; voices jsonb[]; priority jsonb[]; role jsonb; n int; nc int; nr int; nv int; i int; j int; v int; next_round int; f jsonb;
begin
 select * into r from public.mf_rooms where code=p_room and host=p_host for update;
 if not found then raise exception 'Host only'; end if;
 if r.phase not in ('lobby','test','premiere') then raise exception 'Round already active'; end if;
 if p_mode is null or p_mode not in ('sync','theater') or p_voice is null or p_voice not in ('high','low') or p_countdown is null or p_countdown not between 3 and 20 then raise exception 'Invalid settings'; end if;
 if p_scene is null or octet_length(p_scene::text)>2000000 or jsonb_typeof(p_scene->'roles') is distinct from 'array' then raise exception 'Invalid scene'; end if;
 nr:=jsonb_array_length(p_scene->'roles'); if nr not between 1 and 12 then raise exception 'Use 1–12 roles'; end if;
 if coalesce(p_scene->>'duration','') !~ '^[0-9]+(\.[0-9]+)?$' or (p_scene->>'duration')::numeric not between 2 and 60 then raise exception 'Scene duration must be 2–60 seconds'; end if;
 for role in select value from jsonb_array_elements(p_scene->'roles') loop
  if coalesce(role->>'id','') !~ '^[A-Za-z0-9_-]{1,64}$' or length(btrim(coalesce(role->>'name',''))) not between 1 and 100 or length(btrim(coalesce(role->>'context',''))) not between 1 and 1000 or coalesce(role->>'kind','') not in ('character','voice') then raise exception 'Every role needs a valid name and context'; end if;
  if role->>'kind'='character' then
   if jsonb_typeof(role->'frames') is distinct from 'array' then raise exception 'A character needs drawing prompts'; end if;
   if jsonb_array_length(role->'frames') not between 1 and 8 then raise exception 'Use 1–8 frames per character'; end if;
   for f in select value from jsonb_array_elements(role->'frames') loop if jsonb_typeof(f) is distinct from 'string' or length(btrim(f#>>'{}')) not between 1 and 500 then raise exception 'Invalid frame prompt'; end if; end loop;
  end if;
 end loop;
 if (select count(distinct x->>'id') from jsonb_array_elements(p_scene->'roles') x)<>nr then raise exception 'Duplicate role ID'; end if;
 select array_agg(id order by k),array_agg(name order by k) into ps,pn from (select id,name,random() k from public.mf_players where room=p_room) q;
 n:=coalesce(array_length(ps,1),0); if n=0 or exists(select 1 from public.mf_players where room=p_room and not ready) then raise exception 'Everyone must be ready'; end if;
 select array_agg(x order by case when x->>'kind'='character' then 0 else 1 end,ord) into roles from jsonb_array_elements(p_scene->'roles') with ordinality q(x,ord);
 select count(*) filter(where x->>'kind'='character'),count(*) filter(where x->>'kind'='voice'),array_agg(x order by ord) filter(where x->>'kind'='voice') into nc,nv,voices from jsonb_array_elements(p_scene->'roles') with ordinality q(x,ord);
 if nc<1 then raise exception 'At least one character is required'; end if;
 -- A creator-defined ordered list is optional. Unranked characters are shuffled.
 select array_agg(x order by case when p_voice='high' and x->>'kind'='voice' then 0 when p_voice='low' and x->>'kind'='voice' then 2 else 1 end,
  coalesce((select min(o) from jsonb_array_elements_text(case when jsonb_typeof(p_scene->'priority')='array' then p_scene->'priority' else '[]'::jsonb end) with ordinality a(id,o) where id=x->>'id'),9999), random()) into priority from unnest(roles) x;
 next_round:=r.round_no+1;
 insert into public.mf3_rounds(room,round_no,scene,mode,voice_priority,countdown) values(p_room,next_round,p_scene,p_mode,p_voice,p_countdown);
 -- Original cast: characters first, then separate voices. Round-robin when the cast exceeds player count.
 for i in 1..nr loop
  role:=roles[i]; j:=(i-1)%n+1;
  insert into public.mf3_tasks(room,round_no,player,player_name,role_id,variant) values(p_room,next_round,ps[j],pn[j],role->>'id',0);
 end loop;
 -- Excess players get an alternate of the most significant roles, cycling through the ranked cast.
 if n>nr then for i in nr+1..n loop
  role:=priority[(i-nr-1)%nr+1]; select coalesce(max(variant),-1)+1 into v from public.mf3_tasks where room=p_room and round_no=next_round and role_id=role->>'id';
  insert into public.mf3_tasks(room,round_no,player,player_name,role_id,variant) values(p_room,next_round,ps[i],pn[i],role->>'id',v);
 end loop; end if;
 -- If everyone is a character artist, also give each a voice when voice roles exist.
 if n<=nc and nv>0 then for j in 1..n loop
  if not exists(select 1 from public.mf3_tasks t where t.room=p_room and t.round_no=next_round and t.player=ps[j] and t.role_id in (select x->>'id' from unnest(voices) x)) then
   role:=voices[(j-1)%nv+1]; select coalesce(max(variant),-1)+1 into v from public.mf3_tasks where room=p_room and round_no=next_round and role_id=role->>'id';
   insert into public.mf3_tasks(room,round_no,player,player_name,role_id,variant) values(p_room,next_round,ps[j],pn[j],role->>'id',v);
  end if;
 end loop; end if;
 update public.mf_rooms set round_no=next_round,phase='create' where code=p_room;
end $$;

commit;
