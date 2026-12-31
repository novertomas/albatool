-- ============================================================
-- عقارات البتول — ترقية ديسمبر 2026 (الأراضي + المزارع والمصانع + البروفايل + تعديل الأدمن)
-- شغّل الملف ده مرة واحدة من: Supabase Dashboard > SQL Editor > New query > Run
-- آمن لو شغلته أكتر من مرة (if not exists / drop policy if exists / or replace).
-- الأعمدة القديمة (baths / finish / floor / year / amenities / views / thumbs / lat / lng)
-- اتشغلت خلاص في migration.sql الأول — مش محتاج تعيدها.
-- ============================================================


-- 1) حقول الأرض والمحل الجديدة
alter table public.listings add column if not exists facade_m  numeric(10,2);  -- واجهة الأرض / واجهة المحل بالمتر
alter table public.listings add column if not exists depth_m   numeric(10,2);  -- عمق الأرض بالمتر
alter table public.listings add column if not exists street_w  numeric(10,2);  -- عرض الشارع بالمتر
alter table public.listings add column if not exists is_corner boolean default false; -- ناصية

create index if not exists listings_user_idx on public.listings (user_id);


-- 2) جدول البروفايل (اسم + صورة) — صفحة "حسابي"
create table if not exists public.profiles (
  id         uuid primary key references auth.users(id) on delete cascade,
  full_name  text,
  avatar_url text,
  updated_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

grant select on public.profiles to anon, authenticated;
grant insert, update on public.profiles to authenticated;

drop policy if exists "profiles read all" on public.profiles;
create policy "profiles read all" on public.profiles
  for select using (true);

drop policy if exists "profiles insert own" on public.profiles;
create policy "profiles insert own" on public.profiles
  for insert to authenticated
  with check (id = auth.uid());

drop policy if exists "profiles update own" on public.profiles;
create policy "profiles update own" on public.profiles
  for update to authenticated
  using (id = auth.uid())
  with check (id = auth.uid());


-- 3) أي حساب جديد يتعمله سطر بروفايل تلقائيًا
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, full_name)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'full_name', split_part(coalesce(new.email, ''), '@', 1))
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();


-- 4) المشرف يقدر يعدّل أي إعلان قبل ما يوافق عليه
--    (الشرط بيقرأ جدول admins، و RLS على admins بتخلي كل مستخدم يشوف سطره هو بس)
drop policy if exists "admins update any listing" on public.listings;
create policy "admins update any listing" on public.listings
  for update to authenticated
  using (exists (select 1 from public.admins a where a.user_id = auth.uid()))
  with check (exists (select 1 from public.admins a where a.user_id = auth.uid()));


-- 5) حقول المزرعة والمصنع (النوعين الجديدين)
alter table public.listings add column if not exists crop         text;     -- المحصول / الزراعة
alter table public.listings add column if not exists water_src    text;     -- مصدر المياه
alter table public.listings add column if not exists wells        integer default 0;  -- عدد الآبار
alter table public.listings add column if not exists has_power    boolean default false; -- كهرباء موصلة
alter table public.listings add column if not exists buildings    text;     -- مبنى / استراحة
alter table public.listings add column if not exists activity     text;     -- النشاط الصناعي
alter table public.listings add column if not exists power_supply text;     -- القوة الكهربائية
alter table public.listings add column if not exists height_m     numeric(8,2); -- ارتفاع السقف
alter table public.listings add column if not exists licensed     boolean default false; -- رخصة صناعية
alter table public.listings add column if not exists has_offices  boolean default false; -- مكاتب إدارية


-- 6) كود الإعلان القصير (BT-1001) — بيظهر على الكارت والإعلان والواتساب
alter table public.listings add column if not exists code text;

-- تعبئة الإعلانات القديمة بنفس القاعدة اللي الموقع بيستخدمها: BT-1000 + رقم الإعلان
update public.listings set code = 'BT-' || (1000 + id) where code is null;

-- الإعلانات الجديدة تاخد الرقم اللي بعده تلقائي من غير ما الموقع يبعته
create sequence if not exists public.listing_code_seq;
select setval(
  'public.listing_code_seq',
  coalesce((select max(1000 + id) from public.listings), 1000) + 1,
  false
);
alter table public.listings alter column code set default ('BT-' || nextval('public.listing_code_seq'));

-- الكود ما يتكررش
create unique index if not exists listings_code_uidx on public.listings (code);


-- ============================================================
-- ملاحظات:
-- • صور البروفايل بتترفع في نفس bucket "media" جوه فولدر المستخدم،
--   فمش محتاج bucket جديد. اتأكد بس إن bucket "media" public.
-- • لو لسه مضفتش نفسك كمشرف:
--   insert into public.admins (user_id)
--   select id from auth.users where email = 'YOUR_EMAIL_HERE'
--   on conflict do nothing;
-- ============================================================
