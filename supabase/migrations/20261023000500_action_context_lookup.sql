begin;
create or replace function public.server_game_context(actor uuid,action_id text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare context_value jsonb; receipt jsonb;
begin
  context_value:=private.context_for_actor(actor);
  if not private.take_rate_limit(case when action_id is null then 'track:' else 'action:' end||actor,
    case when action_id is null then 30 else 120 end) then return jsonb_build_object('error','rate_limited'); end if;
  if action_id is not null then
    select jsonb_build_object('requestHash',a.request_hash,'result',a.result) into receipt
      from private.action_receipts a
      where a.student_id=(context_value->>'studentId')::uuid
        and a.action_id=server_game_context.action_id;
  end if;
  return context_value||jsonb_build_object('receipt',receipt);
end;
$$;
commit;
