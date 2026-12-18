-- Run ONCE in Supabase > SQL Editor (after your normal schema).
-- Adds course / year / section targeting. No table or column is changed or removed.
-- A circular's target_class is now 'ALL' or a list of sections joined with ';', for example
--   B.Sc Computer Science - I Year - B;B.Sc Computer Science - I Year - C
-- A student's class_name is one section, for example  M.Sc Computer Science - II Year - B

create or replace function class_matches(target text, cls text) returns boolean
language sql immutable as $$
  select target = 'ALL'
    or cls = any(string_to_array(target, ';'))
    -- circulars made before sections existed were saved for a whole year
    or (target = 'I BSc CS'   and cls like 'B.Sc Computer Science - I Year - %')
    or (target = 'II BSc CS'  and cls like 'B.Sc Computer Science - II Year - %')
    or (target = 'III BSc CS' and cls like 'B.Sc Computer Science - III Year - %')
    or (target = 'I MSc CS'   and cls like 'M.Sc Computer Science - I Year - %')
    or (target = 'II MSc CS'  and cls like 'M.Sc Computer Science - II Year - %')
$$;

-- Students receive only circulars for their own section (staff see everything).
drop policy if exists c_read on circulars;
create policy c_read on circulars for select to authenticated using (
  is_staff() or exists (select 1 from profiles p where p.id = auth.uid()
    and class_matches(circulars.target_class, p.class_name)
    and (circulars.department = 'ALL' or circulars.department = p.department)));

-- A student can set their own class and section, but can never change their own role.
drop policy if exists p_self_class on profiles;
create policy p_self_class on profiles for update to authenticated
  using (id = auth.uid())
  with check (id = auth.uid() and role = my_role());
