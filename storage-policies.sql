-- Run this file AFTER creating a PRIVATE bucket named `project-files` in Supabase Storage.
-- Object path format: {auth-user-id}/{project-id}/{timestamp}-{filename}

drop policy if exists "Users upload own project files" on storage.objects;
create policy "Users upload own project files"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'project-files'
    and (storage.foldername(name))[1] = auth.uid()::text
    and exists (
      select 1 from public.projects p
      where p.id::text = (storage.foldername(name))[2]
        and p.owner_id = auth.uid()
    )
  );

drop policy if exists "Users update own project files" on storage.objects;
create policy "Users update own project files"
  on storage.objects for update to authenticated
  using (bucket_id = 'project-files' and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id = 'project-files' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "Users delete own project files" on storage.objects;
create policy "Users delete own project files"
  on storage.objects for delete to authenticated
  using (bucket_id = 'project-files' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "Read public project files or own" on storage.objects;
create policy "Read public project files or own"
  on storage.objects for select to authenticated, anon
  using (
    bucket_id = 'project-files'
    and (
      (storage.foldername(name))[1] = auth.uid()::text
      or exists (
        select 1 from public.projects p
        where p.id::text = (storage.foldername(name))[2]
          and p.visibility = 'public'
      )
    )
  );
