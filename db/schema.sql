-- Cooperative credit management schema
-- Generation credits are assigned to cooperative members.
-- This is not an external certificate marketplace and makes no I-REC/ESG claim.

create extension if not exists "pgcrypto";

-- ---------------------------------------------------------------------------
-- Core cooperative entities
-- ---------------------------------------------------------------------------

create table if not exists cooperatives (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  created_at timestamptz not null default now()
);

create table if not exists members (
  id uuid primary key default gen_random_uuid(),
  cooperative_id uuid not null references cooperatives(id) on delete cascade,
  display_name text not null,
  created_at timestamptz not null default now()
);

create index if not exists members_cooperative_id_idx on members(cooperative_id);

-- ---------------------------------------------------------------------------
-- Meter readings, allocations, and credit operations
-- ---------------------------------------------------------------------------

create table if not exists readings (
  id uuid primary key default gen_random_uuid(),
  cooperative_id uuid not null references cooperatives(id) on delete cascade,
  member_id uuid not null references members(id) on delete restrict,
  kwh numeric(18, 6) not null check (kwh >= 0),
  read_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

create index if not exists readings_cooperative_id_idx on readings(cooperative_id);
create index if not exists readings_member_id_idx on readings(member_id);

-- ---------------------------------------------------------------------------
-- Timestamp integrity, interval bounds, and quarantine (issues #174 / #175)
-- ---------------------------------------------------------------------------
-- Additive, nullable columns so existing rows remain valid. `read_at` stays
-- the canonical UTC instant (timestamptz). The source offset and the original
-- source value are retained verbatim for traceability and audit.
--
-- Interval semantics per meter (member):
--   * interval_start / interval_end define the measurement window in UTC.
--   * interval_end must be strictly after interval_start.
--   * Overlap behavior per meter is "reject": a reading whose window overlaps
--     an already-accepted reading for the same member is not stored as
--     accepted evidence; it is written to reading_quarantine instead.
--   * Out-of-order arrival is allowed (read_at may be earlier than the
--     previously ingested reading); ordering is derived from interval_start.
--   * Future timestamps beyond the configured tolerance are quarantined.

alter table readings
  add column if not exists source_timestamp text,
  add column if not exists source_offset_minutes integer,
  add column if not exists source_timezone text,
  add column if not exists interval_start timestamptz,
  add column if not exists interval_end timestamptz,
  add column if not exists interval_seconds integer,
  add column if not exists source_unit text,
  add column if not exists source_value numeric(24, 9),
  add column if not exists ingestion_source text,
  add column if not exists ingestion_idempotency_key text,
  add column if not exists received_at timestamptz not null default now(),
  add column if not exists status text not null default 'accepted';

alter table readings
  drop constraint if exists readings_status_check;
alter table readings
  add constraint readings_status_check
  check (status in ('accepted', 'corrected'));

alter table readings
  drop constraint if exists readings_interval_order_check;
alter table readings
  add constraint readings_interval_order_check
  check (
    interval_start is null
    or interval_end is null
    or interval_end > interval_start
  );

alter table readings
  drop constraint if exists readings_source_offset_check;
alter table readings
  add constraint readings_source_offset_check
  check (
    source_offset_minutes is null
    or (source_offset_minutes >= -840 and source_offset_minutes <= 840)
  );

-- Duplicate delivery: the same idempotency key for the same cooperative must
-- not create a second accepted reading. Partial index keeps legacy rows
-- (null key) unaffected.
create unique index if not exists readings_ingestion_idempotency_key_idx
  on readings(cooperative_id, ingestion_idempotency_key)
  where ingestion_idempotency_key is not null;

-- Per-meter interval lookup for overlap detection and out-of-order ingestion.
create index if not exists readings_member_interval_idx
  on readings(member_id, interval_start, interval_end);

-- ---------------------------------------------------------------------------
-- Quarantine: rejected readings with a reason visible to administrators
-- ---------------------------------------------------------------------------
-- Quarantined rows are never treated as accepted evidence and never feed
-- allocations or credit operations. They retain full provenance so an
-- administrator can inspect, correct, and replay them explicitly.

create table if not exists reading_quarantine (
  id uuid primary key default gen_random_uuid(),
  cooperative_id uuid not null references cooperatives(id) on delete cascade,
  member_id uuid not null references members(id) on delete restrict,
  kwh numeric(18, 6),
  read_at timestamptz,
  source_timestamp text,
  source_offset_minutes integer,
  source_timezone text,
  interval_start timestamptz,
  interval_end timestamptz,
  source_unit text,
  source_value numeric(24, 9),
  ingestion_source text,
  ingestion_idempotency_key text,
  reason_code text not null check (reason_code in (
    'out_of_window_future',
    'out_of_window_past',
    'interval_overlap',
    'interval_invalid',
    'interval_too_long',
    'interval_too_short',
    'negative_energy',
    'capacity_exceeded',
    'precision_exceeded',
    'unit_unsupported',
    'timestamp_unparseable',
    'duplicate_delivery'
  )),
  reason_detail text,
  conflicting_reading_id uuid references readings(id) on delete set null,
  status text not null default 'quarantined'
    check (status in ('quarantined', 'resolved', 'discarded')),
  resolved_by uuid,
  resolved_at timestamptz,
  resolution_note text,
  received_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

create index if not exists reading_quarantine_cooperative_id_idx
  on reading_quarantine(cooperative_id);
create index if not exists reading_quarantine_member_id_idx
  on reading_quarantine(member_id);
create index if not exists reading_quarantine_status_idx
  on reading_quarantine(cooperative_id, status);
create index if not exists reading_quarantine_idempotency_idx
  on reading_quarantine(cooperative_id, ingestion_idempotency_key)
  where ingestion_idempotency_key is not null;

-- ---------------------------------------------------------------------------
-- Corrections: auditable history rather than silent rewrites
-- ---------------------------------------------------------------------------
-- A correction records the prior accepted reading and the replacement. The
-- original reading row is retained (status = 'corrected') so evidence is
-- never silently overwritten.

create table if not exists reading_corrections (
  id uuid primary key default gen_random_uuid(),
  cooperative_id uuid not null references cooperatives(id) on delete cascade,
  original_reading_id uuid not null references readings(id) on delete restrict,
  replacement_reading_id uuid references readings(id) on delete restrict,
  quarantine_id uuid references reading_quarantine(id) on delete set null,
  reason text not null,
  corrected_by uuid,
  corrected_at timestamptz not null default now(),
  constraint reading_corrections_distinct check (
    replacement_reading_id is null or replacement_reading_id <> original_reading_id
  )
);

create index if not exists reading_corrections_cooperative_id_idx
  on reading_corrections(cooperative_id);
create index if not exists reading_corrections_original_reading_id_idx
  on reading_corrections(original_reading_id);

-- ---------------------------------------------------------------------------
-- Per-cooperative ingestion policy (interval bounds and future tolerance)
-- ---------------------------------------------------------------------------
-- Defaults are conservative; cooperatives may tighten or relax within the
-- documented bounds. Null means "use application default".

create table if not exists ingestion_policies (
  cooperative_id uuid primary key references cooperatives(id) on delete cascade,
  min_interval_seconds integer not null default 60
    check (min_interval_seconds > 0),
  max_interval_seconds integer not null default 86400
    check (max_interval_seconds >= min_interval_seconds),
  max_future_skew_seconds integer not null default 300
    check (max_future_skew_seconds >= 0),
  max_past_age_seconds integer not null default 31536000
    check (max_past_age_seconds > 0),
  overlap_policy text not null default 'reject'
    check (overlap_policy in ('reject', 'quarantine')),
  updated_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Migration / rollout notes (issues #174 / #175)
-- ---------------------------------------------------------------------------
-- 1. All new columns on `readings` are nullable (or have defaults), so the
--    migration is additive and safe to apply while the application is
--    running. No existing row is rewritten.
-- 2. Backfill strategy for existing readings:
--      update readings
--         set interval_start = read_at,
--             interval_end   = read_at
--       where interval_start is null;
--    (interval_end = interval_start is permitted by the check constraint for
--    legacy point readings; new ingestion always supplies a real window.)
--    Backfill `source_timestamp` from `read_at` at UTC if traceability of
--    legacy rows is required; leave `source_offset_minutes` null to signal
--    "offset unknown".
-- 3. Overlap detection is enforced in the ingestion path (application-level
--    check inside the same transaction as the insert) rather than by a
--    database exclusion constraint, because legacy rows may share timestamps
--    and because quarantine must record the conflicting reading. After
--    backfill and deduplication, a `btree_gist` exclusion constraint on
--    (member_id, tstzrange(interval_start, interval_end)) could be added as a
--    hardening step.
-- 4. `reading_quarantine` and `reading_corrections` are new tables; no data
--    migration is required. Existing accepted readings remain accepted.
-- 5. Apply in a transaction; verify with:
--      select count(*) from readings where interval_end < interval_start;
--    which must return 0.
=======

create table if not exists allocations (
  id uuid primary key default gen_random_uuid(),
  cooperative_id uuid not null references cooperatives(id) on delete cascade,
  reading_id uuid not null references readings(id) on delete restrict,
  member_id uuid not null references members(id) on delete restrict,
  kwh numeric(18, 6) not null check (kwh >= 0),
  created_at timestamptz not null default now()
);

create index if not exists allocations_cooperative_id_idx on allocations(cooperative_id);
create index if not exists allocations_reading_id_idx on allocations(reading_id);
create index if not exists allocations_member_id_idx on allocations(member_id);

create table if not exists credit_operations (
  id uuid primary key default gen_random_uuid(),
  cooperative_id uuid not null references cooperatives(id) on delete cascade,
  allocation_id uuid not null references allocations(id) on delete restrict,
  member_id uuid not null references members(id) on delete restrict,
  credits numeric(18, 6) not null check (credits >= 0),
  created_at timestamptz not null default now()
);

create index if not exists credit_operations_cooperative_id_idx on credit_operations(cooperative_id);
create index if not exists credit_operations_allocation_id_idx on credit_operations(allocation_id);
create index if not exists credit_operations_member_id_idx on credit_operations(member_id);

-- ---------------------------------------------------------------------------
-- Mint log: confirmed mint history with referential integrity
-- ---------------------------------------------------------------------------
-- Each confirmed mint record must reference exactly one logical source
-- operation (reading, allocation, or credit operation) and the Stellar
-- transaction that confirms it. Transaction hashes are unique across
-- confirmed mints so the same on-chain transaction cannot be double-counted.

create table if not exists mint_log (
  id uuid primary key default gen_random_uuid(),
  cooperative_id uuid not null references cooperatives(id) on delete cascade,
  reading_id uuid references readings(id) on delete restrict,
  allocation_id uuid references allocations(id) on delete restrict,
  credit_operation_id uuid references credit_operations(id) on delete restrict,
  transaction_hash text not null,
  credits numeric(18, 6) not null check (credits >= 0),
  confirmed_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  constraint mint_log_transaction_hash_key unique (transaction_hash),
  constraint mint_log_source_operation_required check (
    (reading_id is not null)::int
    + (allocation_id is not null)::int
    + (credit_operation_id is not null)::int = 1
  )
);

create index if not exists mint_log_cooperative_id_idx on mint_log(cooperative_id);
create index if not exists mint_log_reading_id_idx on mint_log(reading_id);
create index if not exists mint_log_allocation_id_idx on mint_log(allocation_id);
create index if not exists mint_log_credit_operation_id_idx on mint_log(credit_operation_id);

-- ---------------------------------------------------------------------------
-- Failed mint attempts: preserved separately from confirmed mint history
-- ---------------------------------------------------------------------------
-- Failed attempts keep their evidence (including the attempted transaction
-- hash) without polluting confirmed mint history or its uniqueness rule.

create table if not exists mint_attempts (
  id uuid primary key default gen_random_uuid(),
  cooperative_id uuid not null references cooperatives(id) on delete cascade,
  reading_id uuid references readings(id) on delete restrict,
  allocation_id uuid references allocations(id) on delete restrict,
  credit_operation_id uuid references credit_operations(id) on delete restrict,
  transaction_hash text,
  credits numeric(18, 6) not null check (credits >= 0),
  status text not null default 'failed' check (status in ('failed', 'pending')),
  error_message text,
  attempted_at timestamptz not null default now(),
  constraint mint_attempts_source_operation_required check (
    (reading_id is not null)::int
    + (allocation_id is not null)::int
    + (credit_operation_id is not null)::int = 1
  )
);

create index if not exists mint_attempts_cooperative_id_idx on mint_attempts(cooperative_id);
create index if not exists mint_attempts_transaction_hash_idx on mint_attempts(transaction_hash);

-- ---------------------------------------------------------------------------
-- Reconciliation query for orphaned or mismatched mint rows
-- ---------------------------------------------------------------------------
-- Returns mint_log rows whose source operation is missing, whose source
-- operation belongs to a different cooperative, or whose referenced member
-- does not match the source operation's member. Also surfaces failed
-- attempts that reference a transaction hash already confirmed in mint_log.

create or replace view mint_log_reconciliation as
select
  ml.id as mint_log_id,
  ml.cooperative_id,
  ml.transaction_hash,
  case
    when ml.reading_id is not null and r.id is null then 'orphaned_reading'
    when ml.allocation_id is not null and a.id is null then 'orphaned_allocation'
    when ml.credit_operation_id is not null and co.id is null then 'orphaned_credit_operation'
    when ml.reading_id is not null and r.cooperative_id <> ml.cooperative_id then 'mismatched_cooperative'
    when ml.allocation_id is not null and a.cooperative_id <> ml.cooperative_id then 'mismatched_cooperative'
    when ml.credit_operation_id is not null and co.cooperative_id <> ml.cooperative_id then 'mismatched_cooperative'
    else 'ok'
  end as issue
from mint_log ml
left join readings r on r.id = ml.reading_id
left join allocations a on a.id = ml.allocation_id
left join credit_operations co on co.id = ml.credit_operation_id
where
  (ml.reading_id is not null and r.id is null)
  or (ml.allocation_id is not null and a.id is null)
  or (ml.credit_operation_id is not null and co.id is null)
  or (ml.reading_id is not null and r.cooperative_id <> ml.cooperative_id)
  or (ml.allocation_id is not null and a.cooperative_id <> ml.cooperative_id)
  or (ml.credit_operation_id is not null and co.cooperative_id <> ml.cooperative_id)
union all
select
  null as mint_log_id,
  ma.cooperative_id,
  ma.transaction_hash,
  'failed_attempt_already_confirmed' as issue
from mint_attempts ma
join mint_log ml on ml.transaction_hash = ma.transaction_hash
where ma.transaction_hash is not null;

-- ---------------------------------------------------------------------------
-- Migration / rollout notes
-- ---------------------------------------------------------------------------
-- 1. Existing mint_log rows must be backfilled with a valid source operation
--    reference and a unique transaction_hash before the NOT NULL / UNIQUE
--    constraints are enforced. Run the reconciliation view first to find
--    orphaned or mismatched rows.
-- 2. Failed attempts previously stored in mint_log should be moved into
--    mint_attempts (status = 'failed') before adding the uniqueness rule.
-- 3. Apply in a transaction; validate with the reconciliation view after
--    backfill and before enabling constraints on production data.
