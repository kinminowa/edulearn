-- Audit 2026-11-22 (Supabase advisor auth_rls_initplan): these read policies called auth.uid()
-- once per row. Wrapping it as (select auth.uid()) lets Postgres evaluate it once per query.
-- Who can read what is unchanged.
begin;
alter policy enrollments_read on public.enrollments
  using ((user_id = (select auth.uid())) or private.is_admin() or private.owns_class(class_id));
alter policy profiles_read on public.profiles
  using ((user_id = (select auth.uid())) or private.is_admin());
alter policy requests_read on public.class_requests
  using (private.is_admin() or (private.is_teacher() and (teacher_id = (select auth.uid()))));
alter policy student_notifications_read on public.student_notifications
  using (private.is_admin() or private.owns_class(class_id) or exists(select 1 from public.roster r
    where r.id = student_notifications.student_id and r.auth_user_id = (select auth.uid()) and r.active));
alter policy ai_quiz_drafts_owner on public.ai_quiz_drafts
  using (((teacher_id = (select auth.uid())) and private.owns_class(class_id)) or private.is_admin());
alter policy ai_lesson_drafts_owner on public.ai_lesson_drafts
  using (((teacher_id = (select auth.uid())) and private.owns_class(class_id)) or private.is_admin());
commit;
