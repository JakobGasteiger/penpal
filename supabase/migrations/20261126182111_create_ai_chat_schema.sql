-- From-zero schema for the AI chat app: profiles, per-user chats and their
-- messages, with row level security so users can only ever touch their own
-- chats and messages. AI replies are inserted by an Edge Function with the
-- service role key (bypasses RLS), never by the client.

create table if not exists public.profiles (
    id uuid references auth.users on delete cascade not null primary key,
    username varchar(24) not null unique,
    created_at timestamp with time zone default timezone('utc' :: text, now()) not null,

    -- username should be 3 to 24 characters long containing alphabets, numbers and underscores
    constraint username_validation check (username ~* '^[A-Za-z0-9_]{3,24}$')
);
comment on table public.profiles is 'Holds all of users profile information';

create table if not exists public.chats (
    id uuid not null primary key default gen_random_uuid(),
    profile_id uuid not null references public.profiles(id) on delete cascade,
    title text not null default 'New chat',
    created_at timestamp with time zone default timezone('utc' :: text, now()) not null,
    updated_at timestamp with time zone default timezone('utc' :: text, now()) not null
);
comment on table public.chats is 'AI chats, each owned by exactly one user';

create table if not exists public.messages (
    id uuid not null primary key default gen_random_uuid(),
    chat_id uuid not null references public.chats(id) on delete cascade,
    profile_id uuid default auth.uid() references public.profiles(id) on delete cascade,
    role text not null default 'user' check (role in ('user', 'assistant')),
    content varchar(500) not null,
    created_at timestamp with time zone default timezone('utc' :: text, now()) not null,

    -- user messages have an author, AI messages don't
    constraint messages_author_check check (
        (role = 'user' and profile_id is not null)
        or (role = 'assistant' and profile_id is null)
    )
);
comment on table public.messages is 'Holds individual messages within a chat';

create index if not exists messages_chat_id_created_at_idx on public.messages (chat_id, created_at desc);
create index if not exists chats_profile_id_idx on public.chats (profile_id);

-- Keeps chats.updated_at in sync so the chat list can sort by recent activity
create or replace function public.touch_chat() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
    update public.chats set updated_at = timezone('utc' :: text, now())
    where id = new.chat_id;

    return new;
end;
$$;

-- Triggers cannot be created with "if not exists", so drop leftovers from a
-- previous schema first (dropping the tables does not remove the trigger on
-- auth.users, which lives in the auth schema)
drop trigger if exists on_message_inserted on public.messages;

create trigger on_message_inserted
    after insert on public.messages
    for each row
    execute function public.touch_chat();

alter table public.profiles enable row level security;
alter table public.chats enable row level security;
alter table public.messages enable row level security;

-- Profiles: users only see and edit their own (the AI chat needs no others)
create policy "Users can read their own profile"
    on public.profiles for select
    to authenticated
    using ((select auth.uid()) = id);

create policy "Users can update their own profile"
    on public.profiles for update
    to authenticated
    using ((select auth.uid()) = id)
    with check ((select auth.uid()) = id);

-- Chats: full CRUD, but only on your own chats
create policy "Users can read their own chats"
    on public.chats for select
    to authenticated
    using ((select auth.uid()) = profile_id);

create policy "Users can create their own chats"
    on public.chats for insert
    to authenticated
    with check ((select auth.uid()) = profile_id);

create policy "Users can update their own chats"
    on public.chats for update
    to authenticated
    using ((select auth.uid()) = profile_id)
    with check ((select auth.uid()) = profile_id);

create policy "Users can delete their own chats"
    on public.chats for delete
    to authenticated
    using ((select auth.uid()) = profile_id);

-- Messages: visible only inside your own chats
create policy "Users can read messages in their own chats"
    on public.messages for select
    to authenticated
    using (
        exists (
            select 1 from public.chats
            where chats.id = messages.chat_id
              and chats.profile_id = (select auth.uid())
        )
    );

-- Clients can only insert human messages as themselves into their own chat,
-- so assistant messages cannot be forged from the client
create policy "Users can send messages in their own chats"
    on public.messages for insert
    to authenticated
    with check (
        role = 'user'
        and (select auth.uid()) = profile_id
        and exists (
            select 1 from public.chats
            where chats.id = messages.chat_id
              and chats.profile_id = (select auth.uid())
        )
    );

create policy "Users can delete their own messages"
    on public.messages for delete
    to authenticated
    using ((select auth.uid()) = profile_id);

-- Add the tables to the publication to enable realtime; subscribers only
-- receive rows their select policies allow
alter publication supabase_realtime add table public.chats;
alter publication supabase_realtime add table public.messages;

-- Creates a profile for every new user, using the username from the sign up metadata
create or replace function public.handle_new_user() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
    insert into public.profiles(id, username)
    values(new.id, new.raw_user_meta_data->>'username');

    return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;

create trigger on_auth_user_created
    after insert on auth.users
    for each row
    execute function public.handle_new_user();
