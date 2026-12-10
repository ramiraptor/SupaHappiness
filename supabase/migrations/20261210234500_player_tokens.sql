-- Leaderboard without sign-in. Each browser keeps a random secret; the database stores
-- only its SHA-256, so a row can be updated by whoever holds the secret and by nobody
-- else, and no account or auth session is involved.
--
-- This replaces public.scores / submit_score(text, integer) from the first migration,
-- which needed anonymous Auth users. Those objects are left in place, unused.

create table public.leaderboard (
  id         uuid primary key default gen_random_uuid(),
  key_hash   text not null unique,
  name       text not null check (char_length(name) between 1 and 12),
  best_score integer not null check (best_score between 1 and 100000),
  runs       integer not null default 1,
  updated_at timestamptz not null default now()
);

create index leaderboard_best_idx on public.leaderboard (best_score desc, updated_at asc);

alter table public.leaderboard enable row level security;

-- Anyone can read the board. There are deliberately no insert/update/delete
-- policies: every write goes through record_run() below.
create policy "leaderboard is readable by everyone"
  on public.leaderboard for select
  to anon, authenticated
  using (true);

-- key_hash is not readable through the API.
revoke all on public.leaderboard from anon, authenticated;
grant select (id, name, best_score, runs, updated_at) on public.leaderboard to anon, authenticated;

-- Records a finished run for the holder of p_key and keeps only their best.
create function public.record_run(p_key text, p_name text, p_score integer)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row public.leaderboard;
begin
  if p_key is null or char_length(p_key) not between 32 and 128 then
    raise exception 'invalid player key';
  end if;

  insert into public.leaderboard as s (key_hash, name, best_score)
  values (encode(sha256(convert_to(p_key, 'UTF8')), 'hex'),
          coalesce(nullif(left(btrim(p_name), 12), ''), 'anon'), p_score)
  on conflict (key_hash) do update
    set name       = excluded.name,
        best_score = greatest(s.best_score, excluded.best_score),
        runs       = s.runs + 1,
        updated_at = case when excluded.best_score > s.best_score then now() else s.updated_at end
  returning * into v_row;

  return jsonb_build_object('id', v_row.id, 'best_score', v_row.best_score);
end;
$$;

revoke execute on function public.record_run(text, text, integer) from public;
grant execute on function public.record_run(text, text, integer) to anon, authenticated;

-- Push board changes to connected clients.
alter publication supabase_realtime add table public.leaderboard;
