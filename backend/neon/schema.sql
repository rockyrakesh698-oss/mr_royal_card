CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE TABLE IF NOT EXISTS shops (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), name text NOT NULL, slug text NOT NULL UNIQUE,
 owner_name text NOT NULL, owner_phone varchar(10) NOT NULL, address text, area text,
 status text NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','active','suspended','rejected')),
 qr_token uuid NOT NULL DEFAULT gen_random_uuid() UNIQUE, created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS shop_users (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), shop_id uuid NOT NULL REFERENCES shops(id) ON DELETE CASCADE,
 full_name text NOT NULL, phone varchar(10) NOT NULL, pin_hash text NOT NULL,
 role text NOT NULL DEFAULT 'owner' CHECK(role IN ('owner','staff')), active boolean NOT NULL DEFAULT true,
 created_at timestamptz NOT NULL DEFAULT now(), UNIQUE(shop_id,phone)
);
CREATE TABLE IF NOT EXISTS customers (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), phone varchar(10) NOT NULL UNIQUE, display_name text,
 created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS loyalty_programs (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), shop_id uuid NOT NULL UNIQUE REFERENCES shops(id) ON DELETE CASCADE,
 purchase_min_paise integer NOT NULL DEFAULT 0 CHECK(purchase_min_paise>=0),
 stamps_required integer NOT NULL DEFAULT 5 CHECK(stamps_required BETWEEN 1 AND 100),
 reward_title text NOT NULL DEFAULT 'Free reward', reward_description text,
 active boolean NOT NULL DEFAULT true, updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS invoices (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), shop_id uuid NOT NULL REFERENCES shops(id) ON DELETE CASCADE,
 invoice_number text NOT NULL, amount_paise integer NOT NULL CHECK(amount_paise>0),
 customer_id uuid NOT NULL REFERENCES customers(id), verified_by uuid REFERENCES shop_users(id),
 created_at timestamptz NOT NULL DEFAULT now(), UNIQUE(shop_id,invoice_number)
);
CREATE TABLE IF NOT EXISTS stamp_transactions (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), shop_id uuid NOT NULL REFERENCES shops(id) ON DELETE CASCADE,
 customer_id uuid NOT NULL REFERENCES customers(id), invoice_id uuid NOT NULL UNIQUE REFERENCES invoices(id),
 stamps integer NOT NULL DEFAULT 1 CHECK(stamps>0), created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS reward_redemptions (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), shop_id uuid NOT NULL REFERENCES shops(id) ON DELETE CASCADE,
 customer_id uuid NOT NULL REFERENCES customers(id), stamps_used integer NOT NULL CHECK(stamps_used>0),
 reward_title text NOT NULL, redeemed_by uuid REFERENCES shop_users(id), created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS subscriptions (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), shop_id uuid NOT NULL REFERENCES shops(id) ON DELETE CASCADE,
 plan_name text NOT NULL DEFAULT 'Launch', amount_paise integer NOT NULL DEFAULT 29900 CHECK(amount_paise>=0),
 status text NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','active','expired','cancelled','refunded')),
 starts_at timestamptz, ends_at timestamptz, created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS subscription_payments (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), subscription_id uuid NOT NULL REFERENCES subscriptions(id) ON DELETE CASCADE,
 provider text, provider_reference text UNIQUE, amount_paise integer NOT NULL CHECK(amount_paise>=0),
 status text NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','verified','failed','refunded')),
 paid_at timestamptz, verified_at timestamptz, created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS expenses (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), category text NOT NULL, description text,
 amount_paise integer NOT NULL CHECK(amount_paise>=0), incurred_on date NOT NULL DEFAULT CURRENT_DATE,
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS audit_logs (
 id bigserial PRIMARY KEY, actor_type text NOT NULL CHECK(actor_type IN ('admin','shop_user','system')),
 actor_id uuid, action text NOT NULL, entity_type text NOT NULL, entity_id uuid,
 metadata jsonb NOT NULL DEFAULT '{}'::jsonb, created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_shops_status ON shops(status);
CREATE INDEX IF NOT EXISTS idx_shop_users_phone ON shop_users(phone);
CREATE INDEX IF NOT EXISTS idx_customers_phone ON customers(phone);
CREATE INDEX IF NOT EXISTS idx_stamps_shop_customer ON stamp_transactions(shop_id,customer_id);
CREATE INDEX IF NOT EXISTS idx_invoices_shop_date ON invoices(shop_id,created_at DESC);
CREATE INDEX IF NOT EXISTS idx_subscriptions_shop_status ON subscriptions(shop_id,status);
CREATE INDEX IF NOT EXISTS idx_audit_created ON audit_logs(created_at DESC);
