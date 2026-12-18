-- I Love My Wife: solo crea objetos NUEVOS con prefijo tw_ (y el bucket tw-media).
-- No modifica ninguna tabla existente de tu app de trackeo.
-- Ejecútalo una vez en Supabase → SQL Editor.

-- Quién puede usar la app (los usuarios de auth.users son compartidos con la otra app).
create table public.tw_members (
  user_id uuid primary key references auth.users on delete cascade
);
alter table public.tw_members enable row level security; -- sin políticas: solo se edita desde el panel

create or replace function public.tw_is_member() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.tw_members where user_id = auth.uid());
$$;

create table public.tw_profiles (
  id uuid primary key references auth.users on delete cascade,
  username text not null unique check (username ~ '^[a-z0-9_]{3,20}$'),
  display_name text not null check (char_length(display_name) between 1 and 50),
  bio text not null default '' check (char_length(bio) <= 160),
  avatar_path text,
  created_at timestamptz not null default now()
);

create table public.tw_posts (
  id bigint generated always as identity primary key,
  author_id uuid not null default auth.uid() references public.tw_profiles on delete cascade,
  body text not null default '' check (char_length(body) <= 500),
  image_path text,
  created_at timestamptz not null default now(),
  check (body <> '' or image_path is not null)
);
create index tw_posts_created_at_idx on public.tw_posts (created_at desc);

create table public.tw_comments (
  id bigint generated always as identity primary key,
  post_id bigint not null references public.tw_posts on delete cascade,
  author_id uuid not null default auth.uid() references public.tw_profiles on delete cascade,
  body text not null check (char_length(body) between 1 and 500),
  created_at timestamptz not null default now()
);
create index tw_comments_post_id_idx on public.tw_comments (post_id);

create table public.tw_likes (
  post_id bigint not null references public.tw_posts on delete cascade,
  user_id uuid not null default auth.uid() references public.tw_profiles on delete cascade,
  primary key (post_id, user_id)
);

create table public.tw_push_tokens (
  token text primary key,
  user_id uuid not null references auth.users on delete cascade,
  platform text not null,
  updated_at timestamptz not null default now()
);

grant select, insert, update, delete on
  public.tw_profiles, public.tw_posts, public.tw_comments, public.tw_likes, public.tw_push_tokens
  to authenticated;

alter table public.tw_profiles    enable row level security;
alter table public.tw_posts       enable row level security;
alter table public.tw_comments    enable row level security;
alter table public.tw_likes       enable row level security;
alter table public.tw_push_tokens enable row level security;

create policy tw_profiles_select on public.tw_profiles for select to authenticated using (public.tw_is_member());
create policy tw_profiles_insert on public.tw_profiles for insert to authenticated with check (id = auth.uid() and public.tw_is_member());
create policy tw_profiles_update on public.tw_profiles for update to authenticated using (id = auth.uid()) with check (id = auth.uid() and public.tw_is_member());

create policy tw_posts_select on public.tw_posts for select to authenticated using (public.tw_is_member());
create policy tw_posts_insert on public.tw_posts for insert to authenticated with check (author_id = auth.uid() and public.tw_is_member());
create policy tw_posts_delete on public.tw_posts for delete to authenticated using (author_id = auth.uid());

create policy tw_comments_select on public.tw_comments for select to authenticated using (public.tw_is_member());
create policy tw_comments_insert on public.tw_comments for insert to authenticated with check (author_id = auth.uid() and public.tw_is_member());
create policy tw_comments_delete on public.tw_comments for delete to authenticated using (author_id = auth.uid());

create policy tw_likes_select on public.tw_likes for select to authenticated using (public.tw_is_member());
create policy tw_likes_insert on public.tw_likes for insert to authenticated with check (user_id = auth.uid() and public.tw_is_member());
create policy tw_likes_delete on public.tw_likes for delete to authenticated using (user_id = auth.uid());

-- Tokens push: cada uno solo ve/escribe los suyos (el upsert necesita select + insert + update).
create policy tw_push_select on public.tw_push_tokens for select to authenticated using (user_id = auth.uid());
create policy tw_push_insert on public.tw_push_tokens for insert to authenticated with check (user_id = auth.uid() and public.tw_is_member());
create policy tw_push_update on public.tw_push_tokens for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Fotos: bucket privado nuevo. Las políticas solo afectan a este bucket.
-- Rutas: posts/<uid>/... y avatars/<uid>/...
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('tw-media', 'tw-media', false, 10485760, array['image/*']);

create policy tw_media_select on storage.objects for select to authenticated
  using (bucket_id = 'tw-media' and public.tw_is_member());
create policy tw_media_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'tw-media' and public.tw_is_member() and (storage.foldername(name))[2] = auth.uid()::text);
create policy tw_media_delete on storage.objects for delete to authenticated
  using (bucket_id = 'tw-media' and (storage.foldername(name))[2] = auth.uid()::text);

-- DESPUÉS de crear vuestros dos usuarios (Authentication → Users → Add user), cambia los emails y ejecuta:
-- insert into public.tw_members (user_id)
--   select id from auth.users where email in ('anton@ejemplo.com', 'stel@ejemplo.com');
