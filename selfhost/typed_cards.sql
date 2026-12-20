-- ── Typed cards ─────────────────────────────────────────────────────────
-- The extraction pipeline routes each parsed card to one of eight typed
-- tables by asset type and transaction type (storage/supabase.py: _typed_route)
-- and writes it with save_typed_listing. These are the production table
-- definitions, copied from the migrations that own them:
--   supabase/migrations/20260803020000_typed_extraction_schemas.sql
--   supabase/migrations/20260806182958_extend_residential_rent_listing_schema.sql
--   supabase/migrations/20260806190000_extend_residential_sale_listing_schema.sql
--   supabase/migrations/20260807090000_extend_commercial_rent_listing_schema.sql
--   supabase/migrations/20260807100000_extend_commercial_sale_listing_schema.sql
--   supabase/migrations/20260807110000_extend_commercial_rent_requirement_schema.sql
--   supabase/migrations/20260807150000_extend_commercial_rent_requirement_operational_fields.sql
--   supabase/migrations/20260811033000_locality_quality_backfill.sql
--   supabase/migrations/20260830140000_source_notes_for_unstructured_evidence.sql
--   supabase/migrations/20260907193000_expand_commercial_office_facts.sql
--
-- Left out of the copy: row level security and its policies (this profile
-- connects as the table owner), the backfill inserts, triggers, and the
-- parsed_output cutover. Kept: every column the writer sends, so a card never
-- fails on a column its route does not use, and the unique source_fingerprint
-- index that makes a reprocessed message an update instead of a duplicate.

create table if not exists public.residential_sale_listings (
  id bigint generated always as identity primary key, raw_message_id bigint not null references public.raw_messages(id) on delete cascade,
  tenant_id uuid references public.organizations(id), listing_index integer not null default 0, source_fingerprint text not null unique,
  asset_type text not null default 'residential' check (asset_type='residential'), transaction_type text not null default 'sale' check (transaction_type='sale'),
  building_name text, locality_raw text, locality_resolved text, micro_market text, locality_confidence text default 'low' check (locality_confidence in ('high','medium','low')), landmark_name text, street_name text,
  broker_id bigint references public.brokers(id), broker_name text, broker_phone text, group_name text,
  summary_title text, normalized_message text, raw_payload jsonb default '{}'::jsonb, ai_extraction jsonb, deal_tags text[] default '{}', additional_charges jsonb default '[]', validation_flags jsonb default '[]', needs_review boolean not null default false, extraction_confidence text default 'medium' check (extraction_confidence in ('high','medium','low')), corrected_fields text[] default '{}', correction_confidence numeric, corrected_at timestamptz, created_at timestamptz not null default now(), updated_at timestamptz not null default now(), legacy_source_id bigint,
  bhk numeric check (bhk is null or bhk>0), configuration_type text, bathroom_count integer, carpet_area_sqft numeric, built_up_area_sqft numeric, super_built_up_area_sqft numeric, area_raw_text text,
  total_asking_price numeric, price_per_sqft numeric, price_basis text, price_raw_text text, price_qualifier text,
  stamp_duty_amount numeric, stamp_duty_applicable boolean, registration_amount numeric, registration_applicable boolean, gst_amount numeric, gst_applicable boolean, gst_rate numeric, plc_amount numeric, plc_applicable boolean, plc_per_sqft numeric, floor_rise_amount numeric, floor_rise_applicable boolean, floor_rise_per_sqft numeric, society_transfer_amount numeric, society_transfer_applicable boolean, development_charges_amount numeric, development_charges_applicable boolean, sinking_fund_amount numeric, sinking_fund_applicable boolean, property_tax_annual numeric, property_tax_applicable boolean,
  token_amount numeric, payment_plan text, payment_plan_details text, transaction_nature text, furnishing_status text, possession_status text, possession_date date, age_of_property text, car_parking_count integer, parking_type text, floor_range text, building_amenities text[] default '{}', unit_amenities text[] default '{}', amenities_unverified_claim text, oc_status text, rera_registered boolean, rera_number text, bank_loan_eligible boolean, title_status text, occupancy_status text, property_view text, orientation text, society_restrictions text[] default '{}', society_maintenance_amount numeric, society_maintenance_applicable boolean, society_maintenance_unit text, brokerage_type text, developer_name text
);;

create table if not exists public.residential_rent_listings (
  id bigint generated always as identity primary key, raw_message_id bigint not null references public.raw_messages(id) on delete cascade, tenant_id uuid references public.organizations(id), listing_index integer not null default 0, source_fingerprint text not null unique,
  asset_type text not null default 'residential' check (asset_type='residential'), transaction_type text not null default 'rent' check (transaction_type='rent'),
  building_name text, locality_raw text, locality_resolved text, micro_market text, locality_confidence text default 'low' check (locality_confidence in ('high','medium','low')), landmark_name text, street_name text, broker_id bigint references public.brokers(id), broker_name text, broker_phone text, group_name text, summary_title text, normalized_message text, raw_payload jsonb default '{}', ai_extraction jsonb, deal_tags text[] default '{}', additional_charges jsonb default '[]', validation_flags jsonb default '[]', needs_review boolean not null default false, extraction_confidence text default 'medium' check (extraction_confidence in ('high','medium','low')), corrected_fields text[] default '{}', correction_confidence numeric, corrected_at timestamptz, created_at timestamptz not null default now(), updated_at timestamptz not null default now(), legacy_source_id bigint,
  bhk numeric, configuration_type text, bathroom_count integer, carpet_area_sqft numeric, built_up_area_sqft numeric, area_raw_text text, monthly_rent numeric, rent_per_sqft numeric, price_basis text, price_raw_text text, price_qualifier text, deposit_amount numeric, deposit_months numeric, deposit_applicable boolean, deposit_raw_text text, furnishing_status text, possession_status text, available_from date, car_parking_count integer, parking_type text, floor_range text, building_amenities text[] default '{}', unit_amenities text[] default '{}', amenities_unverified_claim text, pet_policy text, tenant_type_preference text, sharing_allowed text, tenant_nationality_preference text, company_lease_criteria jsonb, food_preference text, lease_term_type text, lock_in_period_months integer, notice_period_months integer, society_restrictions text[] default '{}', painting_charges_rule text, society_maintenance_amount numeric, society_maintenance_applicable boolean, society_maintenance_unit text, electricity_type text, property_view text, brokerage_type text
);;

create table if not exists public.commercial_sale_listings (
  id bigint generated always as identity primary key, raw_message_id bigint not null references public.raw_messages(id) on delete cascade, tenant_id uuid references public.organizations(id), listing_index integer not null default 0, source_fingerprint text not null unique,
  asset_type text not null default 'commercial' check (asset_type='commercial'), transaction_type text not null default 'sale' check (transaction_type='sale'),
  building_name text, locality_raw text, locality_resolved text, micro_market text, locality_confidence text default 'low' check (locality_confidence in ('high','medium','low')), landmark_name text, street_name text, broker_id bigint references public.brokers(id), broker_name text, broker_phone text, group_name text, summary_title text, normalized_message text, raw_payload jsonb default '{}', ai_extraction jsonb, deal_tags text[] default '{}', additional_charges jsonb default '[]', validation_flags jsonb default '[]', needs_review boolean not null default false, extraction_confidence text default 'medium' check (extraction_confidence in ('high','medium','low')), corrected_fields text[] default '{}', correction_confidence numeric, corrected_at timestamptz, created_at timestamptz not null default now(), updated_at timestamptz not null default now(), legacy_source_id bigint,
  commercial_use_type text not null default 'mixed_use', carpet_area_sqft numeric, built_up_area_sqft numeric, chargeable_area_sqft numeric, super_built_up_area_sqft numeric, mezzanine_area_sqft numeric, saleable_area_sqft numeric, area_raw_text text, total_asking_price numeric, price_per_sqft numeric, price_basis text, price_raw_text text, price_qualifier text, stamp_duty_amount numeric, stamp_duty_applicable boolean, registration_amount numeric, registration_applicable boolean, gst_amount numeric, gst_applicable boolean, gst_rate numeric, plc_amount numeric, plc_applicable boolean, floor_rise_amount numeric, floor_rise_applicable boolean, society_transfer_amount numeric, society_transfer_applicable boolean, development_charges_amount numeric, development_charges_applicable boolean, property_tax_annual numeric, property_tax_applicable boolean, token_amount numeric, payment_plan text, payment_plan_details text, transaction_nature text, fitout_status text, ceiling_height text, floor_level text, floor_range text, floor_count integer, has_mezzanine boolean default false, has_staircase boolean default false, car_parking_count integer, parking_type text, parking_charges_amount numeric, parking_charges_applicable boolean, parking_charges_unit text, oc_status text, rera_registered boolean, rera_number text, bank_loan_eligible boolean, title_status text, occupancy_status text, building_amenities text[] default '{}', has_central_ac boolean, has_power_backup boolean, has_lift boolean, lift_count integer, cabin_count integer, workstation_count integer, conference_room_count integer, meeting_room_count integer, washroom_count integer, pantry_type text, reception_area boolean default false, server_room boolean default false, storage_area boolean default false, power_load_kw numeric, society_maintenance_amount numeric, society_maintenance_applicable boolean, brokerage_type text, developer_name text
);;

create table if not exists public.commercial_rent_listings (
  id bigint generated always as identity primary key, raw_message_id bigint not null references public.raw_messages(id) on delete cascade, tenant_id uuid references public.organizations(id), listing_index integer not null default 0, source_fingerprint text not null unique,
  asset_type text not null default 'commercial' check (asset_type='commercial'), transaction_type text not null default 'rent' check (transaction_type='rent'),
  building_name text, locality_raw text, locality_resolved text, micro_market text, locality_confidence text default 'low' check (locality_confidence in ('high','medium','low')), landmark_name text, street_name text, broker_id bigint references public.brokers(id), broker_name text, broker_phone text, group_name text, summary_title text, normalized_message text, raw_payload jsonb default '{}', ai_extraction jsonb, deal_tags text[] default '{}', additional_charges jsonb default '[]', validation_flags jsonb default '[]', needs_review boolean not null default false, extraction_confidence text default 'medium' check (extraction_confidence in ('high','medium','low')), corrected_fields text[] default '{}', correction_confidence numeric, corrected_at timestamptz, created_at timestamptz not null default now(), updated_at timestamptz not null default now(), legacy_source_id bigint,
  commercial_use_type text not null default 'mixed_use', carpet_area_sqft numeric, built_up_area_sqft numeric, chargeable_area_sqft numeric, mezzanine_area_sqft numeric, area_raw_text text, monthly_rent numeric, rent_per_sqft numeric, price_basis text, price_raw_text text, price_qualifier text, deposit_amount numeric, deposit_months numeric, deposit_applicable boolean, deposit_raw_text text, fitout_status text, ceiling_height text, floor_level text, floor_range text, floor_count integer, has_mezzanine boolean default false, car_parking_count integer, parking_type text, parking_charges_amount numeric, parking_charges_applicable boolean, parking_charges_unit text, oc_status text, building_amenities text[] default '{}', has_central_ac boolean, has_power_backup boolean, has_lift boolean, cabin_count integer, workstation_count integer, conference_room_count integer, meeting_room_count integer, washroom_count integer, pantry_type text, reception_area boolean default false, server_room boolean default false, storage_area boolean default false, power_load_kw numeric, cam_amount numeric, cam_applicable boolean, cam_unit text, society_maintenance_amount numeric, society_maintenance_applicable boolean, property_tax_amount numeric, property_tax_applicable boolean, electricity_type text, lease_term_type text, lock_in_period_months integer, notice_period_months integer, escalation_pct numeric, escalation_frequency text, escalation_type text, rent_free_period_months integer, fitout_period_months integer, lease_deed_type text, sub_leasing_allowed boolean, brokerage_type text
);;

create table if not exists public.residential_sale_requirements (like public.residential_sale_listings including defaults excluding constraints, constraint residential_sale_requirements_asset check (asset_type='residential'), constraint residential_sale_requirements_tx check (transaction_type='sale'), constraint residential_sale_requirements_pk primary key (id));;

create table if not exists public.residential_rent_requirements (like public.residential_sale_requirements including defaults excluding constraints, constraint residential_rent_requirements_asset check (asset_type='residential'), constraint residential_rent_requirements_tx check (transaction_type='rent'), constraint residential_rent_requirements_pk primary key (id));;

create table if not exists public.commercial_sale_requirements (like public.residential_sale_requirements including defaults excluding constraints, constraint commercial_sale_requirements_asset check (asset_type='commercial'), constraint commercial_sale_requirements_tx check (transaction_type='sale'), constraint commercial_sale_requirements_pk primary key (id));;

create table if not exists public.commercial_rent_requirements (like public.commercial_sale_requirements including defaults excluding constraints, constraint commercial_rent_requirements_asset check (asset_type='commercial'), constraint commercial_rent_requirements_tx check (transaction_type='rent'), constraint commercial_rent_requirements_pk primary key (id));;

-- Requirement ids: LIKE does not copy the identity definition.
do $$ declare t text; begin
  foreach t in array array['residential_sale_requirements','residential_rent_requirements','commercial_sale_requirements','commercial_rent_requirements'] loop
    begin execute format('alter table public.%I alter column id add generated by default as identity', t);
    exception when others then null; end;
  end loop;
end $$;

-- Columns later migrations add, applied to the whole family so a route
-- never depends on which table happened to receive the column first.
alter table public.residential_sale_listings add column if not exists accounts_area boolean;
alter table public.residential_rent_listings add column if not exists accounts_area boolean;
alter table public.commercial_sale_listings add column if not exists accounts_area boolean;
alter table public.commercial_rent_listings add column if not exists accounts_area boolean;
alter table public.residential_sale_listings add column if not exists area_max_sqft numeric;
alter table public.residential_rent_listings add column if not exists area_max_sqft numeric;
alter table public.commercial_sale_listings add column if not exists area_max_sqft numeric;
alter table public.commercial_rent_listings add column if not exists area_max_sqft numeric;
alter table public.residential_sale_listings add column if not exists area_min_sqft numeric;
alter table public.residential_rent_listings add column if not exists area_min_sqft numeric;
alter table public.commercial_sale_listings add column if not exists area_min_sqft numeric;
alter table public.commercial_rent_listings add column if not exists area_min_sqft numeric;
alter table public.residential_sale_listings add column if not exists automatic_shutter_count integer;
alter table public.residential_rent_listings add column if not exists automatic_shutter_count integer;
alter table public.commercial_sale_listings add column if not exists automatic_shutter_count integer;
alter table public.commercial_rent_listings add column if not exists automatic_shutter_count integer;
alter table public.residential_sale_listings add column if not exists availability_date_raw text;
alter table public.residential_rent_listings add column if not exists availability_date_raw text;
alter table public.commercial_sale_listings add column if not exists availability_date_raw text;
alter table public.commercial_rent_listings add column if not exists availability_date_raw text;
alter table public.residential_sale_listings add column if not exists availability_status text;
alter table public.residential_rent_listings add column if not exists availability_status text;
alter table public.commercial_sale_listings add column if not exists availability_status text;
alter table public.commercial_rent_listings add column if not exists availability_status text;
alter table public.residential_sale_listings add column if not exists balcony_area_raw_text text;
alter table public.residential_rent_listings add column if not exists balcony_area_raw_text text;
alter table public.commercial_sale_listings add column if not exists balcony_area_raw_text text;
alter table public.commercial_rent_listings add column if not exists balcony_area_raw_text text;
alter table public.residential_sale_listings add column if not exists balcony_area_sqft numeric;
alter table public.residential_rent_listings add column if not exists balcony_area_sqft numeric;
alter table public.commercial_sale_listings add column if not exists balcony_area_sqft numeric;
alter table public.commercial_rent_listings add column if not exists balcony_area_sqft numeric;
alter table public.residential_sale_listings add column if not exists balcony_present boolean;
alter table public.residential_rent_listings add column if not exists balcony_present boolean;
alter table public.commercial_sale_listings add column if not exists balcony_present boolean;
alter table public.commercial_rent_listings add column if not exists balcony_present boolean;
alter table public.residential_sale_listings add column if not exists banquet_hall_count integer;
alter table public.residential_rent_listings add column if not exists banquet_hall_count integer;
alter table public.commercial_sale_listings add column if not exists banquet_hall_count integer;
alter table public.commercial_rent_listings add column if not exists banquet_hall_count integer;
alter table public.residential_sale_listings add column if not exists bar_facility boolean;
alter table public.residential_rent_listings add column if not exists bar_facility boolean;
alter table public.commercial_sale_listings add column if not exists bar_facility boolean;
alter table public.commercial_rent_listings add column if not exists bar_facility boolean;
alter table public.residential_sale_listings add column if not exists broker_company text;
alter table public.residential_rent_listings add column if not exists broker_company text;
alter table public.commercial_sale_listings add column if not exists broker_company text;
alter table public.commercial_rent_listings add column if not exists broker_company text;
alter table public.residential_sale_listings add column if not exists broker_rera_number text;
alter table public.residential_rent_listings add column if not exists broker_rera_number text;
alter table public.commercial_sale_listings add column if not exists broker_rera_number text;
alter table public.commercial_rent_listings add column if not exists broker_rera_number text;
alter table public.residential_sale_listings add column if not exists brokerage_context text;
alter table public.residential_rent_listings add column if not exists brokerage_context text;
alter table public.commercial_sale_listings add column if not exists brokerage_context text;
alter table public.commercial_rent_listings add column if not exists brokerage_context text;
alter table public.residential_sale_listings add column if not exists brokerage_terms_raw text;
alter table public.residential_rent_listings add column if not exists brokerage_terms_raw text;
alter table public.commercial_sale_listings add column if not exists brokerage_terms_raw text;
alter table public.commercial_rent_listings add column if not exists brokerage_terms_raw text;
alter table public.residential_sale_listings add column if not exists cafeteria_seat_count integer;
alter table public.residential_rent_listings add column if not exists cafeteria_seat_count integer;
alter table public.commercial_sale_listings add column if not exists cafeteria_seat_count integer;
alter table public.commercial_rent_listings add column if not exists cafeteria_seat_count integer;
alter table public.residential_sale_listings add column if not exists can_sell_separately boolean;
alter table public.residential_rent_listings add column if not exists can_sell_separately boolean;
alter table public.commercial_sale_listings add column if not exists can_sell_separately boolean;
alter table public.commercial_rent_listings add column if not exists can_sell_separately boolean;
alter table public.residential_sale_listings add column if not exists ceo_cabin_present boolean;
alter table public.residential_rent_listings add column if not exists ceo_cabin_present boolean;
alter table public.commercial_sale_listings add column if not exists ceo_cabin_present boolean;
alter table public.commercial_rent_listings add column if not exists ceo_cabin_present boolean;
alter table public.residential_sale_listings add column if not exists client_profile_required boolean;
alter table public.residential_rent_listings add column if not exists client_profile_required boolean;
alter table public.commercial_sale_listings add column if not exists client_profile_required boolean;
alter table public.commercial_rent_listings add column if not exists client_profile_required boolean;
alter table public.residential_sale_listings add column if not exists co_brokered boolean;
alter table public.residential_rent_listings add column if not exists co_brokered boolean;
alter table public.commercial_sale_listings add column if not exists co_brokered boolean;
alter table public.commercial_rent_listings add column if not exists co_brokered boolean;
alter table public.residential_sale_listings add column if not exists computed_price_confidence text;
alter table public.residential_rent_listings add column if not exists computed_price_confidence text;
alter table public.commercial_sale_listings add column if not exists computed_price_confidence text;
alter table public.commercial_rent_listings add column if not exists computed_price_confidence text;
alter table public.residential_sale_listings add column if not exists computed_total_asking_price numeric;
alter table public.residential_rent_listings add column if not exists computed_total_asking_price numeric;
alter table public.commercial_sale_listings add column if not exists computed_total_asking_price numeric;
alter table public.commercial_rent_listings add column if not exists computed_total_asking_price numeric;
alter table public.residential_sale_listings add column if not exists conference_room_capacity integer;
alter table public.residential_rent_listings add column if not exists conference_room_capacity integer;
alter table public.commercial_sale_listings add column if not exists conference_room_capacity integer;
alter table public.commercial_rent_listings add column if not exists conference_room_capacity integer;
alter table public.residential_sale_listings add column if not exists configuration_details text;
alter table public.residential_rent_listings add column if not exists configuration_details text;
alter table public.commercial_sale_listings add column if not exists configuration_details text;
alter table public.commercial_rent_listings add column if not exists configuration_details text;
alter table public.residential_sale_listings add column if not exists contact_instructions text;
alter table public.residential_rent_listings add column if not exists contact_instructions text;
alter table public.commercial_sale_listings add column if not exists contact_instructions text;
alter table public.commercial_rent_listings add column if not exists contact_instructions text;
alter table public.residential_sale_listings add column if not exists contacts jsonb default '[]'::jsonb;
alter table public.residential_rent_listings add column if not exists contacts jsonb default '[]'::jsonb;
alter table public.commercial_sale_listings add column if not exists contacts jsonb default '[]'::jsonb;
alter table public.commercial_rent_listings add column if not exists contacts jsonb default '[]'::jsonb;
alter table public.residential_sale_listings add column if not exists covered_terrace_area_sqft numeric;
alter table public.residential_rent_listings add column if not exists covered_terrace_area_sqft numeric;
alter table public.commercial_sale_listings add column if not exists covered_terrace_area_sqft numeric;
alter table public.commercial_rent_listings add column if not exists covered_terrace_area_sqft numeric;
alter table public.residential_sale_listings add column if not exists cubicle_count integer;
alter table public.residential_rent_listings add column if not exists cubicle_count integer;
alter table public.commercial_sale_listings add column if not exists cubicle_count integer;
alter table public.commercial_rent_listings add column if not exists cubicle_count integer;
alter table public.residential_sale_listings add column if not exists current_bhk numeric;
alter table public.residential_rent_listings add column if not exists current_bhk numeric;
alter table public.commercial_sale_listings add column if not exists current_bhk numeric;
alter table public.commercial_rent_listings add column if not exists current_bhk numeric;
alter table public.residential_sale_listings add column if not exists director_cabin_count integer;
alter table public.residential_rent_listings add column if not exists director_cabin_count integer;
alter table public.commercial_sale_listings add column if not exists director_cabin_count integer;
alter table public.commercial_rent_listings add column if not exists director_cabin_count integer;
alter table public.residential_sale_listings add column if not exists entrance_count integer;
alter table public.residential_rent_listings add column if not exists entrance_count integer;
alter table public.commercial_sale_listings add column if not exists entrance_count integer;
alter table public.commercial_rent_listings add column if not exists entrance_count integer;
alter table public.residential_sale_listings add column if not exists fee_sharing_required boolean;
alter table public.residential_rent_listings add column if not exists fee_sharing_required boolean;
alter table public.commercial_sale_listings add column if not exists fee_sharing_required boolean;
alter table public.commercial_rent_listings add column if not exists fee_sharing_required boolean;
alter table public.residential_sale_listings add column if not exists floor_label text;
alter table public.residential_rent_listings add column if not exists floor_label text;
alter table public.commercial_sale_listings add column if not exists floor_label text;
alter table public.commercial_rent_listings add column if not exists floor_label text;
alter table public.residential_sale_listings add column if not exists floor_max integer;
alter table public.residential_rent_listings add column if not exists floor_max integer;
alter table public.commercial_sale_listings add column if not exists floor_max integer;
alter table public.commercial_rent_listings add column if not exists floor_max integer;
alter table public.residential_sale_listings add column if not exists floor_min integer;
alter table public.residential_rent_listings add column if not exists floor_min integer;
alter table public.commercial_sale_listings add column if not exists floor_min integer;
alter table public.commercial_rent_listings add column if not exists floor_min integer;
alter table public.residential_sale_listings add column if not exists floor_plate_sqft numeric;
alter table public.residential_rent_listings add column if not exists floor_plate_sqft numeric;
alter table public.commercial_sale_listings add column if not exists floor_plate_sqft numeric;
alter table public.commercial_rent_listings add column if not exists floor_plate_sqft numeric;
alter table public.residential_sale_listings add column if not exists frontage_ft numeric;
alter table public.residential_rent_listings add column if not exists frontage_ft numeric;
alter table public.commercial_sale_listings add column if not exists frontage_ft numeric;
alter table public.commercial_rent_listings add column if not exists frontage_ft numeric;
alter table public.residential_sale_listings add column if not exists gents_washroom_count integer;
alter table public.residential_rent_listings add column if not exists gents_washroom_count integer;
alter table public.commercial_sale_listings add column if not exists gents_washroom_count integer;
alter table public.commercial_rent_listings add column if not exists gents_washroom_count integer;
alter table public.residential_sale_listings add column if not exists has_lift boolean;
alter table public.residential_rent_listings add column if not exists has_lift boolean;
alter table public.commercial_sale_listings add column if not exists has_lift boolean;
alter table public.commercial_rent_listings add column if not exists has_lift boolean;
alter table public.residential_sale_listings add column if not exists heritage_space boolean;
alter table public.residential_rent_listings add column if not exists heritage_space boolean;
alter table public.commercial_sale_listings add column if not exists heritage_space boolean;
alter table public.commercial_rent_listings add column if not exists heritage_space boolean;
alter table public.residential_sale_listings add column if not exists ideal_for text;
alter table public.residential_rent_listings add column if not exists ideal_for text;
alter table public.commercial_sale_listings add column if not exists ideal_for text;
alter table public.commercial_rent_listings add column if not exists ideal_for text;
alter table public.residential_sale_listings add column if not exists inspection_notice_minutes integer;
alter table public.residential_rent_listings add column if not exists inspection_notice_minutes integer;
alter table public.commercial_sale_listings add column if not exists inspection_notice_minutes integer;
alter table public.commercial_rent_listings add column if not exists inspection_notice_minutes integer;
alter table public.residential_sale_listings add column if not exists is_combination_unit boolean;
alter table public.residential_rent_listings add column if not exists is_combination_unit boolean;
alter table public.commercial_sale_listings add column if not exists is_combination_unit boolean;
alter table public.commercial_rent_listings add column if not exists is_combination_unit boolean;
alter table public.residential_sale_listings add column if not exists is_converted_unit boolean;
alter table public.residential_rent_listings add column if not exists is_converted_unit boolean;
alter table public.commercial_sale_listings add column if not exists is_converted_unit boolean;
alter table public.commercial_rent_listings add column if not exists is_converted_unit boolean;
alter table public.residential_sale_listings add column if not exists ladies_washroom_count integer;
alter table public.residential_rent_listings add column if not exists ladies_washroom_count integer;
alter table public.commercial_sale_listings add column if not exists ladies_washroom_count integer;
alter table public.commercial_rent_listings add column if not exists ladies_washroom_count integer;
alter table public.residential_sale_listings add column if not exists lease_term_max_months integer;
alter table public.residential_rent_listings add column if not exists lease_term_max_months integer;
alter table public.commercial_sale_listings add column if not exists lease_term_max_months integer;
alter table public.commercial_rent_listings add column if not exists lease_term_max_months integer;
alter table public.residential_sale_listings add column if not exists lease_term_min_months integer;
alter table public.residential_rent_listings add column if not exists lease_term_min_months integer;
alter table public.commercial_sale_listings add column if not exists lease_term_min_months integer;
alter table public.commercial_rent_listings add column if not exists lease_term_min_months integer;
alter table public.residential_sale_listings add column if not exists lease_term_raw_text text;
alter table public.residential_rent_listings add column if not exists lease_term_raw_text text;
alter table public.commercial_sale_listings add column if not exists lease_term_raw_text text;
alter table public.commercial_rent_listings add column if not exists lease_term_raw_text text;
alter table public.residential_sale_listings add column if not exists license_type text;
alter table public.residential_rent_listings add column if not exists license_type text;
alter table public.commercial_sale_listings add column if not exists license_type text;
alter table public.commercial_rent_listings add column if not exists license_type text;
alter table public.residential_sale_listings add column if not exists locality_id bigint references public.locality_reference(id);
alter table public.residential_rent_listings add column if not exists locality_id bigint references public.locality_reference(id);
alter table public.commercial_sale_listings add column if not exists locality_id bigint references public.locality_reference(id);
alter table public.commercial_rent_listings add column if not exists locality_id bigint references public.locality_reference(id);
alter table public.residential_sale_listings add column if not exists locality_match_status text;
alter table public.residential_rent_listings add column if not exists locality_match_status text;
alter table public.commercial_sale_listings add column if not exists locality_match_status text;
alter table public.commercial_rent_listings add column if not exists locality_match_status text;
alter table public.residential_sale_listings add column if not exists lounge_area boolean;
alter table public.residential_rent_listings add column if not exists lounge_area boolean;
alter table public.commercial_sale_listings add column if not exists lounge_area boolean;
alter table public.commercial_rent_listings add column if not exists lounge_area boolean;
alter table public.residential_sale_listings add column if not exists manager_cabin_count integer;
alter table public.residential_rent_listings add column if not exists manager_cabin_count integer;
alter table public.commercial_sale_listings add column if not exists manager_cabin_count integer;
alter table public.commercial_rent_listings add column if not exists manager_cabin_count integer;
alter table public.residential_sale_listings add column if not exists meeting_room_capacity integer;
alter table public.residential_rent_listings add column if not exists meeting_room_capacity integer;
alter table public.commercial_sale_listings add column if not exists meeting_room_capacity integer;
alter table public.commercial_rent_listings add column if not exists meeting_room_capacity integer;
alter table public.residential_sale_listings add column if not exists operational_status text;
alter table public.residential_rent_listings add column if not exists operational_status text;
alter table public.commercial_sale_listings add column if not exists operational_status text;
alter table public.commercial_rent_listings add column if not exists operational_status text;
alter table public.residential_sale_listings add column if not exists original_bhk numeric;
alter table public.residential_rent_listings add column if not exists original_bhk numeric;
alter table public.commercial_sale_listings add column if not exists original_bhk numeric;
alter table public.commercial_rent_listings add column if not exists original_bhk numeric;
alter table public.residential_sale_listings add column if not exists otla_area_raw_text text;
alter table public.residential_rent_listings add column if not exists otla_area_raw_text text;
alter table public.commercial_sale_listings add column if not exists otla_area_raw_text text;
alter table public.commercial_rent_listings add column if not exists otla_area_raw_text text;
alter table public.residential_sale_listings add column if not exists otla_area_sqft numeric;
alter table public.residential_rent_listings add column if not exists otla_area_sqft numeric;
alter table public.commercial_sale_listings add column if not exists otla_area_sqft numeric;
alter table public.commercial_rent_listings add column if not exists otla_area_sqft numeric;
alter table public.residential_sale_listings add column if not exists parking_details jsonb default '{}'::jsonb;
alter table public.residential_rent_listings add column if not exists parking_details jsonb default '{}'::jsonb;
alter table public.commercial_sale_listings add column if not exists parking_details jsonb default '{}'::jsonb;
alter table public.commercial_rent_listings add column if not exists parking_details jsonb default '{}'::jsonb;
alter table public.residential_sale_listings add column if not exists permitted_use_types text[] default '{}';
alter table public.residential_rent_listings add column if not exists permitted_use_types text[] default '{}';
alter table public.commercial_sale_listings add column if not exists permitted_use_types text[] default '{}';
alter table public.commercial_rent_listings add column if not exists permitted_use_types text[] default '{}';
alter table public.residential_sale_listings add column if not exists play_area boolean;
alter table public.residential_rent_listings add column if not exists play_area boolean;
alter table public.commercial_sale_listings add column if not exists play_area boolean;
alter table public.commercial_rent_listings add column if not exists play_area boolean;
alter table public.residential_sale_listings add column if not exists plus_one_deal boolean;
alter table public.residential_rent_listings add column if not exists plus_one_deal boolean;
alter table public.commercial_sale_listings add column if not exists plus_one_deal boolean;
alter table public.commercial_rent_listings add column if not exists plus_one_deal boolean;
alter table public.residential_sale_listings add column if not exists price_math jsonb default '{}'::jsonb;
alter table public.residential_rent_listings add column if not exists price_math jsonb default '{}'::jsonb;
alter table public.commercial_sale_listings add column if not exists price_math jsonb default '{}'::jsonb;
alter table public.commercial_rent_listings add column if not exists price_math jsonb default '{}'::jsonb;
alter table public.residential_sale_listings add column if not exists project_inventory boolean default false;
alter table public.residential_rent_listings add column if not exists project_inventory boolean default false;
alter table public.commercial_sale_listings add column if not exists project_inventory boolean default false;
alter table public.commercial_rent_listings add column if not exists project_inventory boolean default false;
alter table public.residential_sale_listings add column if not exists project_status text;
alter table public.residential_rent_listings add column if not exists project_status text;
alter table public.commercial_sale_listings add column if not exists project_status text;
alter table public.commercial_rent_listings add column if not exists project_status text;
alter table public.residential_sale_listings add column if not exists reception_area boolean default false;
alter table public.residential_rent_listings add column if not exists reception_area boolean default false;
alter table public.commercial_sale_listings add column if not exists reception_area boolean default false;
alter table public.commercial_rent_listings add column if not exists reception_area boolean default false;
alter table public.residential_sale_listings add column if not exists rent_inclusions text;
alter table public.residential_rent_listings add column if not exists rent_inclusions text;
alter table public.commercial_sale_listings add column if not exists rent_inclusions text;
alter table public.commercial_rent_listings add column if not exists rent_inclusions text;
alter table public.residential_sale_listings add column if not exists restaurant_count integer;
alter table public.residential_rent_listings add column if not exists restaurant_count integer;
alter table public.commercial_sale_listings add column if not exists restaurant_count integer;
alter table public.commercial_rent_listings add column if not exists restaurant_count integer;
alter table public.residential_sale_listings add column if not exists room_count integer;
alter table public.residential_rent_listings add column if not exists room_count integer;
alter table public.commercial_sale_listings add column if not exists room_count integer;
alter table public.commercial_rent_listings add column if not exists room_count integer;
alter table public.residential_sale_listings add column if not exists saleable_area_sqft numeric;
alter table public.residential_rent_listings add column if not exists saleable_area_sqft numeric;
alter table public.commercial_sale_listings add column if not exists saleable_area_sqft numeric;
alter table public.commercial_rent_listings add column if not exists saleable_area_sqft numeric;
alter table public.residential_sale_listings add column if not exists sellable_area_sqft numeric;
alter table public.residential_rent_listings add column if not exists sellable_area_sqft numeric;
alter table public.commercial_sale_listings add column if not exists sellable_area_sqft numeric;
alter table public.commercial_rent_listings add column if not exists sellable_area_sqft numeric;
alter table public.residential_sale_listings add column if not exists server_room boolean default false;
alter table public.residential_rent_listings add column if not exists server_room boolean default false;
alter table public.commercial_sale_listings add column if not exists server_room boolean default false;
alter table public.commercial_rent_listings add column if not exists server_room boolean default false;
alter table public.residential_sale_listings add column if not exists short_term_allowed boolean;
alter table public.residential_rent_listings add column if not exists short_term_allowed boolean;
alter table public.commercial_sale_listings add column if not exists short_term_allowed boolean;
alter table public.commercial_rent_listings add column if not exists short_term_allowed boolean;
alter table public.residential_sale_listings add column if not exists showing_instructions text;
alter table public.residential_rent_listings add column if not exists showing_instructions text;
alter table public.commercial_sale_listings add column if not exists showing_instructions text;
alter table public.commercial_rent_listings add column if not exists showing_instructions text;
alter table public.residential_sale_listings add column if not exists sit_out_present boolean;
alter table public.residential_rent_listings add column if not exists sit_out_present boolean;
alter table public.commercial_sale_listings add column if not exists sit_out_present boolean;
alter table public.commercial_rent_listings add column if not exists sit_out_present boolean;
alter table public.residential_sale_listings add column if not exists society_restrictions_raw text;
alter table public.residential_rent_listings add column if not exists society_restrictions_raw text;
alter table public.commercial_sale_listings add column if not exists society_restrictions_raw text;
alter table public.commercial_rent_listings add column if not exists society_restrictions_raw text;
alter table public.residential_sale_listings add column if not exists source_notes text;
alter table public.residential_rent_listings add column if not exists source_notes text;
alter table public.commercial_sale_listings add column if not exists source_notes text;
alter table public.commercial_rent_listings add column if not exists source_notes text;
alter table public.residential_sale_listings add column if not exists storage_area boolean default false;
alter table public.residential_rent_listings add column if not exists storage_area boolean default false;
alter table public.commercial_sale_listings add column if not exists storage_area boolean default false;
alter table public.commercial_rent_listings add column if not exists storage_area boolean default false;
alter table public.residential_sale_listings add column if not exists suite_count integer;
alter table public.residential_rent_listings add column if not exists suite_count integer;
alter table public.commercial_sale_listings add column if not exists suite_count integer;
alter table public.commercial_rent_listings add column if not exists suite_count integer;
alter table public.residential_sale_listings add column if not exists super_built_up_area_sqft numeric;
alter table public.residential_rent_listings add column if not exists super_built_up_area_sqft numeric;
alter table public.commercial_sale_listings add column if not exists super_built_up_area_sqft numeric;
alter table public.commercial_rent_listings add column if not exists super_built_up_area_sqft numeric;
alter table public.residential_sale_listings add column if not exists telephone_booth_count integer;
alter table public.residential_rent_listings add column if not exists telephone_booth_count integer;
alter table public.commercial_sale_listings add column if not exists telephone_booth_count integer;
alter table public.commercial_rent_listings add column if not exists telephone_booth_count integer;
alter table public.residential_sale_listings add column if not exists terrace_area_raw_text text;
alter table public.residential_rent_listings add column if not exists terrace_area_raw_text text;
alter table public.commercial_sale_listings add column if not exists terrace_area_raw_text text;
alter table public.commercial_rent_listings add column if not exists terrace_area_raw_text text;
alter table public.residential_sale_listings add column if not exists terrace_area_sqft numeric;
alter table public.residential_rent_listings add column if not exists terrace_area_sqft numeric;
alter table public.commercial_sale_listings add column if not exists terrace_area_sqft numeric;
alter table public.commercial_rent_listings add column if not exists terrace_area_sqft numeric;
alter table public.residential_sale_listings add column if not exists training_room_capacity integer;
alter table public.residential_rent_listings add column if not exists training_room_capacity integer;
alter table public.commercial_sale_listings add column if not exists training_room_capacity integer;
alter table public.commercial_rent_listings add column if not exists training_room_capacity integer;
alter table public.residential_sale_listings add column if not exists unit_condition text;
alter table public.residential_rent_listings add column if not exists unit_condition text;
alter table public.commercial_sale_listings add column if not exists unit_condition text;
alter table public.commercial_rent_listings add column if not exists unit_condition text;
alter table public.residential_sale_listings add column if not exists unstructured_facts jsonb default '{}'::jsonb;
alter table public.residential_rent_listings add column if not exists unstructured_facts jsonb default '{}'::jsonb;
alter table public.commercial_sale_listings add column if not exists unstructured_facts jsonb default '{}'::jsonb;
alter table public.commercial_rent_listings add column if not exists unstructured_facts jsonb default '{}'::jsonb;
alter table public.residential_sale_listings add column if not exists vastu_compliant boolean;
alter table public.residential_rent_listings add column if not exists vastu_compliant boolean;
alter table public.commercial_sale_listings add column if not exists vastu_compliant boolean;
alter table public.commercial_rent_listings add column if not exists vastu_compliant boolean;
alter table public.residential_sale_listings add column if not exists view_description text;
alter table public.residential_rent_listings add column if not exists view_description text;
alter table public.commercial_sale_listings add column if not exists view_description text;
alter table public.commercial_rent_listings add column if not exists view_description text;
alter table public.residential_sale_listings add column if not exists wing text;
alter table public.residential_rent_listings add column if not exists wing text;
alter table public.commercial_sale_listings add column if not exists wing text;
alter table public.commercial_rent_listings add column if not exists wing text;

alter table public.residential_sale_requirements add column if not exists age_preference text;
alter table public.residential_rent_requirements add column if not exists age_preference text;
alter table public.commercial_sale_requirements add column if not exists age_preference text;
alter table public.commercial_rent_requirements add column if not exists age_preference text;
alter table public.residential_sale_requirements add column if not exists amenity_requirements text[] default '{}';
alter table public.residential_rent_requirements add column if not exists amenity_requirements text[] default '{}';
alter table public.commercial_sale_requirements add column if not exists amenity_requirements text[] default '{}';
alter table public.commercial_rent_requirements add column if not exists amenity_requirements text[] default '{}';
alter table public.residential_sale_requirements add column if not exists area_basis_preference text;
alter table public.residential_rent_requirements add column if not exists area_basis_preference text;
alter table public.commercial_sale_requirements add column if not exists area_basis_preference text;
alter table public.commercial_rent_requirements add column if not exists area_basis_preference text;
alter table public.residential_sale_requirements add column if not exists area_max_sqft numeric;
alter table public.residential_rent_requirements add column if not exists area_max_sqft numeric;
alter table public.commercial_sale_requirements add column if not exists area_max_sqft numeric;
alter table public.commercial_rent_requirements add column if not exists area_max_sqft numeric;
alter table public.residential_sale_requirements add column if not exists area_min_sqft numeric;
alter table public.residential_rent_requirements add column if not exists area_min_sqft numeric;
alter table public.commercial_sale_requirements add column if not exists area_min_sqft numeric;
alter table public.commercial_rent_requirements add column if not exists area_min_sqft numeric;
alter table public.residential_sale_requirements add column if not exists available_from date;
alter table public.residential_rent_requirements add column if not exists available_from date;
alter table public.commercial_sale_requirements add column if not exists available_from date;
alter table public.commercial_rent_requirements add column if not exists available_from date;
alter table public.residential_sale_requirements add column if not exists bhk_options numeric[] default '{}';
alter table public.residential_rent_requirements add column if not exists bhk_options numeric[] default '{}';
alter table public.commercial_sale_requirements add column if not exists bhk_options numeric[] default '{}';
alter table public.commercial_rent_requirements add column if not exists bhk_options numeric[] default '{}';
alter table public.residential_sale_requirements add column if not exists brokerage_context text;
alter table public.residential_rent_requirements add column if not exists brokerage_context text;
alter table public.commercial_sale_requirements add column if not exists brokerage_context text;
alter table public.commercial_rent_requirements add column if not exists brokerage_context text;
alter table public.residential_sale_requirements add column if not exists brokerage_terms_raw text;
alter table public.residential_rent_requirements add column if not exists brokerage_terms_raw text;
alter table public.commercial_sale_requirements add column if not exists brokerage_terms_raw text;
alter table public.commercial_rent_requirements add column if not exists brokerage_terms_raw text;
alter table public.residential_sale_requirements add column if not exists brokerage_willingness text;
alter table public.residential_rent_requirements add column if not exists brokerage_willingness text;
alter table public.commercial_sale_requirements add column if not exists brokerage_willingness text;
alter table public.commercial_rent_requirements add column if not exists brokerage_willingness text;
alter table public.residential_sale_requirements add column if not exists budget_currency text default 'INR';
alter table public.residential_rent_requirements add column if not exists budget_currency text default 'INR';
alter table public.commercial_sale_requirements add column if not exists budget_currency text default 'INR';
alter table public.commercial_rent_requirements add column if not exists budget_currency text default 'INR';
alter table public.residential_sale_requirements add column if not exists budget_includes_maintenance boolean;
alter table public.residential_rent_requirements add column if not exists budget_includes_maintenance boolean;
alter table public.commercial_sale_requirements add column if not exists budget_includes_maintenance boolean;
alter table public.commercial_rent_requirements add column if not exists budget_includes_maintenance boolean;
alter table public.residential_sale_requirements add column if not exists budget_max numeric;
alter table public.residential_rent_requirements add column if not exists budget_max numeric;
alter table public.commercial_sale_requirements add column if not exists budget_max numeric;
alter table public.commercial_rent_requirements add column if not exists budget_max numeric;
alter table public.residential_sale_requirements add column if not exists budget_min numeric;
alter table public.residential_rent_requirements add column if not exists budget_min numeric;
alter table public.commercial_sale_requirements add column if not exists budget_min numeric;
alter table public.commercial_rent_requirements add column if not exists budget_min numeric;
alter table public.residential_sale_requirements add column if not exists budget_per_sqft_max numeric;
alter table public.residential_rent_requirements add column if not exists budget_per_sqft_max numeric;
alter table public.commercial_sale_requirements add column if not exists budget_per_sqft_max numeric;
alter table public.commercial_rent_requirements add column if not exists budget_per_sqft_max numeric;
alter table public.residential_sale_requirements add column if not exists building_preferences text[] default '{}';
alter table public.residential_rent_requirements add column if not exists building_preferences text[] default '{}';
alter table public.commercial_sale_requirements add column if not exists building_preferences text[] default '{}';
alter table public.commercial_rent_requirements add column if not exists building_preferences text[] default '{}';
alter table public.residential_sale_requirements add column if not exists built_up_area_max_sqft numeric;
alter table public.residential_rent_requirements add column if not exists built_up_area_max_sqft numeric;
alter table public.commercial_sale_requirements add column if not exists built_up_area_max_sqft numeric;
alter table public.commercial_rent_requirements add column if not exists built_up_area_max_sqft numeric;
alter table public.residential_sale_requirements add column if not exists built_up_area_min_sqft numeric;
alter table public.residential_rent_requirements add column if not exists built_up_area_min_sqft numeric;
alter table public.commercial_sale_requirements add column if not exists built_up_area_min_sqft numeric;
alter table public.commercial_rent_requirements add column if not exists built_up_area_min_sqft numeric;
alter table public.residential_sale_requirements add column if not exists buyer_type text;
alter table public.residential_rent_requirements add column if not exists buyer_type text;
alter table public.commercial_sale_requirements add column if not exists buyer_type text;
alter table public.commercial_rent_requirements add column if not exists buyer_type text;
alter table public.residential_sale_requirements add column if not exists by_lanes_accepted boolean;
alter table public.residential_rent_requirements add column if not exists by_lanes_accepted boolean;
alter table public.commercial_sale_requirements add column if not exists by_lanes_accepted boolean;
alter table public.commercial_rent_requirements add column if not exists by_lanes_accepted boolean;
alter table public.residential_sale_requirements add column if not exists car_parking_min integer;
alter table public.residential_rent_requirements add column if not exists car_parking_min integer;
alter table public.commercial_sale_requirements add column if not exists car_parking_min integer;
alter table public.commercial_rent_requirements add column if not exists car_parking_min integer;
alter table public.residential_sale_requirements add column if not exists carpet_area_max_sqft numeric;
alter table public.residential_rent_requirements add column if not exists carpet_area_max_sqft numeric;
alter table public.commercial_sale_requirements add column if not exists carpet_area_max_sqft numeric;
alter table public.commercial_rent_requirements add column if not exists carpet_area_max_sqft numeric;
alter table public.residential_sale_requirements add column if not exists carpet_area_min_sqft numeric;
alter table public.residential_rent_requirements add column if not exists carpet_area_min_sqft numeric;
alter table public.commercial_sale_requirements add column if not exists carpet_area_min_sqft numeric;
alter table public.commercial_rent_requirements add column if not exists carpet_area_min_sqft numeric;
alter table public.residential_sale_requirements add column if not exists chargeable_area_max_sqft numeric;
alter table public.residential_rent_requirements add column if not exists chargeable_area_max_sqft numeric;
alter table public.commercial_sale_requirements add column if not exists chargeable_area_max_sqft numeric;
alter table public.commercial_rent_requirements add column if not exists chargeable_area_max_sqft numeric;
alter table public.residential_sale_requirements add column if not exists commercial_use_type text[] default '{}';
alter table public.residential_rent_requirements add column if not exists commercial_use_type text[] default '{}';
alter table public.commercial_sale_requirements add column if not exists commercial_use_type text[] default '{}';
alter table public.commercial_rent_requirements add column if not exists commercial_use_type text[] default '{}';
alter table public.residential_sale_requirements add column if not exists company_type text;
alter table public.residential_rent_requirements add column if not exists company_type text;
alter table public.commercial_sale_requirements add column if not exists company_type text;
alter table public.commercial_rent_requirements add column if not exists company_type text;
alter table public.residential_sale_requirements add column if not exists configuration_preference text[] default '{}';
alter table public.residential_rent_requirements add column if not exists configuration_preference text[] default '{}';
alter table public.commercial_sale_requirements add column if not exists configuration_preference text[] default '{}';
alter table public.commercial_rent_requirements add column if not exists configuration_preference text[] default '{}';
alter table public.residential_sale_requirements add column if not exists consecutive_floors_required boolean;
alter table public.residential_rent_requirements add column if not exists consecutive_floors_required boolean;
alter table public.commercial_sale_requirements add column if not exists consecutive_floors_required boolean;
alter table public.commercial_rent_requirements add column if not exists consecutive_floors_required boolean;
alter table public.residential_sale_requirements add column if not exists contacts jsonb default '[]'::jsonb;
alter table public.residential_rent_requirements add column if not exists contacts jsonb default '[]'::jsonb;
alter table public.commercial_sale_requirements add column if not exists contacts jsonb default '[]'::jsonb;
alter table public.commercial_rent_requirements add column if not exists contacts jsonb default '[]'::jsonb;
alter table public.residential_sale_requirements add column if not exists deposit_budget_max numeric;
alter table public.residential_rent_requirements add column if not exists deposit_budget_max numeric;
alter table public.commercial_sale_requirements add column if not exists deposit_budget_max numeric;
alter table public.commercial_rent_requirements add column if not exists deposit_budget_max numeric;
alter table public.residential_sale_requirements add column if not exists entrance_requirement text;
alter table public.residential_rent_requirements add column if not exists entrance_requirement text;
alter table public.commercial_sale_requirements add column if not exists entrance_requirement text;
alter table public.commercial_rent_requirements add column if not exists entrance_requirement text;
alter table public.residential_sale_requirements add column if not exists fitout_preference text;
alter table public.residential_rent_requirements add column if not exists fitout_preference text;
alter table public.commercial_sale_requirements add column if not exists fitout_preference text;
alter table public.commercial_rent_requirements add column if not exists fitout_preference text;
alter table public.residential_sale_requirements add column if not exists floor_count_max integer;
alter table public.residential_rent_requirements add column if not exists floor_count_max integer;
alter table public.commercial_sale_requirements add column if not exists floor_count_max integer;
alter table public.commercial_rent_requirements add column if not exists floor_count_max integer;
alter table public.residential_sale_requirements add column if not exists floor_max integer;
alter table public.residential_rent_requirements add column if not exists floor_max integer;
alter table public.commercial_sale_requirements add column if not exists floor_max integer;
alter table public.commercial_rent_requirements add column if not exists floor_max integer;
alter table public.residential_sale_requirements add column if not exists floor_min integer;
alter table public.residential_rent_requirements add column if not exists floor_min integer;
alter table public.commercial_sale_requirements add column if not exists floor_min integer;
alter table public.commercial_rent_requirements add column if not exists floor_min integer;
alter table public.residential_sale_requirements add column if not exists floor_preference text;
alter table public.residential_rent_requirements add column if not exists floor_preference text;
alter table public.commercial_sale_requirements add column if not exists floor_preference text;
alter table public.commercial_rent_requirements add column if not exists floor_preference text;
alter table public.residential_sale_requirements add column if not exists food_preference text;
alter table public.residential_rent_requirements add column if not exists food_preference text;
alter table public.commercial_sale_requirements add column if not exists food_preference text;
alter table public.commercial_rent_requirements add column if not exists food_preference text;
alter table public.residential_sale_requirements add column if not exists furnishing_preference text;
alter table public.residential_rent_requirements add column if not exists furnishing_preference text;
alter table public.commercial_sale_requirements add column if not exists furnishing_preference text;
alter table public.commercial_rent_requirements add column if not exists furnishing_preference text;
alter table public.residential_sale_requirements add column if not exists glass_facade_required boolean;
alter table public.residential_rent_requirements add column if not exists glass_facade_required boolean;
alter table public.commercial_sale_requirements add column if not exists glass_facade_required boolean;
alter table public.commercial_rent_requirements add column if not exists glass_facade_required boolean;
alter table public.residential_sale_requirements add column if not exists has_pets boolean default false;
alter table public.residential_rent_requirements add column if not exists has_pets boolean default false;
alter table public.commercial_sale_requirements add column if not exists has_pets boolean default false;
alter table public.commercial_rent_requirements add column if not exists has_pets boolean default false;
alter table public.residential_sale_requirements add column if not exists intended_use_details text;
alter table public.residential_rent_requirements add column if not exists intended_use_details text;
alter table public.commercial_sale_requirements add column if not exists intended_use_details text;
alter table public.commercial_rent_requirements add column if not exists intended_use_details text;
alter table public.residential_sale_requirements add column if not exists is_flexible boolean default false;
alter table public.residential_rent_requirements add column if not exists is_flexible boolean default false;
alter table public.commercial_sale_requirements add column if not exists is_flexible boolean default false;
alter table public.commercial_rent_requirements add column if not exists is_flexible boolean default false;
alter table public.residential_sale_requirements add column if not exists lease_term_preference text;
alter table public.residential_rent_requirements add column if not exists lease_term_preference text;
alter table public.commercial_sale_requirements add column if not exists lease_term_preference text;
alter table public.commercial_rent_requirements add column if not exists lease_term_preference text;
alter table public.residential_sale_requirements add column if not exists loading_access_required boolean;
alter table public.residential_rent_requirements add column if not exists loading_access_required boolean;
alter table public.commercial_sale_requirements add column if not exists loading_access_required boolean;
alter table public.commercial_rent_requirements add column if not exists loading_access_required boolean;
alter table public.residential_sale_requirements add column if not exists loan_preapproved boolean;
alter table public.residential_rent_requirements add column if not exists loan_preapproved boolean;
alter table public.commercial_sale_requirements add column if not exists loan_preapproved boolean;
alter table public.commercial_rent_requirements add column if not exists loan_preapproved boolean;
alter table public.residential_sale_requirements add column if not exists locality_options text[] default '{}';
alter table public.residential_rent_requirements add column if not exists locality_options text[] default '{}';
alter table public.commercial_sale_requirements add column if not exists locality_options text[] default '{}';
alter table public.commercial_rent_requirements add column if not exists locality_options text[] default '{}';
alter table public.residential_sale_requirements add column if not exists location_flexibility text;
alter table public.residential_rent_requirements add column if not exists location_flexibility text;
alter table public.commercial_sale_requirements add column if not exists location_flexibility text;
alter table public.commercial_rent_requirements add column if not exists location_flexibility text;
alter table public.residential_sale_requirements add column if not exists max_lock_in_months integer;
alter table public.residential_rent_requirements add column if not exists max_lock_in_months integer;
alter table public.commercial_sale_requirements add column if not exists max_lock_in_months integer;
alter table public.commercial_rent_requirements add column if not exists max_lock_in_months integer;
alter table public.residential_sale_requirements add column if not exists max_notice_period_months integer;
alter table public.residential_rent_requirements add column if not exists max_notice_period_months integer;
alter table public.commercial_sale_requirements add column if not exists max_notice_period_months integer;
alter table public.commercial_rent_requirements add column if not exists max_notice_period_months integer;
alter table public.residential_sale_requirements add column if not exists media_requested boolean;
alter table public.residential_rent_requirements add column if not exists media_requested boolean;
alter table public.commercial_sale_requirements add column if not exists media_requested boolean;
alter table public.commercial_rent_requirements add column if not exists media_requested boolean;
alter table public.residential_sale_requirements add column if not exists micro_market_options text[] default '{}';
alter table public.residential_rent_requirements add column if not exists micro_market_options text[] default '{}';
alter table public.commercial_sale_requirements add column if not exists micro_market_options text[] default '{}';
alter table public.commercial_rent_requirements add column if not exists micro_market_options text[] default '{}';
alter table public.residential_sale_requirements add column if not exists min_cabin_count integer;
alter table public.residential_rent_requirements add column if not exists min_cabin_count integer;
alter table public.commercial_sale_requirements add column if not exists min_cabin_count integer;
alter table public.commercial_rent_requirements add column if not exists min_cabin_count integer;
alter table public.residential_sale_requirements add column if not exists min_ceiling_height text;
alter table public.residential_rent_requirements add column if not exists min_ceiling_height text;
alter table public.commercial_sale_requirements add column if not exists min_ceiling_height text;
alter table public.commercial_rent_requirements add column if not exists min_ceiling_height text;
alter table public.residential_sale_requirements add column if not exists min_power_load_kw numeric;
alter table public.residential_rent_requirements add column if not exists min_power_load_kw numeric;
alter table public.commercial_sale_requirements add column if not exists min_power_load_kw numeric;
alter table public.commercial_rent_requirements add column if not exists min_power_load_kw numeric;
alter table public.residential_sale_requirements add column if not exists min_washroom_count integer;
alter table public.residential_rent_requirements add column if not exists min_washroom_count integer;
alter table public.commercial_sale_requirements add column if not exists min_washroom_count integer;
alter table public.commercial_rent_requirements add column if not exists min_washroom_count integer;
alter table public.residential_sale_requirements add column if not exists min_workstation_count integer;
alter table public.residential_rent_requirements add column if not exists min_workstation_count integer;
alter table public.commercial_sale_requirements add column if not exists min_workstation_count integer;
alter table public.commercial_rent_requirements add column if not exists min_workstation_count integer;
alter table public.residential_sale_requirements add column if not exists nationality text;
alter table public.residential_rent_requirements add column if not exists nationality text;
alter table public.commercial_sale_requirements add column if not exists nationality text;
alter table public.commercial_rent_requirements add column if not exists nationality text;
alter table public.residential_sale_requirements add column if not exists needs_attached_washroom boolean;
alter table public.residential_rent_requirements add column if not exists needs_attached_washroom boolean;
alter table public.commercial_sale_requirements add column if not exists needs_attached_washroom boolean;
alter table public.commercial_rent_requirements add column if not exists needs_attached_washroom boolean;
alter table public.residential_sale_requirements add column if not exists needs_central_ac boolean default false;
alter table public.residential_rent_requirements add column if not exists needs_central_ac boolean default false;
alter table public.commercial_sale_requirements add column if not exists needs_central_ac boolean default false;
alter table public.commercial_rent_requirements add column if not exists needs_central_ac boolean default false;
alter table public.residential_sale_requirements add column if not exists needs_conference_room boolean default false;
alter table public.residential_rent_requirements add column if not exists needs_conference_room boolean default false;
alter table public.commercial_sale_requirements add column if not exists needs_conference_room boolean default false;
alter table public.commercial_rent_requirements add column if not exists needs_conference_room boolean default false;
alter table public.residential_sale_requirements add column if not exists needs_lift boolean default false;
alter table public.residential_rent_requirements add column if not exists needs_lift boolean default false;
alter table public.commercial_sale_requirements add column if not exists needs_lift boolean default false;
alter table public.commercial_rent_requirements add column if not exists needs_lift boolean default false;
alter table public.residential_sale_requirements add column if not exists needs_mezzanine boolean default false;
alter table public.residential_rent_requirements add column if not exists needs_mezzanine boolean default false;
alter table public.commercial_sale_requirements add column if not exists needs_mezzanine boolean default false;
alter table public.commercial_rent_requirements add column if not exists needs_mezzanine boolean default false;
alter table public.residential_sale_requirements add column if not exists needs_pantry boolean default false;
alter table public.residential_rent_requirements add column if not exists needs_pantry boolean default false;
alter table public.commercial_sale_requirements add column if not exists needs_pantry boolean default false;
alter table public.commercial_rent_requirements add column if not exists needs_pantry boolean default false;
alter table public.residential_sale_requirements add column if not exists needs_power_backup boolean default false;
alter table public.residential_rent_requirements add column if not exists needs_power_backup boolean default false;
alter table public.commercial_sale_requirements add column if not exists needs_power_backup boolean default false;
alter table public.commercial_rent_requirements add column if not exists needs_power_backup boolean default false;
alter table public.residential_sale_requirements add column if not exists needs_server_room boolean default false;
alter table public.residential_rent_requirements add column if not exists needs_server_room boolean default false;
alter table public.commercial_sale_requirements add column if not exists needs_server_room boolean default false;
alter table public.commercial_rent_requirements add column if not exists needs_server_room boolean default false;
alter table public.residential_sale_requirements add column if not exists needs_washroom boolean;
alter table public.residential_rent_requirements add column if not exists needs_washroom boolean;
alter table public.commercial_sale_requirements add column if not exists needs_washroom boolean;
alter table public.commercial_rent_requirements add column if not exists needs_washroom boolean;
alter table public.residential_sale_requirements add column if not exists oc_required boolean default true;
alter table public.residential_rent_requirements add column if not exists oc_required boolean default true;
alter table public.commercial_sale_requirements add column if not exists oc_required boolean default true;
alter table public.commercial_rent_requirements add column if not exists oc_required boolean default true;
alter table public.residential_sale_requirements add column if not exists parking_required boolean;
alter table public.residential_rent_requirements add column if not exists parking_required boolean;
alter table public.commercial_sale_requirements add column if not exists parking_required boolean;
alter table public.commercial_rent_requirements add column if not exists parking_required boolean;
alter table public.residential_sale_requirements add column if not exists possession_preference text;
alter table public.residential_rent_requirements add column if not exists possession_preference text;
alter table public.commercial_sale_requirements add column if not exists possession_preference text;
alter table public.commercial_rent_requirements add column if not exists possession_preference text;
alter table public.residential_sale_requirements add column if not exists power_requirements text;
alter table public.residential_rent_requirements add column if not exists power_requirements text;
alter table public.commercial_sale_requirements add column if not exists power_requirements text;
alter table public.commercial_rent_requirements add column if not exists power_requirements text;
alter table public.residential_sale_requirements add column if not exists premium_building_required boolean;
alter table public.residential_rent_requirements add column if not exists premium_building_required boolean;
alter table public.commercial_sale_requirements add column if not exists premium_building_required boolean;
alter table public.commercial_rent_requirements add column if not exists premium_building_required boolean;
alter table public.residential_sale_requirements add column if not exists residential_cum_commercial_ok boolean;
alter table public.residential_rent_requirements add column if not exists residential_cum_commercial_ok boolean;
alter table public.commercial_sale_requirements add column if not exists residential_cum_commercial_ok boolean;
alter table public.commercial_rent_requirements add column if not exists residential_cum_commercial_ok boolean;
alter table public.residential_sale_requirements add column if not exists sharing_acceptable boolean default false;
alter table public.residential_rent_requirements add column if not exists sharing_acceptable boolean default false;
alter table public.commercial_sale_requirements add column if not exists sharing_acceptable boolean default false;
alter table public.commercial_rent_requirements add column if not exists sharing_acceptable boolean default false;
alter table public.residential_sale_requirements add column if not exists signage_required boolean;
alter table public.residential_rent_requirements add column if not exists signage_required boolean;
alter table public.commercial_sale_requirements add column if not exists signage_required boolean;
alter table public.commercial_rent_requirements add column if not exists signage_required boolean;
alter table public.residential_sale_requirements add column if not exists source_notes text;
alter table public.residential_rent_requirements add column if not exists source_notes text;
alter table public.commercial_sale_requirements add column if not exists source_notes text;
alter table public.commercial_rent_requirements add column if not exists source_notes text;
alter table public.residential_sale_requirements add column if not exists status text default 'active';
alter table public.residential_rent_requirements add column if not exists status text default 'active';
alter table public.commercial_sale_requirements add column if not exists status text default 'active';
alter table public.commercial_rent_requirements add column if not exists status text default 'active';
alter table public.residential_sale_requirements add column if not exists team_size integer;
alter table public.residential_rent_requirements add column if not exists team_size integer;
alter table public.commercial_sale_requirements add column if not exists team_size integer;
alter table public.commercial_rent_requirements add column if not exists team_size integer;
alter table public.residential_sale_requirements add column if not exists tenant_type text;
alter table public.residential_rent_requirements add column if not exists tenant_type text;
alter table public.commercial_sale_requirements add column if not exists tenant_type text;
alter table public.commercial_rent_requirements add column if not exists tenant_type text;
alter table public.residential_sale_requirements add column if not exists transaction_nature text;
alter table public.residential_rent_requirements add column if not exists transaction_nature text;
alter table public.commercial_sale_requirements add column if not exists transaction_nature text;
alter table public.commercial_rent_requirements add column if not exists transaction_nature text;
alter table public.residential_sale_requirements add column if not exists urgency text;
alter table public.residential_rent_requirements add column if not exists urgency text;
alter table public.commercial_sale_requirements add column if not exists urgency text;
alter table public.commercial_rent_requirements add column if not exists urgency text;
alter table public.residential_sale_requirements add column if not exists view_preference text[] default '{}';
alter table public.residential_rent_requirements add column if not exists view_preference text[] default '{}';
alter table public.commercial_sale_requirements add column if not exists view_preference text[] default '{}';
alter table public.commercial_rent_requirements add column if not exists view_preference text[] default '{}';

-- Columns the production migrations add through a format() loop over all
-- eight tables (last_seen_at, expires_at, opportunity_key, broker_notes, ...).
alter table public.residential_sale_listings add column if not exists availability_status text;
alter table public.residential_rent_listings add column if not exists availability_status text;
alter table public.commercial_sale_listings add column if not exists availability_status text;
alter table public.commercial_rent_listings add column if not exists availability_status text;
alter table public.residential_sale_requirements add column if not exists availability_status text;
alter table public.residential_rent_requirements add column if not exists availability_status text;
alter table public.commercial_sale_requirements add column if not exists availability_status text;
alter table public.commercial_rent_requirements add column if not exists availability_status text;
alter table public.residential_sale_listings add column if not exists broker_notes jsonb not null default '[]'::jsonb;
alter table public.residential_rent_listings add column if not exists broker_notes jsonb not null default '[]'::jsonb;
alter table public.commercial_sale_listings add column if not exists broker_notes jsonb not null default '[]'::jsonb;
alter table public.commercial_rent_listings add column if not exists broker_notes jsonb not null default '[]'::jsonb;
alter table public.residential_sale_requirements add column if not exists broker_notes jsonb not null default '[]'::jsonb;
alter table public.residential_rent_requirements add column if not exists broker_notes jsonb not null default '[]'::jsonb;
alter table public.commercial_sale_requirements add column if not exists broker_notes jsonb not null default '[]'::jsonb;
alter table public.commercial_rent_requirements add column if not exists broker_notes jsonb not null default '[]'::jsonb;
alter table public.residential_sale_listings add column if not exists building_id bigint references public.buildings(id) on delete set null;
alter table public.residential_rent_listings add column if not exists building_id bigint references public.buildings(id) on delete set null;
alter table public.commercial_sale_listings add column if not exists building_id bigint references public.buildings(id) on delete set null;
alter table public.commercial_rent_listings add column if not exists building_id bigint references public.buildings(id) on delete set null;
alter table public.residential_sale_requirements add column if not exists building_id bigint references public.buildings(id) on delete set null;
alter table public.residential_rent_requirements add column if not exists building_id bigint references public.buildings(id) on delete set null;
alter table public.commercial_sale_requirements add column if not exists building_id bigint references public.buildings(id) on delete set null;
alter table public.commercial_rent_requirements add column if not exists building_id bigint references public.buildings(id) on delete set null;
alter table public.residential_sale_listings add column if not exists duplicate_group_id uuid;
alter table public.residential_rent_listings add column if not exists duplicate_group_id uuid;
alter table public.commercial_sale_listings add column if not exists duplicate_group_id uuid;
alter table public.commercial_rent_listings add column if not exists duplicate_group_id uuid;
alter table public.residential_sale_requirements add column if not exists duplicate_group_id uuid;
alter table public.residential_rent_requirements add column if not exists duplicate_group_id uuid;
alter table public.commercial_sale_requirements add column if not exists duplicate_group_id uuid;
alter table public.commercial_rent_requirements add column if not exists duplicate_group_id uuid;
alter table public.residential_sale_listings add column if not exists duplicate_status text not null default 'distinct';
alter table public.residential_rent_listings add column if not exists duplicate_status text not null default 'distinct';
alter table public.commercial_sale_listings add column if not exists duplicate_status text not null default 'distinct';
alter table public.commercial_rent_listings add column if not exists duplicate_status text not null default 'distinct';
alter table public.residential_sale_requirements add column if not exists duplicate_status text not null default 'distinct';
alter table public.residential_rent_requirements add column if not exists duplicate_status text not null default 'distinct';
alter table public.commercial_sale_requirements add column if not exists duplicate_status text not null default 'distinct';
alter table public.commercial_rent_requirements add column if not exists duplicate_status text not null default 'distinct';
alter table public.residential_sale_listings add column if not exists expires_at timestamptz;
alter table public.residential_rent_listings add column if not exists expires_at timestamptz;
alter table public.commercial_sale_listings add column if not exists expires_at timestamptz;
alter table public.commercial_rent_listings add column if not exists expires_at timestamptz;
alter table public.residential_sale_requirements add column if not exists expires_at timestamptz;
alter table public.residential_rent_requirements add column if not exists expires_at timestamptz;
alter table public.commercial_sale_requirements add column if not exists expires_at timestamptz;
alter table public.commercial_rent_requirements add column if not exists expires_at timestamptz;
alter table public.residential_sale_listings add column if not exists extraction_confidence_score numeric;
alter table public.residential_rent_listings add column if not exists extraction_confidence_score numeric;
alter table public.commercial_sale_listings add column if not exists extraction_confidence_score numeric;
alter table public.commercial_rent_listings add column if not exists extraction_confidence_score numeric;
alter table public.residential_sale_requirements add column if not exists extraction_confidence_score numeric;
alter table public.residential_rent_requirements add column if not exists extraction_confidence_score numeric;
alter table public.commercial_sale_requirements add column if not exists extraction_confidence_score numeric;
alter table public.commercial_rent_requirements add column if not exists extraction_confidence_score numeric;
alter table public.residential_sale_listings add column if not exists last_posted_at timestamptz;
alter table public.residential_rent_listings add column if not exists last_posted_at timestamptz;
alter table public.commercial_sale_listings add column if not exists last_posted_at timestamptz;
alter table public.commercial_rent_listings add column if not exists last_posted_at timestamptz;
alter table public.residential_sale_requirements add column if not exists last_posted_at timestamptz;
alter table public.residential_rent_requirements add column if not exists last_posted_at timestamptz;
alter table public.commercial_sale_requirements add column if not exists last_posted_at timestamptz;
alter table public.commercial_rent_requirements add column if not exists last_posted_at timestamptz;
alter table public.residential_sale_listings add column if not exists last_seen_at timestamptz;
alter table public.residential_rent_listings add column if not exists last_seen_at timestamptz;
alter table public.commercial_sale_listings add column if not exists last_seen_at timestamptz;
alter table public.commercial_rent_listings add column if not exists last_seen_at timestamptz;
alter table public.residential_sale_requirements add column if not exists last_seen_at timestamptz;
alter table public.residential_rent_requirements add column if not exists last_seen_at timestamptz;
alter table public.commercial_sale_requirements add column if not exists last_seen_at timestamptz;
alter table public.commercial_rent_requirements add column if not exists last_seen_at timestamptz;
alter table public.residential_sale_listings add column if not exists model_confidence numeric;
alter table public.residential_rent_listings add column if not exists model_confidence numeric;
alter table public.commercial_sale_listings add column if not exists model_confidence numeric;
alter table public.commercial_rent_listings add column if not exists model_confidence numeric;
alter table public.residential_sale_requirements add column if not exists model_confidence numeric;
alter table public.residential_rent_requirements add column if not exists model_confidence numeric;
alter table public.commercial_sale_requirements add column if not exists model_confidence numeric;
alter table public.commercial_rent_requirements add column if not exists model_confidence numeric;
alter table public.residential_sale_listings add column if not exists opportunity_key text;
alter table public.residential_rent_listings add column if not exists opportunity_key text;
alter table public.commercial_sale_listings add column if not exists opportunity_key text;
alter table public.commercial_rent_listings add column if not exists opportunity_key text;
alter table public.residential_sale_requirements add column if not exists opportunity_key text;
alter table public.residential_rent_requirements add column if not exists opportunity_key text;
alter table public.commercial_sale_requirements add column if not exists opportunity_key text;
alter table public.commercial_rent_requirements add column if not exists opportunity_key text;
alter table public.residential_sale_listings add column if not exists pipeline_review boolean not null default false;
alter table public.residential_rent_listings add column if not exists pipeline_review boolean not null default false;
alter table public.commercial_sale_listings add column if not exists pipeline_review boolean not null default false;
alter table public.commercial_rent_listings add column if not exists pipeline_review boolean not null default false;
alter table public.residential_sale_requirements add column if not exists pipeline_review boolean not null default false;
alter table public.residential_rent_requirements add column if not exists pipeline_review boolean not null default false;
alter table public.commercial_sale_requirements add column if not exists pipeline_review boolean not null default false;
alter table public.commercial_rent_requirements add column if not exists pipeline_review boolean not null default false;
alter table public.residential_sale_listings add column if not exists pipeline_review_reasons jsonb not null default '[]'::jsonb;
alter table public.residential_rent_listings add column if not exists pipeline_review_reasons jsonb not null default '[]'::jsonb;
alter table public.commercial_sale_listings add column if not exists pipeline_review_reasons jsonb not null default '[]'::jsonb;
alter table public.commercial_rent_listings add column if not exists pipeline_review_reasons jsonb not null default '[]'::jsonb;
alter table public.residential_sale_requirements add column if not exists pipeline_review_reasons jsonb not null default '[]'::jsonb;
alter table public.residential_rent_requirements add column if not exists pipeline_review_reasons jsonb not null default '[]'::jsonb;
alter table public.commercial_sale_requirements add column if not exists pipeline_review_reasons jsonb not null default '[]'::jsonb;
alter table public.commercial_rent_requirements add column if not exists pipeline_review_reasons jsonb not null default '[]'::jsonb;
alter table public.residential_sale_listings add column if not exists possible_duplicate_similarity real;
alter table public.residential_rent_listings add column if not exists possible_duplicate_similarity real;
alter table public.commercial_sale_listings add column if not exists possible_duplicate_similarity real;
alter table public.commercial_rent_listings add column if not exists possible_duplicate_similarity real;
alter table public.residential_sale_requirements add column if not exists possible_duplicate_similarity real;
alter table public.residential_rent_requirements add column if not exists possible_duplicate_similarity real;
alter table public.commercial_sale_requirements add column if not exists possible_duplicate_similarity real;
alter table public.commercial_rent_requirements add column if not exists possible_duplicate_similarity real;
alter table public.residential_sale_listings add column if not exists possible_duplicate_source_id bigint;
alter table public.residential_rent_listings add column if not exists possible_duplicate_source_id bigint;
alter table public.commercial_sale_listings add column if not exists possible_duplicate_source_id bigint;
alter table public.commercial_rent_listings add column if not exists possible_duplicate_source_id bigint;
alter table public.residential_sale_requirements add column if not exists possible_duplicate_source_id bigint;
alter table public.residential_rent_requirements add column if not exists possible_duplicate_source_id bigint;
alter table public.commercial_sale_requirements add column if not exists possible_duplicate_source_id bigint;
alter table public.commercial_rent_requirements add column if not exists possible_duplicate_source_id bigint;
alter table public.residential_sale_listings add column if not exists possible_duplicate_source_table text;
alter table public.residential_rent_listings add column if not exists possible_duplicate_source_table text;
alter table public.commercial_sale_listings add column if not exists possible_duplicate_source_table text;
alter table public.commercial_rent_listings add column if not exists possible_duplicate_source_table text;
alter table public.residential_sale_requirements add column if not exists possible_duplicate_source_table text;
alter table public.residential_rent_requirements add column if not exists possible_duplicate_source_table text;
alter table public.commercial_sale_requirements add column if not exists possible_duplicate_source_table text;
alter table public.commercial_rent_requirements add column if not exists possible_duplicate_source_table text;
alter table public.residential_sale_listings add column if not exists price_basis text;
alter table public.residential_rent_listings add column if not exists price_basis text;
alter table public.commercial_sale_listings add column if not exists price_basis text;
alter table public.commercial_rent_listings add column if not exists price_basis text;
alter table public.residential_sale_requirements add column if not exists price_basis text;
alter table public.residential_rent_requirements add column if not exists price_basis text;
alter table public.commercial_sale_requirements add column if not exists price_basis text;
alter table public.commercial_rent_requirements add column if not exists price_basis text;
alter table public.residential_sale_listings add column if not exists repost_count integer not null default 1;
alter table public.residential_rent_listings add column if not exists repost_count integer not null default 1;
alter table public.commercial_sale_listings add column if not exists repost_count integer not null default 1;
alter table public.commercial_rent_listings add column if not exists repost_count integer not null default 1;
alter table public.residential_sale_requirements add column if not exists repost_count integer not null default 1;
alter table public.residential_rent_requirements add column if not exists repost_count integer not null default 1;
alter table public.commercial_sale_requirements add column if not exists repost_count integer not null default 1;
alter table public.commercial_rent_requirements add column if not exists repost_count integer not null default 1;
alter table public.residential_sale_listings add column if not exists source_scope text;
alter table public.residential_rent_listings add column if not exists source_scope text;
alter table public.commercial_sale_listings add column if not exists source_scope text;
alter table public.commercial_rent_listings add column if not exists source_scope text;
alter table public.residential_sale_requirements add column if not exists source_scope text;
alter table public.residential_rent_requirements add column if not exists source_scope text;
alter table public.commercial_sale_requirements add column if not exists source_scope text;
alter table public.commercial_rent_requirements add column if not exists source_scope text;
alter table public.residential_sale_listings add column if not exists visibility text check (visibility in ('shared_market', 'workspace_private'));
alter table public.residential_rent_listings add column if not exists visibility text check (visibility in ('shared_market', 'workspace_private'));
alter table public.commercial_sale_listings add column if not exists visibility text check (visibility in ('shared_market', 'workspace_private'));
alter table public.commercial_rent_listings add column if not exists visibility text check (visibility in ('shared_market', 'workspace_private'));
alter table public.residential_sale_requirements add column if not exists visibility text check (visibility in ('shared_market', 'workspace_private'));
alter table public.residential_rent_requirements add column if not exists visibility text check (visibility in ('shared_market', 'workspace_private'));
alter table public.commercial_sale_requirements add column if not exists visibility text check (visibility in ('shared_market', 'workspace_private'));
alter table public.commercial_rent_requirements add column if not exists visibility text check (visibility in ('shared_market', 'workspace_private'));

-- Idempotency and the lookups the read path makes.
create unique index if not exists uq_residential_sale_listings_source on public.residential_sale_listings(source_fingerprint);
create index if not exists idx_residential_sale_listings_tenant on public.residential_sale_listings(tenant_id);
create index if not exists idx_residential_sale_listings_raw on public.residential_sale_listings(raw_message_id);
create index if not exists idx_residential_sale_listings_created on public.residential_sale_listings(created_at desc);
create unique index if not exists uq_residential_rent_listings_source on public.residential_rent_listings(source_fingerprint);
create index if not exists idx_residential_rent_listings_tenant on public.residential_rent_listings(tenant_id);
create index if not exists idx_residential_rent_listings_raw on public.residential_rent_listings(raw_message_id);
create index if not exists idx_residential_rent_listings_created on public.residential_rent_listings(created_at desc);
create unique index if not exists uq_commercial_sale_listings_source on public.commercial_sale_listings(source_fingerprint);
create index if not exists idx_commercial_sale_listings_tenant on public.commercial_sale_listings(tenant_id);
create index if not exists idx_commercial_sale_listings_raw on public.commercial_sale_listings(raw_message_id);
create index if not exists idx_commercial_sale_listings_created on public.commercial_sale_listings(created_at desc);
create unique index if not exists uq_commercial_rent_listings_source on public.commercial_rent_listings(source_fingerprint);
create index if not exists idx_commercial_rent_listings_tenant on public.commercial_rent_listings(tenant_id);
create index if not exists idx_commercial_rent_listings_raw on public.commercial_rent_listings(raw_message_id);
create index if not exists idx_commercial_rent_listings_created on public.commercial_rent_listings(created_at desc);
create unique index if not exists uq_residential_sale_requirements_source on public.residential_sale_requirements(source_fingerprint);
create index if not exists idx_residential_sale_requirements_tenant on public.residential_sale_requirements(tenant_id);
create index if not exists idx_residential_sale_requirements_raw on public.residential_sale_requirements(raw_message_id);
create index if not exists idx_residential_sale_requirements_created on public.residential_sale_requirements(created_at desc);
create unique index if not exists uq_residential_rent_requirements_source on public.residential_rent_requirements(source_fingerprint);
create index if not exists idx_residential_rent_requirements_tenant on public.residential_rent_requirements(tenant_id);
create index if not exists idx_residential_rent_requirements_raw on public.residential_rent_requirements(raw_message_id);
create index if not exists idx_residential_rent_requirements_created on public.residential_rent_requirements(created_at desc);
create unique index if not exists uq_commercial_sale_requirements_source on public.commercial_sale_requirements(source_fingerprint);
create index if not exists idx_commercial_sale_requirements_tenant on public.commercial_sale_requirements(tenant_id);
create index if not exists idx_commercial_sale_requirements_raw on public.commercial_sale_requirements(raw_message_id);
create index if not exists idx_commercial_sale_requirements_created on public.commercial_sale_requirements(created_at desc);
create unique index if not exists uq_commercial_rent_requirements_source on public.commercial_rent_requirements(source_fingerprint);
create index if not exists idx_commercial_rent_requirements_tenant on public.commercial_rent_requirements(tenant_id);
create index if not exists idx_commercial_rent_requirements_raw on public.commercial_rent_requirements(raw_message_id);
create index if not exists idx_commercial_rent_requirements_created on public.commercial_rent_requirements(created_at desc);

-- The blanket grant in schema.sql ran before these tables existed.
grant select, insert, update, delete on public.residential_sale_listings to service_role;
grant usage, select on sequence public.residential_sale_listings_id_seq to service_role;
grant select, insert, update, delete on public.residential_rent_listings to service_role;
grant usage, select on sequence public.residential_rent_listings_id_seq to service_role;
grant select, insert, update, delete on public.commercial_sale_listings to service_role;
grant usage, select on sequence public.commercial_sale_listings_id_seq to service_role;
grant select, insert, update, delete on public.commercial_rent_listings to service_role;
grant usage, select on sequence public.commercial_rent_listings_id_seq to service_role;
grant select, insert, update, delete on public.residential_sale_requirements to service_role;
grant usage, select on sequence public.residential_sale_requirements_id_seq to service_role;
grant select, insert, update, delete on public.residential_rent_requirements to service_role;
grant usage, select on sequence public.residential_rent_requirements_id_seq to service_role;
grant select, insert, update, delete on public.commercial_sale_requirements to service_role;
grant usage, select on sequence public.commercial_sale_requirements_id_seq to service_role;
grant select, insert, update, delete on public.commercial_rent_requirements to service_role;
grant usage, select on sequence public.commercial_rent_requirements_id_seq to service_role;

-- One row shape over the eight tables, so a caller does not have to know which
-- route a card took. Price is the transaction's own money column: the asking
-- price for a sale, the monthly rent for a rent, the budget ceiling for a
-- requirement. A column a route does not carry is null rather than absent.
create or replace view public.typed_cards as
  select id, tenant_id, raw_message_id, 'residential_sale_listings'::text as card_table,
         building_name as building_name, micro_market as micro_market, summary_title as summary_title, normalized_message as normalized_message,
         upper(transaction_type) as intent, transaction_type, asset_type,
         bhk::text as bhk, configuration_type as configuration,
         total_asking_price as price, 'total'::text as price_unit,
         total_asking_price as total_asking_price, null::numeric as monthly_rent,
         carpet_area_sqft as area_sqft, furnishing_status as furnishing,
         broker_name as broker_name, group_name as group_name, created_at
  from public.residential_sale_listings
union all
  select id, tenant_id, raw_message_id, 'residential_rent_listings'::text as card_table,
         building_name as building_name, micro_market as micro_market, summary_title as summary_title, normalized_message as normalized_message,
         upper(transaction_type) as intent, transaction_type, asset_type,
         bhk::text as bhk, configuration_type as configuration,
         monthly_rent as price, 'month'::text as price_unit,
         null::numeric as total_asking_price, monthly_rent as monthly_rent,
         carpet_area_sqft as area_sqft, furnishing_status as furnishing,
         broker_name as broker_name, group_name as group_name, created_at
  from public.residential_rent_listings
union all
  select id, tenant_id, raw_message_id, 'commercial_sale_listings'::text as card_table,
         building_name as building_name, micro_market as micro_market, summary_title as summary_title, normalized_message as normalized_message,
         upper(transaction_type) as intent, transaction_type, asset_type,
         null::text as bhk, null::text as configuration,
         total_asking_price as price, 'total'::text as price_unit,
         total_asking_price as total_asking_price, null::numeric as monthly_rent,
         carpet_area_sqft as area_sqft, null::text as furnishing,
         broker_name as broker_name, group_name as group_name, created_at
  from public.commercial_sale_listings
union all
  select id, tenant_id, raw_message_id, 'commercial_rent_listings'::text as card_table,
         building_name as building_name, micro_market as micro_market, summary_title as summary_title, normalized_message as normalized_message,
         upper(transaction_type) as intent, transaction_type, asset_type,
         null::text as bhk, null::text as configuration,
         monthly_rent as price, 'month'::text as price_unit,
         null::numeric as total_asking_price, monthly_rent as monthly_rent,
         carpet_area_sqft as area_sqft, null::text as furnishing,
         broker_name as broker_name, group_name as group_name, created_at
  from public.commercial_rent_listings
union all
  select id, tenant_id, raw_message_id, 'residential_sale_requirements'::text as card_table,
         building_name as building_name, micro_market as micro_market, summary_title as summary_title, normalized_message as normalized_message,
         upper(transaction_type) as intent, transaction_type, asset_type,
         bhk_options[1]::text as bhk, configuration_preference[1] as configuration,
         budget_max as price, 'budget'::text as price_unit,
         null::numeric as total_asking_price, null::numeric as monthly_rent,
         area_max_sqft as area_sqft, furnishing_preference as furnishing,
         broker_name as broker_name, group_name as group_name, created_at
  from public.residential_sale_requirements
union all
  select id, tenant_id, raw_message_id, 'residential_rent_requirements'::text as card_table,
         building_name as building_name, micro_market as micro_market, summary_title as summary_title, normalized_message as normalized_message,
         upper(transaction_type) as intent, transaction_type, asset_type,
         bhk_options[1]::text as bhk, configuration_preference[1] as configuration,
         budget_max as price, 'budget'::text as price_unit,
         null::numeric as total_asking_price, null::numeric as monthly_rent,
         area_max_sqft as area_sqft, furnishing_preference as furnishing,
         broker_name as broker_name, group_name as group_name, created_at
  from public.residential_rent_requirements
union all
  select id, tenant_id, raw_message_id, 'commercial_sale_requirements'::text as card_table,
         building_name as building_name, micro_market as micro_market, summary_title as summary_title, normalized_message as normalized_message,
         upper(transaction_type) as intent, transaction_type, asset_type,
         bhk_options[1]::text as bhk, configuration_preference[1] as configuration,
         budget_max as price, 'budget'::text as price_unit,
         null::numeric as total_asking_price, null::numeric as monthly_rent,
         area_max_sqft as area_sqft, furnishing_preference as furnishing,
         broker_name as broker_name, group_name as group_name, created_at
  from public.commercial_sale_requirements
union all
  select id, tenant_id, raw_message_id, 'commercial_rent_requirements'::text as card_table,
         building_name as building_name, micro_market as micro_market, summary_title as summary_title, normalized_message as normalized_message,
         upper(transaction_type) as intent, transaction_type, asset_type,
         bhk_options[1]::text as bhk, configuration_preference[1] as configuration,
         budget_max as price, 'budget'::text as price_unit,
         null::numeric as total_asking_price, null::numeric as monthly_rent,
         area_max_sqft as area_sqft, furnishing_preference as furnishing,
         broker_name as broker_name, group_name as group_name, created_at
  from public.commercial_rent_requirements;

-- Card search, scoped the same way external_raw_message_search is scoped: the
-- tenant id is the first argument and is never optional, so a search can only
-- ever return the caller's own workspace.
create or replace function public.external_typed_card_search(
  p_tenant_id uuid, p_term text default '', p_limit integer default 25, p_offset integer default 0)
returns table(id bigint, card_table text, building_name text, micro_market text, bhk text,
              price numeric, price_unit text, intent text, summary_title text, broker_name text,
              raw_message_id bigint, created_at timestamptz)
language sql stable security definer
set search_path to 'public', 'pg_temp'
as $function$
  select c.id, c.card_table, c.building_name, c.micro_market, c.bhk, c.price, c.price_unit,
         c.intent, c.summary_title, c.broker_name, c.raw_message_id, c.created_at
  from public.typed_cards c
  where c.tenant_id = p_tenant_id
    and (
      coalesce(p_term, '') = ''
      or c.building_name ilike '%' || p_term || '%'
      or c.micro_market ilike '%' || p_term || '%'
      or c.summary_title ilike '%' || p_term || '%'
      or c.normalized_message ilike '%' || p_term || '%'
      or c.bhk ilike '%' || p_term || '%'
    )
  order by c.created_at desc, c.id desc
  limit least(greatest(coalesce(p_limit, 25), 1), 101)
  offset greatest(coalesce(p_offset, 0), 0);
$function$;

grant select on public.typed_cards to service_role;
grant execute on function public.external_typed_card_search(uuid, text, integer, integer) to service_role;

-- ── The views the assistant tools read ─────────────────────────────────
-- market_search, requirement_search and listing_get read PostgREST directly
-- (apps/mcp/src/data.ts), from these three views. Their column sets are the
-- select, filter and order columns those query builders use, enumerated from
-- data.ts, so a call cannot 400 on a column the view does not have.
--
--   listings_unified      id, tenant_id, raw_message_id, latest_raw_message_id,
--                         intent, transaction_type, property_type, bhk, price,
--                         price_unit, area_sqft, furnishing, building_name,
--                         micro_market, location_label, broker_name,
--                         broker_phone, created_at, first_seen, last_seen
--   requirements_unified  id, tenant_id, raw_message_id, req_type, building_name,
--                         micro_market, broker_name, broker_phone, bhk_options,
--                         budget_min, budget_max, carpet_area_min_sqft,
--                         carpet_area_max_sqft, status, created_at
--   parsed_output_unified id, tenant_id, raw_message_id, listing_index, intent,
--                         transaction_type, bhk, area, locality_raw,
--                         locality_resolved, location_raw, micro_market,
--                         building_name, broker_id, broker_name, broker_phone,
--                         created_at, first_seen, last_seen
--
-- Where a legacy column has no exact source it is mapped, not invented:
-- price is the transaction's own money column in rupees (asking price, monthly
-- rent, or the requirement's budget ceiling) and price_unit is 'abs', matching
-- the production view, which is what both tools format with formatCurrencyCr; area_sqft is carpet_area_sqft on a
-- listing and area_max_sqft on a requirement; location_label is the locality the
-- extractor recorded for that card; first_seen is the row's created_at and
-- last_seen is last_seen_at. A column the route does not carry (BHK on a
-- commercial card, furnishing on a commercial card) is null rather than absent.
-- A filter on a column outside the lists above is a 400 the caller can see, not
-- an ignored filter.

-- drop first: the column list changes as the tools grow, and CREATE OR
-- REPLACE cannot add or rename a column.
drop view if exists public.listings_unified;
drop view if exists public.requirements_unified;
drop view if exists public.parsed_output_unified;

create or replace view public.listings_unified as
  select id, tenant_id, raw_message_id, raw_message_id as latest_raw_message_id,
         upper(transaction_type) as intent, transaction_type,
         asset_type as property_type,
         bhk::text as bhk, total_asking_price as price, 'abs'::text as price_unit,
         carpet_area_sqft as area_sqft, furnishing_status as furnishing,
         building_name as building_name,
         coalesce(micro_market, locality_resolved, locality_raw) as micro_market,
         coalesce(locality_raw, locality_resolved, micro_market) as location_label,
         broker_name as broker_name, broker_phone as broker_phone,
         created_at, created_at as first_seen, last_seen_at as last_seen,
         landmark_name as landmark_name, 'listing'::text as listing_source,
         raw_message_id as representative_raw_message_id, updated_at,
         'residential_sale_listings'::text as card_table
  from public.residential_sale_listings
union all
  select id, tenant_id, raw_message_id, raw_message_id as latest_raw_message_id,
         upper(transaction_type) as intent, transaction_type,
         asset_type as property_type,
         bhk::text as bhk, monthly_rent as price, 'abs'::text as price_unit,
         carpet_area_sqft as area_sqft, furnishing_status as furnishing,
         building_name as building_name,
         coalesce(micro_market, locality_resolved, locality_raw) as micro_market,
         coalesce(locality_raw, locality_resolved, micro_market) as location_label,
         broker_name as broker_name, broker_phone as broker_phone,
         created_at, created_at as first_seen, last_seen_at as last_seen,
         landmark_name as landmark_name, 'listing'::text as listing_source,
         raw_message_id as representative_raw_message_id, updated_at,
         'residential_rent_listings'::text as card_table
  from public.residential_rent_listings
union all
  select id, tenant_id, raw_message_id, raw_message_id as latest_raw_message_id,
         upper(transaction_type) as intent, transaction_type,
         coalesce(commercial_use_type, asset_type) as property_type,
         null as bhk, total_asking_price as price, 'abs'::text as price_unit,
         carpet_area_sqft as area_sqft, null as furnishing,
         building_name as building_name,
         coalesce(micro_market, locality_resolved, locality_raw) as micro_market,
         coalesce(locality_raw, locality_resolved, micro_market) as location_label,
         broker_name as broker_name, broker_phone as broker_phone,
         created_at, created_at as first_seen, last_seen_at as last_seen,
         landmark_name as landmark_name, 'listing'::text as listing_source,
         raw_message_id as representative_raw_message_id, updated_at,
         'commercial_sale_listings'::text as card_table
  from public.commercial_sale_listings
union all
  select id, tenant_id, raw_message_id, raw_message_id as latest_raw_message_id,
         upper(transaction_type) as intent, transaction_type,
         coalesce(commercial_use_type, asset_type) as property_type,
         null as bhk, monthly_rent as price, 'abs'::text as price_unit,
         carpet_area_sqft as area_sqft, null as furnishing,
         building_name as building_name,
         coalesce(micro_market, locality_resolved, locality_raw) as micro_market,
         coalesce(locality_raw, locality_resolved, micro_market) as location_label,
         broker_name as broker_name, broker_phone as broker_phone,
         created_at, created_at as first_seen, last_seen_at as last_seen,
         landmark_name as landmark_name, 'listing'::text as listing_source,
         raw_message_id as representative_raw_message_id, updated_at,
         'commercial_rent_listings'::text as card_table
  from public.commercial_rent_listings;

create or replace view public.requirements_unified as
  select id, tenant_id, raw_message_id, 'residential_sale_requirements'::text as req_type, building_name as building_name,
         coalesce(micro_market, locality_resolved, locality_raw) as micro_market,
         broker_name as broker_name, broker_phone as broker_phone,
         bhk_options as bhk_options, budget_min as budget_min, budget_max as budget_max,
         carpet_area_min_sqft as carpet_area_min_sqft, carpet_area_max_sqft as carpet_area_max_sqft,
         status as status, created_at
  from public.residential_sale_requirements
union all
  select id, tenant_id, raw_message_id, 'residential_rent_requirements'::text as req_type, building_name as building_name,
         coalesce(micro_market, locality_resolved, locality_raw) as micro_market,
         broker_name as broker_name, broker_phone as broker_phone,
         bhk_options as bhk_options, budget_min as budget_min, budget_max as budget_max,
         carpet_area_min_sqft as carpet_area_min_sqft, carpet_area_max_sqft as carpet_area_max_sqft,
         status as status, created_at
  from public.residential_rent_requirements
union all
  select id, tenant_id, raw_message_id, 'commercial_sale_requirements'::text as req_type, building_name as building_name,
         coalesce(micro_market, locality_resolved, locality_raw) as micro_market,
         broker_name as broker_name, broker_phone as broker_phone,
         bhk_options as bhk_options, budget_min as budget_min, budget_max as budget_max,
         carpet_area_min_sqft as carpet_area_min_sqft, carpet_area_max_sqft as carpet_area_max_sqft,
         status as status, created_at
  from public.commercial_sale_requirements
union all
  select id, tenant_id, raw_message_id, 'commercial_rent_requirements'::text as req_type, building_name as building_name,
         coalesce(micro_market, locality_resolved, locality_raw) as micro_market,
         broker_name as broker_name, broker_phone as broker_phone,
         bhk_options as bhk_options, budget_min as budget_min, budget_max as budget_max,
         carpet_area_min_sqft as carpet_area_min_sqft, carpet_area_max_sqft as carpet_area_max_sqft,
         status as status, created_at
  from public.commercial_rent_requirements;

create or replace view public.parsed_output_unified as
  select id, tenant_id, raw_message_id, listing_index, upper(transaction_type) as intent,
         transaction_type, bhk::text as bhk, carpet_area_sqft as area, carpet_area_sqft as area_sqft,
         total_asking_price as price, 'abs'::text as price_unit, furnishing_status as furnishing, locality_raw as locality_raw,
         locality_resolved as locality_resolved, locality_raw as location_raw,
         coalesce(micro_market, locality_resolved, locality_raw) as micro_market,
         building_name as building_name, broker_id as broker_id,
         broker_name as broker_name, broker_phone as broker_phone, created_at,
         created_at as first_seen, last_seen_at as last_seen,
         'listing'::text as message_type, null as profile_name, raw_payload as raw_payload, summary_title as summary_title
  from public.residential_sale_listings
union all
  select id, tenant_id, raw_message_id, listing_index, upper(transaction_type) as intent,
         transaction_type, bhk::text as bhk, carpet_area_sqft as area, carpet_area_sqft as area_sqft,
         monthly_rent as price, 'abs'::text as price_unit, furnishing_status as furnishing, locality_raw as locality_raw,
         locality_resolved as locality_resolved, locality_raw as location_raw,
         coalesce(micro_market, locality_resolved, locality_raw) as micro_market,
         building_name as building_name, broker_id as broker_id,
         broker_name as broker_name, broker_phone as broker_phone, created_at,
         created_at as first_seen, last_seen_at as last_seen,
         'listing'::text as message_type, null as profile_name, raw_payload as raw_payload, summary_title as summary_title
  from public.residential_rent_listings
union all
  select id, tenant_id, raw_message_id, listing_index, upper(transaction_type) as intent,
         transaction_type, null as bhk, carpet_area_sqft as area, carpet_area_sqft as area_sqft,
         total_asking_price as price, 'abs'::text as price_unit, null as furnishing, locality_raw as locality_raw,
         locality_resolved as locality_resolved, locality_raw as location_raw,
         coalesce(micro_market, locality_resolved, locality_raw) as micro_market,
         building_name as building_name, broker_id as broker_id,
         broker_name as broker_name, broker_phone as broker_phone, created_at,
         created_at as first_seen, last_seen_at as last_seen,
         'listing'::text as message_type, null as profile_name, raw_payload as raw_payload, summary_title as summary_title
  from public.commercial_sale_listings
union all
  select id, tenant_id, raw_message_id, listing_index, upper(transaction_type) as intent,
         transaction_type, null as bhk, carpet_area_sqft as area, carpet_area_sqft as area_sqft,
         monthly_rent as price, 'abs'::text as price_unit, null as furnishing, locality_raw as locality_raw,
         locality_resolved as locality_resolved, locality_raw as location_raw,
         coalesce(micro_market, locality_resolved, locality_raw) as micro_market,
         building_name as building_name, broker_id as broker_id,
         broker_name as broker_name, broker_phone as broker_phone, created_at,
         created_at as first_seen, last_seen_at as last_seen,
         'listing'::text as message_type, null as profile_name, raw_payload as raw_payload, summary_title as summary_title
  from public.commercial_rent_listings
union all
  select id, tenant_id, raw_message_id, listing_index, upper(transaction_type) as intent,
         transaction_type, bhk_options[1]::text as bhk, area_max_sqft as area, carpet_area_sqft as area_sqft,
         total_asking_price as price, 'abs'::text as price_unit, furnishing_status as furnishing, locality_raw as locality_raw,
         locality_resolved as locality_resolved, locality_raw as location_raw,
         coalesce(micro_market, locality_resolved, locality_raw) as micro_market,
         building_name as building_name, broker_id as broker_id,
         broker_name as broker_name, broker_phone as broker_phone, created_at,
         created_at as first_seen, last_seen_at as last_seen,
         'requirement'::text as message_type, null as profile_name, raw_payload as raw_payload, summary_title as summary_title
  from public.residential_sale_requirements
union all
  select id, tenant_id, raw_message_id, listing_index, upper(transaction_type) as intent,
         transaction_type, bhk_options[1]::text as bhk, area_max_sqft as area, carpet_area_sqft as area_sqft,
         total_asking_price as price, 'abs'::text as price_unit, furnishing_status as furnishing, locality_raw as locality_raw,
         locality_resolved as locality_resolved, locality_raw as location_raw,
         coalesce(micro_market, locality_resolved, locality_raw) as micro_market,
         building_name as building_name, broker_id as broker_id,
         broker_name as broker_name, broker_phone as broker_phone, created_at,
         created_at as first_seen, last_seen_at as last_seen,
         'requirement'::text as message_type, null as profile_name, raw_payload as raw_payload, summary_title as summary_title
  from public.residential_rent_requirements
union all
  select id, tenant_id, raw_message_id, listing_index, upper(transaction_type) as intent,
         transaction_type, bhk_options[1]::text as bhk, area_max_sqft as area, carpet_area_sqft as area_sqft,
         total_asking_price as price, 'abs'::text as price_unit, furnishing_status as furnishing, locality_raw as locality_raw,
         locality_resolved as locality_resolved, locality_raw as location_raw,
         coalesce(micro_market, locality_resolved, locality_raw) as micro_market,
         building_name as building_name, broker_id as broker_id,
         broker_name as broker_name, broker_phone as broker_phone, created_at,
         created_at as first_seen, last_seen_at as last_seen,
         'requirement'::text as message_type, null as profile_name, raw_payload as raw_payload, summary_title as summary_title
  from public.commercial_sale_requirements
union all
  select id, tenant_id, raw_message_id, listing_index, upper(transaction_type) as intent,
         transaction_type, bhk_options[1]::text as bhk, area_max_sqft as area, carpet_area_sqft as area_sqft,
         total_asking_price as price, 'abs'::text as price_unit, furnishing_status as furnishing, locality_raw as locality_raw,
         locality_resolved as locality_resolved, locality_raw as location_raw,
         coalesce(micro_market, locality_resolved, locality_raw) as micro_market,
         building_name as building_name, broker_id as broker_id,
         broker_name as broker_name, broker_phone as broker_phone, created_at,
         created_at as first_seen, last_seen_at as last_seen,
         'requirement'::text as message_type, null as profile_name, raw_payload as raw_payload, summary_title as summary_title
  from public.commercial_rent_requirements;

grant select on public.listings_unified to service_role;
grant select on public.requirements_unified to service_role;
grant select on public.parsed_output_unified to service_role;
