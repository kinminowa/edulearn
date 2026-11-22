-- get_activity_feedback calls private.classroom_member(), which locks the learner's enrollment
-- row (SELECT … FOR UPDATE). PostgREST runs STABLE functions in a read-only transaction, so the
-- function must be VOLATILE to be callable from the student app.
alter function public.get_activity_feedback(uuid) volatile;
