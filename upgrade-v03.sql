-- MisFrame v0.3. Run in the same project AFTER v0.2. No old tables or data are deleted.
-- New endpoints use the existing room, player and host tokens.
begin;
create table if not exists public.mf3_rounds(
 room text references public.mf_rooms(code) on delete cascade,
 round_no integer not null, scene jsonb not null, mode text not null,
 voice_priority text not null, countdown integer not null,
 start_at timestamptz, revision integer not null default 0, selection jsonb,
 primary key(room,round_no)
);
create table if not exists public.mf3_tasks(
 id uuid primary key default gen_random_uuid(), room text not null, round_no integer not null,
 player uuid not null, player_name text not null, role_id text not null, variant integer not null,
 asset jsonb, foreign key(room,round_no) references public.mf3_rounds(room,round_no) on delete cascade,
 unique(room,round_no,role_id,variant)
);
alter table public.mf3_rounds enable row level security;
alter table public.mf3_tasks enable row level security;
revoke all on public.mf3_rounds,public.mf3_tasks from public,anon,authenticated;
-- Long names remain a feature, with a generous technical cap. No mid-round joins.
create or replace function public.mf_create(p_token uuid,p_host uuid,p_name text) returns text language plpgsql security definer set search_path='' as $$
declare c text; begin loop c:=upper(substr(md5(gen_random_uuid()::text),1,4)); begin insert into public.mf_rooms(code,host) values(c,p_host); exit; exception when unique_violation then end; end loop; insert into public.mf_players(room,token,name) values(c,p_token,left(coalesce(nullif(btrim(p_name),''),'Doodle'),512)); return c; end $$;
create or replace function public.mf_join(p_room text,p_token uuid,p_name text) returns void language plpgsql security definer set search_path='' as $$
declare ph text; begin select phase into ph from public.mf_rooms where code=p_room for update; if not found then raise exception 'Room not found'; end if; if ph not in ('lobby','test') then raise exception 'A movie is in progress. Ask the host to return to the lobby.'; end if; if (select count(*) from public.mf_players where room=p_room)>=8 then raise exception 'Room full (8 players in this prototype)'; end if; insert into public.mf_players(room,token,name) values(p_room,p_token,left(coalesce(nullif(btrim(p_name),''),'Doodle'),512)); end $$;
create or replace function public.mf3_begin(p_room text,p_host uuid,p_scene jsonb,p_mode text,p_voice text,p_countdown integer) returns void language plpgsql security definer set search_path='' as $$
declare r public.mf_rooms; ps uuid[]; pn text[]; roles jsonb[]; voices jsonb[]; priority jsonb[]; role jsonb; n int; nc int; nr int; nv int; i int; j int; v int; next_round int; f jsonb;
begin
 select * into r from public.mf_rooms where code=p_room and host=p_host for update;
 if not found then raise exception 'Host only'; end if;
 if r.phase not in ('lobby','test','premiere') then raise exception 'Round already active'; end if;
 if p_mode is null or p_mode not in ('sync','theater') or p_voice is null or p_voice not in ('high','low') or p_countdown is null or p_countdown not between 3 and 20 then raise exception 'Invalid settings'; end if;
 if p_scene is null or octet_length(p_scene::text)>150000 or jsonb_typeof(p_scene->'roles') is distinct from 'array' then raise exception 'Invalid scene'; end if;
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
create or replace function public.mf3_status(p_room text,p_token uuid) returns jsonb language sql security definer set search_path='' as $$
 select jsonb_build_object('phase',r.phase,'round',r.round_no,'server_ms',floor(extract(epoch from clock_timestamp())*1000),'start_ms',floor(extract(epoch from g.start_at)*1000),'revision',g.revision,'mode',g.mode,'countdown',g.countdown,'selection',g.selection,
 'total',(select count(*) from public.mf3_tasks t where t.room=r.code and t.round_no=r.round_no),
 'done',(select count(*) from public.mf3_tasks t where t.room=r.code and t.round_no=r.round_no and t.asset is not null),
 'mine',coalesce((select jsonb_agg(jsonb_build_object('id',t.id,'done',t.asset is not null,'name',a.x->>'name','kind',a.x->>'kind','context',a.x->>'context','frames',a.x->'frames') order by case when a.x->>'kind'='character' then 0 else 1 end,t.role_id,t.variant) from public.mf3_tasks t join public.mf_players p on p.id=t.player and p.room=t.room cross join lateral jsonb_array_elements(g.scene->'roles') a(x) where t.room=r.code and t.round_no=r.round_no and p.token=p_token and a.x->>'id'=t.role_id),'[]'::jsonb))
 from public.mf_rooms r left join public.mf3_rounds g on g.room=r.code and g.round_no=r.round_no where r.code=p_room
$$;
create or replace function public.mf3_submit(p_room text,p_token uuid,p_round int,p_task uuid,p_asset jsonb) returns void language plpgsql security definer set search_path='' as $$
declare task public.mf3_tasks; role jsonb; f jsonb; val text; cd int;
begin
 perform 1 from public.mf_rooms where code=p_room and round_no=p_round and phase='create' for update; if not found then raise exception 'Round closed'; end if;
 select t.* into task from public.mf3_tasks t join public.mf_players p on p.room=t.room and p.id=t.player where t.room=p_room and t.round_no=p_round and t.id=p_task and p.token=p_token and t.asset is null;
 if not found then raise exception 'Not your assignment or already submitted'; end if;
 select x into role from public.mf3_rounds g cross join lateral jsonb_array_elements(g.scene->'roles') x where g.room=p_room and g.round_no=p_round and x->>'id'=task.role_id;
 if p_asset is null or jsonb_typeof(p_asset) is distinct from 'object' or octet_length(p_asset::text)>3500000 then raise exception 'Invalid or oversized submission'; end if;
 if role->>'kind'='character' then
  if jsonb_typeof(p_asset->'frames') is distinct from 'array' then raise exception 'Missing frames'; end if;
  if jsonb_array_length(p_asset->'frames')<>jsonb_array_length(role->'frames') then raise exception 'Missing frames'; end if;
  for f in select value from jsonb_array_elements(p_asset->'frames') loop val:=f#>>'{}'; if val is null or length(val)>700000 or val not like 'data:image/png;base64,%' then raise exception 'Invalid drawing'; end if; end loop;
 else
  val:=p_asset->>'sound'; if val is null or length(val)>900000 or val not like 'data:audio/%;base64,%' then raise exception 'Invalid recording'; end if;
 end if;
 update public.mf3_tasks set asset=p_asset where id=p_task;
 if not exists(select 1 from public.mf3_tasks where room=p_room and round_no=p_round and asset is null) then
  select countdown into cd from public.mf3_rounds where room=p_room and round_no=p_round;
  update public.mf3_rounds set start_at=clock_timestamp()+make_interval(secs=>cd+3),revision=revision+1,selection=null where room=p_room and round_no=p_round;
  update public.mf_rooms set phase='premiere' where code=p_room;
 end if;
end $$;
-- Full assets are not returned until the automatic reveal. Room code acts as a viewing invitation.
create or replace function public.mf3_media(p_room text,p_round int) returns jsonb language sql security definer set search_path='' as $$
 select jsonb_build_object('scene',g.scene,'voice_priority',g.voice_priority,'tasks',coalesce((select jsonb_agg(jsonb_build_object('id',t.id,'name',t.player_name,'role',t.role_id,'variant',t.variant,'asset',t.asset) order by t.role_id,t.variant) from public.mf3_tasks t where t.room=g.room and t.round_no=g.round_no and t.asset is not null),'[]'::jsonb)) from public.mf3_rounds g join public.mf_rooms r on r.code=g.room and r.round_no=g.round_no where g.room=p_room and g.round_no=p_round and r.phase='premiere'
$$;
create or replace function public.mf3_control(p_room text,p_host uuid,p_action text,p_selection jsonb) returns void language plpgsql security definer set search_path='' as $$
declare r public.mf_rooms; g public.mf3_rounds; item record;
begin
 select * into r from public.mf_rooms where code=p_room and host=p_host for update; if not found then raise exception 'Host only'; end if;
 if p_action='lobby' then update public.mf_rooms set phase='lobby' where code=p_room; return; end if;
 if r.phase<>'premiere' then raise exception 'Not in premiere'; end if;
 select * into g from public.mf3_rounds where room=p_room and round_no=r.round_no;
 if p_action not in ('replay','original','remix') then raise exception 'Unknown action'; end if;
 if p_action='remix' then
  if jsonb_typeof(p_selection) is distinct from 'object' or octet_length(p_selection::text)>10000 then raise exception 'Invalid remix'; end if;
  for item in select key,value from jsonb_each_text(p_selection) loop
   if not exists(select 1 from public.mf3_tasks t cross join lateral jsonb_array_elements(g.scene->'roles') src(x) cross join lateral jsonb_array_elements(g.scene->'roles') dst(y) where t.room=p_room and t.round_no=r.round_no and t.id::text=item.value and t.role_id=src.x->>'id' and dst.y->>'id'=item.key and src.x->>'kind'=dst.y->>'kind' and t.asset is not null) then raise exception 'Invalid cast choice'; end if;
  end loop;
 end if;
 update public.mf3_rounds set revision=revision+1,start_at=clock_timestamp()+make_interval(secs=>countdown+3),selection=case when p_action='remix' then p_selection when p_action='original' then '{}'::jsonb else null end where room=p_room and round_no=r.round_no;
end $$;
-- Explicit RPC access; direct table access remains disabled.
revoke execute on function public.mf3_begin(text,uuid,jsonb,text,text,integer),public.mf3_status(text,uuid),public.mf3_submit(text,uuid,integer,uuid,jsonb),public.mf3_media(text,integer),public.mf3_control(text,uuid,text,jsonb) from public;
grant execute on function public.mf3_begin(text,uuid,jsonb,text,text,integer),public.mf3_status(text,uuid),public.mf3_submit(text,uuid,integer,uuid,jsonb),public.mf3_media(text,integer),public.mf3_control(text,uuid,text,jsonb) to anon,authenticated;
commit;
