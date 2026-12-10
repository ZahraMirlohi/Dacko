-- لاگ ارسال پیامک برای محدودیت نرخ (جلوگیری از SMS bombing). فقط Edge Function با service role به آن دست می‌زند.
create table if not exists public.sms_log (
  id bigserial primary key,
  phone text not null,
  created_at timestamptz not null default now()
);
create index if not exists sms_log_phone_time on public.sms_log (phone, created_at desc);
create index if not exists sms_log_time on public.sms_log (created_at desc);
alter table public.sms_log enable row level security; -- بدون policy: از برنامه قابل دسترسی نیست
