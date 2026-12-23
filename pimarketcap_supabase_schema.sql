-- PiMarket Cap V6 — esquema inicial Supabase
-- Execute no SQL Editor do Supabase. Não coloque service_role no HTML.

create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text,
  role text not null default 'member' check (role in ('member','moderator','admin')),
  created_at timestamptz not null default now()
);

create table if not exists public.community_projects (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  name text not null check (char_length(name) between 2 and 100),
  category text not null check (category in ('apps','commerce','tools','developers')),
  url text,
  contact text,
  description text not null check (char_length(description) between 10 and 2000),
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id)
);

create index if not exists community_projects_status_created_idx
  on public.community_projects(status, created_at desc);
create index if not exists community_projects_owner_idx
  on public.community_projects(owner_id);

alter table public.profiles enable row level security;
alter table public.community_projects enable row level security;

-- Usuário pode ler/editar apenas seu próprio perfil; role não pode ser alterado pelo cliente.
create policy "profiles_select_own" on public.profiles
  for select to authenticated using (auth.uid() = id);
create policy "profiles_insert_own_member" on public.profiles
  for insert to authenticated with check (auth.uid() = id and role = 'member');
create policy "profiles_update_own_name" on public.profiles
  for update to authenticated using (auth.uid() = id) with check (auth.uid() = id and role = 'member');

-- Projetos aprovados são públicos; usuários autenticados podem enviar projetos pendentes.
create policy "projects_read_approved" on public.community_projects
  for select to anon, authenticated using (status = 'approved' or owner_id = auth.uid());
create policy "projects_insert_pending_own" on public.community_projects
  for insert to authenticated
  with check (owner_id = auth.uid() and status = 'pending');

-- A promoção de moderadores/admins deve ser feita pelo proprietário do projeto no SQL Editor,
-- nunca pelo próprio usuário via formulário. Exemplo (substitua pelo UUID correto):
-- update public.profiles set role='admin' where id='UUID-DO-USUARIO';

-- Criar automaticamente perfil básico no cadastro.
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.profiles (id, display_name, role)
  values (new.id, coalesce(new.raw_user_meta_data ->> 'display_name',''), 'member')
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();
