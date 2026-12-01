-- 1 Ara 2026: "Benden Bekleyenler" (Ulaş'ın karar kuyruğu) + "Sistem durumu" nabzı.
-- Asistanlar servis anahtarıyla doğrudan ekler/günceller (~/whatsapp-export-0850/araclar/karar.py).
-- Panel yalnız okur; kararı d_karar_bekleyen_ver RPC'siyle yazar. Yalnız rol=yonetici görür.
-- Kişisel veri (telefon, IBAN, TC) alanı BİLEREK yok.
create table if not exists public.d_karar_bekleyen (
  id bigserial primary key,
  olusturma timestamptz not null default now(),
  kaynak text not null default 'genel' check (kaynak in ('0530','0850','grispi','genel')),
  oncelik text not null default 'normal' check (oncelik in ('acil','bugun','normal')),
  son_tarih timestamptz,
  baslik text not null,
  kim text,
  ozet text,
  secenekler jsonb not null default '[{"kod":"onay","etiket":"Onayla"},{"kod":"ret","etiket":"Reddet"}]'::jsonb,
  oneri text,
  durum text not null default 'bekliyor' check (durum in ('bekliyor','karar_verildi','iptal')),
  karar text,
  karar_notu text,
  karar_veren text,
  karar_zamani timestamptz,
  uygulandi boolean not null default false,
  uygulama_notu text
);
create index if not exists d_karar_bekleyen_durum on public.d_karar_bekleyen (durum, olusturma desc);

create table if not exists public.d_sistem_nabiz (
  bilesen text primary key,
  son_nabiz timestamptz not null default now(),
  durum text not null default 'ok' check (durum in ('ok','uyari','hata')),
  mesaj text
);

alter table public.d_karar_bekleyen enable row level security;
alter table public.d_sistem_nabiz enable row level security;
drop policy if exists d_karar_bekleyen_oku on public.d_karar_bekleyen;
create policy d_karar_bekleyen_oku on public.d_karar_bekleyen for select using (public.d_yonetici_mi());
drop policy if exists d_sistem_nabiz_oku on public.d_sistem_nabiz;
create policy d_sistem_nabiz_oku on public.d_sistem_nabiz for select using (public.d_yonetici_mi());
revoke insert, update, delete on public.d_karar_bekleyen, public.d_sistem_nabiz from anon, authenticated;

create or replace function public.d_karar_bekleyen_ver(p_id bigint, p_karar text, p_notu text default null)
returns void language plpgsql security definer set search_path=public as $$
declare r public.d_karar_bekleyen;
begin
  if not public.d_yonetici_mi() then raise exception 'sadece_yonetici'; end if;
  select * into r from public.d_karar_bekleyen where id = p_id for update;
  if not found then raise exception 'yok'; end if;
  if r.uygulandi or r.durum = 'iptal' then raise exception 'degistirilemez'; end if;
  if not exists (select 1 from jsonb_array_elements(r.secenekler) s where s->>'kod' = p_karar) then raise exception 'gecersiz_secenek'; end if;
  update public.d_karar_bekleyen set durum = 'karar_verildi', karar = p_karar, karar_notu = nullif(trim(coalesce(p_notu,'')), ''),
    karar_veren = lower(auth.jwt()->>'email'), karar_zamani = now() where id = p_id;
end $$;
revoke execute on function public.d_karar_bekleyen_ver(bigint,text,text) from public, anon;
grant execute on function public.d_karar_bekleyen_ver(bigint,text,text) to authenticated;
