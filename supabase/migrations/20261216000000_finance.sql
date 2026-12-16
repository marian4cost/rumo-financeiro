begin;

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  monthly_income_cents bigint not null check (monthly_income_cents >= 0),
  essentials_cents bigint not null check (essentials_cents >= 0),
  emergency_target_cents bigint generated always as (essentials_cents * 6) stored,
  objective text not null check (objective in ('income', 'growth', 'currency', 'hybrid')),
  risk text not null check (risk in ('conservative', 'moderate', 'aggressive')),
  target_fixed numeric(5,2) not null default 35 check (target_fixed between 0 and 100),
  target_stocks numeric(5,2) not null default 30 check (target_stocks between 0 and 100),
  target_reits numeric(5,2) not null default 20 check (target_reits between 0 and 100),
  target_international numeric(5,2) not null default 15 check (target_international between 0 and 100),
  check (target_fixed + target_stocks + target_reits + target_international = 100)
);

create table public.budget_rules (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  month date check (extract(day from month) = 1),
  essentials_pct numeric(5,2) not null default 50 check (essentials_pct between 0 and 100),
  wants_pct numeric(5,2) not null default 30 check (wants_pct between 0 and 100),
  investments_pct numeric(5,2) not null default 20 check (investments_pct between 0 and 100),
  check (essentials_pct + wants_pct + investments_pct = 100),
  unique nulls not distinct (user_id, month)
);

create table public.transactions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  description text not null check (length(trim(description)) > 0),
  category text not null check (category in ('income', 'essentials', 'wants', 'investments')),
  amount_cents bigint not null check (amount_cents > 0),
  starts_on date not null,
  installments smallint not null default 1 check (installments between 0 and 120)
);
create index transactions_user_date on public.transactions(user_id, starts_on);

create table public.reserves (
  user_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('emergency', 'opportunity')),
  balance_cents bigint not null default 0 check (balance_cents >= 0),
  contribution_pct numeric(5,2) not null check (contribution_pct between 0 and 100),
  primary key (user_id, kind)
);

create table public.assets_watchlist (
  user_id uuid not null references public.profiles(id) on delete cascade,
  ticker text not null check (ticker ~ '^[A-Z][A-Z0-9]{2,13}$'),
  asset_class text not null check (asset_class in ('fixed', 'stocks_br', 'reits', 'international')),
  current_price_cents bigint not null check (current_price_cents > 0),
  manual_ceiling_cents bigint check (manual_ceiling_cents > 0),
  annual_avg_dividend_cents bigint check (annual_avg_dividend_cents >= 0),
  month_change numeric,
  quarter_change numeric,
  distance_from_52w_high numeric,
  dividend_yield numeric,
  pe numeric,
  pb numeric,
  roe numeric,
  revenue_growth numeric,
  net_debt_to_ebitda numeric,
  perennial boolean not null default false,
  high_conviction boolean not null default false,
  quote_source text not null check (quote_source in ('brapi', 'manual', 'mock')),
  quoted_at timestamptz,
  primary key (user_id, ticker)
);

create table public.portfolio_positions (
  user_id uuid not null,
  ticker text not null,
  quantity bigint not null check (quantity >= 0),
  cost_basis_cents bigint not null check (cost_basis_cents >= 0),
  check (quantity > 0 or cost_basis_cents = 0),
  primary key (user_id, ticker),
  foreign key (user_id, ticker) references public.assets_watchlist(user_id,ticker) on delete cascade
);

create table public.portfolio_operations (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null,
  ticker text not null,
  kind text not null check (kind in ('buy', 'sell', 'bonus')),
  quantity bigint not null check (quantity > 0),
  unit_price_cents bigint not null check (unit_price_cents > 0 or (unit_price_cents = 0 and kind = 'bonus')),
  traded_on date not null,
  created_at timestamptz not null default now(),
  foreign key (user_id, ticker) references public.assets_watchlist(user_id,ticker) on delete cascade
);
create index portfolio_operations_user_date on public.portfolio_operations(user_id, traded_on);

create table public.dividends (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null,
  ticker text not null,
  kind text not null check (kind in ('dividend', 'interest_on_equity', 'distribution')),
  amount_cents bigint not null check (amount_cents > 0),
  ex_date date,
  payment_date date not null,
  check (ex_date is null or payment_date >= ex_date),
  foreign key (user_id, ticker) references public.assets_watchlist(user_id,ticker) on delete cascade
);
create index dividends_user_date on public.dividends(user_id, payment_date);

alter table public.profiles enable row level security;
create policy own_profile on public.profiles for all to authenticated
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);
revoke all on public.profiles from anon;
grant select, insert, update, delete on public.profiles to authenticated;

do $rls$
declare
  table_name text;
begin
  foreach table_name in array array[
    'budget_rules', 'transactions', 'reserves', 'assets_watchlist',
    'portfolio_positions', 'portfolio_operations', 'dividends'
  ]
  loop
    execute format('alter table public.%I enable row level security', table_name);
    execute format('revoke all on public.%I from anon', table_name);
    execute format('grant select, insert, update, delete on public.%I to authenticated', table_name);
    execute format(
      'create policy own_rows on public.%I for all to authenticated
       using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id)',
      table_name
    );
  end loop;
end
$rls$;

commit;
