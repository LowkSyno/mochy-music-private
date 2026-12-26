-- Re:Play friends, live status and listen together: the database part.
-- Paste this whole file into Supabase → SQL Editor → New query → Run. Running it twice is safe.
-- Every table has row level security on: a phone can only read what its owner is allowed to see.

create extension if not exists citext;

-- who you are: a username friends can search, and a short code to share
create table if not exists public.profiles (
    id uuid primary key references auth.users (id) on delete cascade,
    username citext unique not null check (char_length(username) between 3 and 24 and username ~ '^[A-Za-z0-9_.]+$'),
    display_name text not null default '' check (char_length(display_name) <= 40),
    friend_code text unique not null,
    created_at timestamptz not null default now()
);

-- a friend request; accepted once the other person says yes
create table if not exists public.friendships (
    requester uuid not null references public.profiles (id) on delete cascade,
    addressee uuid not null references public.profiles (id) on delete cascade,
    status text not null default 'pending' check (status in ('pending', 'accepted')),
    created_at timestamptz not null default now(),
    primary key (requester, addressee),
    check (requester <> addressee)
);

-- what you're up to right now, the discord-style card your friends see
create table if not exists public.presence (
    user_id uuid primary key references public.profiles (id) on delete cascade,
    -- online, idle, dnd, offline (offline also covers "appear offline")
    status text not null default 'online' check (status in ('online', 'idle', 'dnd', 'offline')),
    -- null when nothing plays or you hide your music
    song_id text,
    song_title text,
    song_artist text,
    song_artwork text,
    -- a listen together room you're hosting, so friends can hop in from your card
    jam_code text,
    updated_at timestamptz not null default now()
);

-- true when the two people are accepted friends
create or replace function public.are_friends(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = public as $$
    select exists (
        select 1 from public.friendships f
        where f.status = 'accepted'
          and ((f.requester = a and f.addressee = b) or (f.requester = b and f.addressee = a))
    );
$$;

alter table public.profiles enable row level security;
alter table public.friendships enable row level security;
alter table public.presence enable row level security;

-- profiles: anyone signed in can look one up (to add by name or code); you only write your own
drop policy if exists "profiles readable" on public.profiles;
create policy "profiles readable" on public.profiles for select to authenticated using (true);
drop policy if exists "profiles own insert" on public.profiles;
create policy "profiles own insert" on public.profiles for insert to authenticated with check (id = auth.uid());
drop policy if exists "profiles own update" on public.profiles;
create policy "profiles own update" on public.profiles for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

-- friendships: you see the ones you're in, send as yourself, accept ones sent to you, and either side can remove
drop policy if exists "friendships mine" on public.friendships;
create policy "friendships mine" on public.friendships for select to authenticated using (auth.uid() in (requester, addressee));
drop policy if exists "friendships send" on public.friendships;
create policy "friendships send" on public.friendships for insert to authenticated with check (requester = auth.uid() and status = 'pending');
drop policy if exists "friendships accept" on public.friendships;
create policy "friendships accept" on public.friendships for update to authenticated using (addressee = auth.uid()) with check (addressee = auth.uid());
drop policy if exists "friendships remove" on public.friendships;
create policy "friendships remove" on public.friendships for delete to authenticated using (auth.uid() in (requester, addressee));

-- presence: yours, and your accepted friends'; you only write your own
drop policy if exists "presence friends" on public.presence;
create policy "presence friends" on public.presence for select to authenticated using (user_id = auth.uid() or public.are_friends(auth.uid(), user_id));
drop policy if exists "presence own insert" on public.presence;
create policy "presence own insert" on public.presence for insert to authenticated with check (user_id = auth.uid());
drop policy if exists "presence own update" on public.presence;
create policy "presence own update" on public.presence for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

-- live updates: friend requests and status changes reach phones the moment they happen
do $$
begin
    begin alter publication supabase_realtime add table public.friendships; exception when duplicate_object then null; end;
    begin alter publication supabase_realtime add table public.presence; exception when duplicate_object then null; end;
end $$;

-- newer supabase projects don't hand table access to the app automatically, so allow signed-in users here;
-- the row level security rules above still decide which rows each person can see or change
grant usage on schema public to authenticated;
grant select, insert, update on public.profiles to authenticated;
grant select, insert, update, delete on public.friendships to authenticated;
grant select, insert, update on public.presence to authenticated;
grant execute on function public.are_friends(uuid, uuid) to authenticated;

-- the weekly leaderboard: how many minutes each person listened, monday to sunday; friends can read it, you write your own
create table if not exists public.listening_weeks (
    user_id uuid not null references public.profiles (id) on delete cascade,
    week_start date not null,
    minutes integer not null default 0 check (minutes between 0 and 10080),
    updated_at timestamptz not null default now(),
    primary key (user_id, week_start)
);
alter table public.listening_weeks enable row level security;
drop policy if exists "weeks friends" on public.listening_weeks;
create policy "weeks friends" on public.listening_weeks for select to authenticated using (user_id = auth.uid() or public.are_friends(auth.uid(), user_id));
drop policy if exists "weeks own insert" on public.listening_weeks;
create policy "weeks own insert" on public.listening_weeks for insert to authenticated with check (user_id = auth.uid());
drop policy if exists "weeks own update" on public.listening_weeks;
create policy "weeks own update" on public.listening_weeks for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
grant select, insert, update on public.listening_weeks to authenticated;

-- friends' pictures: a small jpeg as base64, and when it last changed
alter table public.profiles add column if not exists avatar text, add column if not exists avatar_at text;

-- badges like "owner" are set only from the dashboard; the app may write just these columns, so nobody can give themselves one
alter table public.profiles add column if not exists badge text;
revoke insert, update on public.profiles from authenticated;
grant insert (id, username, display_name, friend_code) on public.profiles to authenticated;
grant update (display_name, avatar, avatar_at) on public.profiles to authenticated;
-- then, once: update public.profiles set badge = 'owner' where username = 'your_username';

-- shake to report: anyone signed in can send a bug report, and nobody can read them back from the app.
-- you read them in the dashboard (Table Editor → bug_reports), which these rules don't apply to
create table if not exists public.bug_reports (
    id bigint generated always as identity primary key,
    user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
    created_at timestamptz not null default now(),
    message text not null check (char_length(message) between 1 and 2000),
    device text check (char_length(device) <= 300),
    app_version text check (char_length(app_version) <= 80),
    log text check (char_length(log) <= 60000)
);
alter table public.bug_reports enable row level security;
drop policy if exists "bug reports send" on public.bug_reports;
create policy "bug reports send" on public.bug_reports for insert to authenticated with check (user_id = auth.uid());
-- at most 20 a day per person, so nobody can flood it
create or replace function public.bug_reports_limit() returns trigger
    language plpgsql security definer set search_path = public as $$
begin
    if (select count(*) from public.bug_reports where user_id = new.user_id and created_at > now() - interval '1 day') >= 20 then
        raise exception 'Too many reports today, try again tomorrow';
    end if;
    return new;
end $$;
drop trigger if exists bug_reports_limit on public.bug_reports;
create trigger bug_reports_limit before insert on public.bug_reports for each row execute function public.bug_reports_limit();
revoke all on public.bug_reports from anon, authenticated;
grant insert (message, device, app_version, log) on public.bug_reports to authenticated;

-- ============================================================================================================
-- Friends extras: your card's look on friends' phones, and Blend. Added after everything above, safe to run again.
-- ============================================================================================================

-- the card look friends see: a finish like AURORA, or CUSTOM|280,200,1 for your own colours (top hue, bottom hue, flowing)
alter table public.profiles add column if not exists card text check (card is null or char_length(card) <= 40);
grant update (display_name, avatar, avatar_at, card) on public.profiles to authenticated;

-- Act 3: the profile showcase (favorites, profile song, badges, name style), small json only
alter table public.profiles add column if not exists showcase jsonb check (showcase is null or (jsonb_typeof(showcase) = 'object' and octet_length(showcase::text) <= 8000));
grant update (display_name, avatar, avatar_at, card, showcase) on public.profiles to authenticated;

-- Blend: up to 50 of your most played songs (id, title, artist, cover link). You and your friends can read it,
-- only you write it, and it's kept small so nobody can stuff it
create table if not exists public.tastes (
    user_id uuid primary key references public.profiles (id) on delete cascade,
    songs jsonb not null default '[]'::jsonb
        check (jsonb_typeof(songs) = 'array' and jsonb_array_length(songs) <= 50 and octet_length(songs::text) <= 60000),
    updated_at timestamptz not null default now()
);
alter table public.tastes enable row level security;
drop policy if exists "tastes friends" on public.tastes;
create policy "tastes friends" on public.tastes for select to authenticated using (user_id = auth.uid() or public.are_friends(auth.uid(), user_id));
drop policy if exists "tastes own insert" on public.tastes;
create policy "tastes own insert" on public.tastes for insert to authenticated with check (user_id = auth.uid());
drop policy if exists "tastes own update" on public.tastes;
create policy "tastes own update" on public.tastes for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
grant select, insert, update on public.tastes to authenticated;

-- ============================================================================================================
-- Profile banners friends can see: one picture or gif per person in a private folder. Safe to run again.
-- ============================================================================================================

-- private, 10 MB at most, pictures only
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('banners', 'banners', false, 10485760, array['image/jpeg', 'image/png', 'image/gif', 'image/webp'])
on conflict (id) do update
    set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

-- everyone has exactly one spot, <their id>/banner: a new one replaces the old one, so nobody can fill the space up
drop policy if exists "banners friends read" on storage.objects;
create policy "banners friends read" on storage.objects for select to authenticated using (
    bucket_id = 'banners' and (
        objects.name = auth.uid()::text || '/banner'
        or exists (
            select 1 from public.friendships f
            where f.status = 'accepted'
              and ((f.requester = auth.uid() and objects.name = f.addressee::text || '/banner')
                or (f.addressee = auth.uid() and objects.name = f.requester::text || '/banner'))
        )
    )
);
drop policy if exists "banners own insert" on storage.objects;
create policy "banners own insert" on storage.objects for insert to authenticated
    with check (bucket_id = 'banners' and objects.name = auth.uid()::text || '/banner');
drop policy if exists "banners own update" on storage.objects;
create policy "banners own update" on storage.objects for update to authenticated
    using (bucket_id = 'banners' and objects.name = auth.uid()::text || '/banner')
    with check (bucket_id = 'banners' and objects.name = auth.uid()::text || '/banner');
drop policy if exists "banners own delete" on storage.objects;
create policy "banners own delete" on storage.objects for delete to authenticated
    using (bucket_id = 'banners' and objects.name = auth.uid()::text || '/banner');
