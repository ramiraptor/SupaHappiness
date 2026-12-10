-- Global leaderboard: one row per player holding their best run.
-- Players are anonymous Supabase Auth users, so no sign-up form is needed.

create table public.scores (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  name       text not null check (char_length(name) between 1 and 12),
  best_score integer not null check (best_score between 1 and 100000),
  runs       integer not null default 1,
  updated_at timestamptz not null default now()
);

create index scores_best_idx on public.scores (best_score desc, updated_at asc);

alter table public.scores enable row level security;

-- Anyone can read the board. There are deliberately no insert/update/delete
-- policies: every write goes through submit_score() below.
create policy "scores are readable by everyone"
  on public.scores for select
  to anon, authenticated
  using (true);

grant select on public.scores to anon, authenticated;

-- Records a finished run for the calling user and keeps only their best.
create function public.submit_score(p_name text, p_score integer)
returns public.scores
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_row public.scores;
begin
  if v_uid is null then
    raise exception 'not authenticated';
  end if;

  insert into public.scores as s (user_id, name, best_score)
  values (v_uid, coalesce(nullif(left(btrim(p_name), 12), ''), 'anon'), p_score)
  on conflict (user_id) do update
    set name       = excluded.name,
        best_score = greatest(s.best_score, excluded.best_score),
        runs       = s.runs + 1,
        updated_at = case when excluded.best_score > s.best_score then now() else s.updated_at end
  returning * into v_row;

  return v_row;
end;
$$;

revoke execute on function public.submit_score(text, integer) from public, anon;
grant execute on function public.submit_score(text, integer) to authenticated;

-- Push board changes to connected clients.
alter publication supabase_realtime add table public.scores;
