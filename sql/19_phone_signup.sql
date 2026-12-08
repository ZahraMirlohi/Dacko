-- ثبت‌نام و ورود با شمارهٔ موبایل: ایمیل دیگر اجباری نیست.
-- این فایل را یک بار در SQL Editor سوپابیس اجرا کنید.
alter table public.profiles alter column email drop not null;
alter table public.profiles alter column email set default '';

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
begin
  begin
    if not exists (select 1 from public.profiles where user_id = new.id) then
      insert into public.profiles (user_id, email, phone, name, unique_id, total_xp)
      values (
        new.id,
        coalesce(new.email, ''),
        new.phone,
        coalesce(
          nullif(new.raw_user_meta_data ->> 'name', ''),
          nullif(new.raw_user_meta_data ->> 'full_name', ''),
          nullif(split_part(coalesce(new.email, ''), '@', 1), ''),
          'کاربر'
        ),
        public.generate_unique_id(),
        0
      );
    end if;
  exception when others then
    raise warning 'handle_new_user profiles: %', sqlerrm;
  end;

  begin
    if not exists (select 1 from public.user_progress where user_id = new.id) then
      insert into public.user_progress (user_id, total_xp) values (new.id, 0);
    end if;
  exception when others then
    raise warning 'handle_new_user user_progress: %', sqlerrm;
  end;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();
