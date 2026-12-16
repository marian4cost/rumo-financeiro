begin;

alter table public.assets_watchlist
  drop constraint assets_watchlist_ticker_check,
  add constraint assets_watchlist_identifier check (ticker ~ '^[A-Z0-9][A-Z0-9._-]{0,31}$'),
  drop constraint assets_watchlist_asset_class_check,
  add constraint assets_watchlist_asset_class_check
    check (asset_class in ('fixed', 'stocks_br', 'reits', 'international', 'other')),
  add column asset_type text,
  add column display_name text,
  add column market_segment text,
  add column issuer text,
  add column maturity date,
  add column contracted_rate text,
  add column market_cap_cents bigint,
  add column revenue_cents bigint,
  add column net_margin_pct numeric;

alter table public.portfolio_operations
  alter column quantity type numeric(20,8),
  add column broker text not null default '';

alter table public.portfolio_positions
  drop constraint portfolio_positions_pkey,
  alter column quantity type numeric(20,8),
  add column broker text not null default '',
  add column broker_key text generated always as (lower(regexp_replace(btrim(broker), '[[:space:]]+', ' ', 'g'))) stored,
  add primary key (user_id, ticker, broker_key);

alter table public.dividends add column broker text not null default '';

commit;
