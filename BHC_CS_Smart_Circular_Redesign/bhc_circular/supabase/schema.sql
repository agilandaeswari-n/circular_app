-- Run once in Supabase dashboard > SQL Editor
create table profiles (
  id uuid primary key references auth.users on delete cascade,
  name text not null default '', email text not null default '',
  role text not null default 'student' check (role in ('student','faculty','admin')),
  class_name text not null default 'ALL', department text not null default 'CS');

create table circulars (
  id uuid primary key default gen_random_uuid(),
  title text not null, content text not null, gist text not null default '',
  department text not null default 'CS', target_class text not null default 'ALL',
  priority text not null default 'Normal' check (priority in ('Normal','Important','Urgent')),
  category text not null default 'General',
  attachment_path text not null default '', attachment_name text not null default '', link text not null default '',
  date timestamptz not null default now(), expiry_date timestamptz not null,
  ack_required boolean not null default false,
  created_by uuid not null references profiles, created_at timestamptz not null default now());

create table acknowledgements (
  circular_id uuid references circulars on delete cascade,
  student_id uuid references profiles on delete cascade,
  opened boolean not null default false, listened boolean not null default false,
  acknowledged boolean not null default false, acknowledged_at timestamptz,
  primary key (circular_id, student_id));

create table device_tokens (
  token text primary key, user_id uuid not null references profiles on delete cascade);

create function my_role() returns text language sql stable security definer set search_path = public
  as $$ select role from profiles where id = auth.uid() $$;
create function is_staff() returns boolean language sql stable security definer set search_path = public
  as $$ select coalesce(my_role() in ('faculty','admin'), false) $$;

create function new_user() returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into profiles (id, name, email, class_name, role) values (new.id,
    coalesce(new.raw_user_meta_data->>'name',''), coalesce(new.email,''),
    coalesce(new.raw_user_meta_data->>'class_name','ALL'),
    case when lower(new.email) = 'keerthikagovindarajan6@gmail.com' then 'admin' else 'student' end);
  return new;
end $$;
create trigger on_signup after insert on auth.users for each row execute function new_user();

create function register_token(p_token text) returns void language sql security definer set search_path = public as $$
  insert into device_tokens values (p_token, auth.uid())
  on conflict (token) do update set user_id = excluded.user_id $$;
revoke execute on function register_token from public, anon;
grant execute on function register_token to authenticated;

alter table profiles enable row level security;
alter table circulars enable row level security;
alter table acknowledgements enable row level security;
alter table device_tokens enable row level security;

create policy p_read on profiles for select to authenticated using (id = auth.uid() or is_staff());
create policy p_admin on profiles for update to authenticated using (my_role() = 'admin');

-- Students only receive circulars for their own class and department (staff see everything).
create policy c_read on circulars for select to authenticated using (
  is_staff() or exists (select 1 from profiles p where p.id = auth.uid()
    and (circulars.target_class = 'ALL' or circulars.target_class = p.class_name)
    and (circulars.department = 'ALL' or circulars.department = p.department)));
create policy c_add on circulars for insert to authenticated with check (is_staff() and created_by = auth.uid());
create policy c_edit on circulars for update to authenticated using (is_staff() and (my_role() = 'admin' or created_by = auth.uid()));
create policy c_del on circulars for delete to authenticated using (is_staff() and (my_role() = 'admin' or created_by = auth.uid()));

create policy a_read on acknowledgements for select to authenticated using (student_id = auth.uid() or is_staff());
create policy a_add on acknowledgements for insert to authenticated with check (student_id = auth.uid());
create policy a_edit on acknowledgements for update to authenticated using (student_id = auth.uid()) with check (student_id = auth.uid());

create policy t_own on device_tokens for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

insert into storage.buckets (id, name, public, file_size_limit) values ('attachments','attachments',false,10485760);
create policy s_read on storage.objects for select to authenticated using (bucket_id = 'attachments');
create policy s_add on storage.objects for insert to authenticated with check (bucket_id = 'attachments' and public.is_staff());

alter publication supabase_realtime add table profiles, circulars, acknowledgements;
