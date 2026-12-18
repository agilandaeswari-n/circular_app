-- Run ONCE in Supabase > SQL Editor if you already ran the older schema.sql.
-- (A brand-new project should run schema.sql instead.)

-- 1. The admin email becomes admin when it registers; everyone else starts as a student.
create or replace function new_user() returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into profiles (id, name, email, class_name, role) values (new.id,
    coalesce(new.raw_user_meta_data->>'name',''), coalesce(new.email,''),
    coalesce(new.raw_user_meta_data->>'class_name','ALL'),
    case when lower(new.email) = 'keerthikagovindarajan6@gmail.com' then 'admin' else 'student' end);
  return new;
end $$;

-- 2. If that account already exists, make it admin now.
update profiles set role = 'admin' where lower(email) = 'keerthikagovindarajan6@gmail.com';

-- 3. Students only receive circulars for their own class and department (staff see everything).
drop policy if exists c_read on circulars;
create policy c_read on circulars for select to authenticated using (
  is_staff() or exists (select 1 from profiles p where p.id = auth.uid()
    and (circulars.target_class = 'ALL' or circulars.target_class = p.class_name)
    and (circulars.department = 'ALL' or circulars.department = p.department)));
