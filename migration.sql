-- ============================================================
-- عقارات البتول — ترقية قاعدة البيانات (Supabase)
-- شغّل الملف ده مرة واحدة من: Supabase Dashboard > SQL Editor > New query > Run
-- كل الأوامر آمنة لو شغلتها أكتر من مرة (if not exists / or replace).
-- ============================================================

-- 1) أعمدة جديدة على جدول الإعلانات
alter table public.listings add column if not exists baths     integer   default 0;
alter table public.listings add column if not exists finish    text;
alter table public.listings add column if not exists floor     text;
alter table public.listings add column if not exists year      integer;
alter table public.listings add column if not exists amenities text[];
alter table public.listings add column if not exists views     integer   default 0;
alter table public.listings add column if not exists thumbs    text[];   -- نسخة 400px لكل صورة (الكارت يستخدمها)
alter table public.listings add column if not exists lat       double precision;
alter table public.listings add column if not exists lng       double precision;

-- 2) فهارس للسرعة
create index if not exists listings_created_idx on public.listings (created_at desc);
create index if not exists listings_status_idx  on public.listings (status);
create index if not exists listings_region_idx  on public.listings (region);

-- 3) عدّاد المشاهدات: دالة آمنة تقدر تناديها من الموقع بدون صلاحية تعديل الجدول
create or replace function public.increment_views(p_id bigint)
returns void
language sql
security definer
set search_path = public
as $$
  update public.listings
     set views = coalesce(views, 0) + 1
   where id = p_id;
$$;

revoke all on function public.increment_views(bigint) from public;
grant execute on function public.increment_views(bigint) to anon, authenticated;

-- 4) جدول المشرفين: كل مستخدم مسجل يقدر يشوف سطره هو بس (للتأكد إنه مشرف)
alter table public.admins enable row level security;
grant select on public.admins to authenticated;

drop policy if exists "admins read own row" on public.admins;
create policy "admins read own row" on public.admins
  for select to authenticated
  using (user_id = auth.uid());

-- 5) صلاحيات قراءة الإعلانات للزوار
grant select on public.listings to anon, authenticated;

-- 6) (اختياري) تأكد إن bucket الصور public
--    Storage > media > Edit > Public bucket = ON
--    أو من SQL:
-- update storage.buckets set public = true where id = 'media';

-- ============================================================
-- إضافة نفسك كمشرف (بعد ما تعمل حساب من الموقع):
-- insert into public.admins (user_id)
-- select id from auth.users where email = 'YOUR_EMAIL_HERE'
-- on conflict do nothing;
-- ============================================================
