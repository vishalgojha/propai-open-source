-- Plain-Postgres schema for the self-hosting profile.
--
-- PropAI's production schema is 400+ Supabase migrations and depends on
-- Supabase Auth, Storage, pgvector and row-level security. This file is the
-- small subset that the read-only search path actually needs: the raw message
-- table, the API-key table the external agent API authenticates against, and
-- the search function it calls. It is applied once, by docker compose, to a
-- stock postgres image with no Supabase components.
--
-- What is deliberately not here: auth.users rows (stubbed), storage buckets,
-- pgvector embeddings, RLS policies, the broker app tables, and the capture
-- pipeline. Nothing in this profile writes messages; it serves existing ones.

-- ── Extensions ────────────────────────────────────────────────────────────
-- pg_trgm is an optimisation for the ilike predicates, not a requirement.
-- A stock postgres image ships it; a stripped build may not.
do $$
begin
  create extension if not exists pg_trgm;
exception when others then
  raise notice 'pg_trgm unavailable, falling back to sequential ilike scans';
end $$;

-- ── Supabase-shaped stubs ─────────────────────────────────────────────────
-- The application code expects these to exist. They are empty on purpose:
-- this profile has no sign-in, so auth.uid() is always null.
create schema if not exists auth;
create schema if not exists storage;

create table if not exists auth.users (
    id uuid primary key default gen_random_uuid(),
    email text,
    created_at timestamptz not null default now()
);

create or replace function auth.uid() returns uuid
language sql stable as $$ select null::uuid $$;

create or replace function auth.jwt() returns jsonb
language sql stable as $$ select '{}'::jsonb $$;

do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'anon') then
    create role anon nologin;
  end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then
    create role authenticated nologin;
  end if;
  if not exists (select 1 from pg_roles where rolname = 'service_role') then
    create role service_role nologin bypassrls;
  end if;
end $$;

grant usage on schema public, auth, storage to anon, authenticated, service_role;

-- ── Workspaces and API keys ───────────────────────────────────────────────
create table if not exists public.organizations (
    id uuid primary key default gen_random_uuid(),
    name text not null default '',
    external_agent_dms_enabled boolean not null default false,
    -- Assistant trial clock and referral bonus days. The MCP server reads and
    -- writes these on the first successful assistant search. Production adds
    -- them in 20261106180000_plan_entitlements.sql,
    -- 20261117160000_mcp_trial_started_via.sql and 20261202100000_referrals.sql.
    mcp_trial_started_at timestamptz,
    mcp_trial_ends_at timestamptz,
    mcp_trial_started_via text,
    trial_bonus_days integer not null default 0,
    created_at timestamptz not null default now()
);

-- Keep this file re-runnable against a volume created before those columns
-- existed.
alter table public.organizations
    add column if not exists mcp_trial_started_at timestamptz,
    add column if not exists mcp_trial_ends_at timestamptz,
    add column if not exists mcp_trial_started_via text,
    add column if not exists trial_bonus_days integer not null default 0;

create index if not exists idx_organizations_mcp_trial_ends
    on public.organizations(mcp_trial_ends_at)
    where mcp_trial_ends_at is not null;

-- The MCP server resolves the caller's workspace from this table.
create table if not exists public.organization_members (
    id uuid primary key default gen_random_uuid(),
    organization_id uuid not null references public.organizations(id) on delete cascade,
    user_id uuid not null,
    role text not null default 'owner',
    is_active boolean not null default true,
    created_at timestamptz not null default now()
);

create index if not exists idx_organization_members_user
  on public.organization_members(user_id) where is_active;

create table if not exists public.external_agent_api_keys (
    id uuid primary key default gen_random_uuid(),
    tenant_id uuid not null references public.organizations(id) on delete cascade,
    created_by uuid not null references auth.users(id) on delete restrict,
    label text not null default 'External agent',
    key_prefix text not null,
    key_hash text not null unique,
    scopes text[] not null default array['inventory:read', 'requirements:read', 'matches:read'],
    expires_at timestamptz,
    last_used_at timestamptz,
    revoked_at timestamptz,
    created_at timestamptz not null default now()
);

create index if not exists idx_external_agent_api_keys_hash
  on public.external_agent_api_keys(key_hash) where revoked_at is null;

-- ── Raw messages ──────────────────────────────────────────────────────────
-- Superset of the columns added by later migrations to the original table.
create table if not exists public.raw_messages (
    id bigint generated always as identity primary key,
    tenant_id uuid,
    group_name text not null default '',
    sender text not null default '',
    sender_jid text default '',
    sender_phone text default '',
    message text not null,
    message_hash text,
    -- Sent by save_raw_message; the insert is rejected without it.
    author_content_fingerprint text,
    message_type text not null default 'text',
    timestamp timestamptz not null default now(),
    source text not null default 'WHATSAPP',
    is_group boolean not null default true,
    processed boolean not null default false,
    processed_at timestamptz,
    raw_payload jsonb default '{}',
    attachments jsonb default '[]',
    reply_context jsonb default '{}',
    message_uid text,
    pipeline_version text,
    synced_at timestamptz,
    event_id text,
    parent_message_id bigint,
    split_index integer default 0,
    extraction_superseded boolean default false,
    extraction_attempts integer default 0,
    extraction_last_error text,
    extraction_outcome text,
    created_at timestamptz not null default now()
);

create index if not exists idx_raw_messages_timestamp on public.raw_messages("timestamp" desc);
create index if not exists idx_raw_messages_tenant_ts on public.raw_messages(tenant_id, "timestamp" desc);
create index if not exists idx_raw_messages_group on public.raw_messages(group_name);
create index if not exists idx_raw_messages_sender on public.raw_messages(sender);
create index if not exists idx_raw_messages_fts
    on public.raw_messages using gin (to_tsvector('english', message));

do $$
begin
  execute 'create index if not exists idx_raw_messages_trgm
           on public.raw_messages using gin (message gin_trgm_ops)';
exception when others then
  raise notice 'trigram index skipped (pg_trgm unavailable)';
end $$;

grant select, insert, update, delete on all tables in schema public to service_role;
grant select on all tables in schema public to anon, authenticated;
grant usage, select on all sequences in schema public to service_role;

-- ── Search function ───────────────────────────────────────────────────────
-- Copied from supabase/migrations/20261210125500_external_raw_message_search_narrow_page.sql.
-- Same predicate, ordering, clamp at 101 and keyset parameters as production.
create or replace function public.external_raw_message_search(
  p_tenant_id uuid, p_term text default '', p_since timestamp with time zone default (now() - '30 days'::interval),
  p_until timestamp with time zone default now(), p_limit integer default 25, p_offset integer default 0,
  p_after_at timestamp with time zone default null, p_after_id bigint default null, p_terms text[] default null)
 returns table(id bigint, group_name text, sender text, sender_jid text, sender_phone text, message text, message_type text, "timestamp" timestamp with time zone, source text, is_group boolean, processed boolean)
 language sql stable security definer
 set search_path to 'public', 'pg_temp'
as $function$
  with matched as materialized (
    select r.id, r."timestamp"
    from public.raw_messages r
    where r.tenant_id = p_tenant_id
      and r.is_group is true
      and r."timestamp" >= p_since
      and r."timestamp" <= p_until
      and (
        p_terms is not null
        or coalesce(p_term, '') = ''
        or r.message ilike '%' || p_term || '%'
        or r.sender ilike '%' || p_term || '%'
        or r.sender_phone ilike '%' || p_term || '%'
        or r.group_name ilike '%' || p_term || '%'
      )
      and (
        p_terms is null
        or coalesce(array_length(p_terms, 1), 0) = 0
        or r.message ilike '%' || p_terms[1] || '%'
        or r.sender ilike '%' || p_terms[1] || '%'
        or r.sender_phone ilike '%' || p_terms[1] || '%'
        or r.group_name ilike '%' || p_terms[1] || '%'
      )
      and (
        p_terms is null
        or coalesce(array_length(p_terms, 1), 0) <= 1
        or not exists (
          select 1
          from unnest(p_terms[2:array_length(p_terms, 1)]) as term(value)
          where term.value <> ''
            and not (
              r.message ilike '%' || term.value || '%'
              or r.sender ilike '%' || term.value || '%'
              or r.sender_phone ilike '%' || term.value || '%'
              or r.group_name ilike '%' || term.value || '%'
            )
        )
      )
      and (
        p_after_at is null
        or r."timestamp" < p_after_at
        or (r."timestamp" = p_after_at and r.id < coalesce(p_after_id, 0))
      )
  )
  select m2.id, m2.group_name, m2.sender, m2.sender_jid, m2.sender_phone,
         m2.message, m2.message_type, m2."timestamp", m2.source, m2.is_group,
         m2.processed
  from (
    select m.id, m."timestamp"
    from matched m
    order by m."timestamp" desc, m.id desc
    limit least(greatest(coalesce(p_limit, 25), 1), 101)
    offset greatest(coalesce(p_offset, 0), 0)
  ) page
  join public.raw_messages m2 on m2.id = page.id
  order by page."timestamp" desc, page.id desc;
$function$;

-- The capture-status lookup the external API calls is fail-open; return a
-- neutral answer instead of a 404 in a profile that has no capture pipeline.
create or replace function public.whatsapp_capture_attention(p_tenant uuid)
returns jsonb
language sql stable as $$ select null::jsonb $$;

grant execute on function public.whatsapp_capture_attention(uuid) to service_role;

-- ── SQL bridge ────────────────────────────────────────────────────────────
-- storage/supabase.py sends legacy DB-API calls through these two RPCs.
-- Production restricts them to service_role and validates the statement; the
-- self-host profile does the same, minus the multi-tenant checks that need
-- the full schema.
create or replace function public.propai_query_sql(sql text, params jsonb default '[]'::jsonb)
returns setof jsonb
language plpgsql security definer
set search_path to 'public', 'pg_temp'
as $$
declare
  head text;
begin
  head := lower(btrim(regexp_replace(sql, '^\s*(?:--.*?\n|/\*.*?\*/\s*)*', '', 'gs')));
  if head !~ '^(select|with|values|show|explain)' then
    raise exception 'propai_query_sql only runs read statements';
  end if;
  return query execute format('select to_jsonb(t) from (%s) t', sql) using null;
end $$;

create or replace function public.propai_run_sql(sql text, params jsonb default '[]'::jsonb)
returns jsonb
language plpgsql security definer
set search_path to 'public', 'pg_temp'
as $$
declare
  head text;
  affected integer;
begin
  head := lower(btrim(regexp_replace(sql, '^\s*(?:--.*?\n|/\*.*?\*/\s*)*', '', 'gs')));
  if head ~ '^(drop|truncate|alter|create|grant|revoke)\s' then
    raise exception 'propai_run_sql refuses schema changes';
  end if;
  execute sql;
  get diagnostics affected = row_count;
  return jsonb_build_object('row_count', affected);
end $$;

grant execute on function public.external_raw_message_search(uuid, text, timestamptz, timestamptz, integer, integer, timestamptz, bigint, text[]) to service_role;
grant execute on function public.propai_query_sql(text, jsonb) to service_role;
grant execute on function public.propai_run_sql(text, jsonb) to service_role;

-- The eight typed card tables, the typed_cards view and its search function
-- are in 15-typed-cards.sql, which docker compose applies right after this
-- file. That file is GENERATED from storage/supabase.py's
-- TYPED_OBSERVATION_INPUT_COLUMNS (the columns the writer sends) and the
-- table names in _typed_route: regenerate it rather than hand-editing it.

-- ── Ingest: WhatsApp connections ─────────────────────────────────────────
-- The ingest webhook resolves a tenant from this table by broker_id and refuses
-- the message when there is no active connection. One row is seeded for the
-- self-host workspace so a fresh clone can post to /webhook without editing SQL.
create table if not exists public.org_whatsapp_connections (
    id bigserial primary key,
    organization_id uuid not null references public.organizations(id) on delete cascade,
    broker_id text not null,
    phone_number text not null default '',
    instance_name text not null default '',
    is_active boolean not null default true,
    self_chat_enabled boolean not null default false,
    -- 'running' is the value the extraction consent gate accepts; anything
    -- else leaves the source queued and unextracted.
    extraction_status text not null default 'running',
    created_at timestamptz not null default now()
);
create unique index if not exists idx_org_whatsapp_connections_broker
    on public.org_whatsapp_connections(broker_id);
grant select, insert, update, delete on public.org_whatsapp_connections to service_role;
grant usage, select on sequence public.org_whatsapp_connections_id_seq to service_role;

-- ── Usage events ──────────────────────────────────────────────────────────
-- The MCP server records one row per successful assistant search, so assistant
-- usage can be counted apart from app usage. Same shape as
-- supabase/migrations/20261122130000_broker_usage_events.sql; this profile has
-- no dashboard over it, the point is that the write lands instead of failing
-- against a table that does not exist.
create table if not exists public.broker_usage_events (
  id bigserial primary key,
  tenant_id uuid not null,
  surface text not null check (surface in ('app', 'assistant')),
  action text not null check (action in ('search')),
  origin text not null check (origin in ('app', 'automation', 'assistant_unlabeled')),
  created_at timestamptz not null default now()
);
create index if not exists broker_usage_events_tenant_created_idx
  on public.broker_usage_events (tenant_id, created_at desc);
-- Production keeps this table away from client roles; the blanket grant above
-- would otherwise hand anon a read.
revoke all on table public.broker_usage_events from anon, authenticated;
grant select, insert on public.broker_usage_events to service_role;
grant usage, select on sequence public.broker_usage_events_id_seq to service_role;
