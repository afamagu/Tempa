-- Halve the geographic delay for newly scheduled letters.
-- Keep the seeded variation and the existing function privileges.
CREATE OR REPLACE FUNCTION public.compute_deliver_at(p_sender_id uuid, p_recipient_id uuid, p_seed uuid)
 RETURNS timestamp with time zone
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$

declare
  v_sender_region text;
  v_recipient_region text;
  v_sender_country_code text;
  v_recipient_country_code text;
  v_sender_continent text;
  v_recipient_continent text;
  v_band_min interval;
  v_band_max interval;
  v_unit double precision;
  v_base interval;
  v_jitter interval;

begin

  if auth.uid() is null or auth.uid() not in (p_sender_id, p_recipient_id) then
    raise exception 'Not authorized to compute delivery for this pair.';
  end if;

  select region, country_code
  into v_sender_region, v_sender_country_code
  from public.profiles
  where id = p_sender_id;

  select region, country_code
  into v_recipient_region, v_recipient_country_code
  from public.profiles
  where id = p_recipient_id;

  if v_sender_country_code is null or v_recipient_country_code is null then

    v_band_min := interval '10 hours';
    v_band_max := interval '14 hours';

  else

    select continent
    into v_sender_continent
    from public.country_continent
    where country_code = v_sender_country_code;

    select continent
    into v_recipient_continent
    from public.country_continent
    where country_code = v_recipient_country_code;

    if v_sender_continent is null or v_recipient_continent is null then
      v_band_min := interval '10 hours';
      v_band_max := interval '14 hours';
    elsif
      v_sender_country_code = v_recipient_country_code
      and nullif(btrim(v_sender_region), '') is not null
      and v_sender_region = v_recipient_region
    then

      v_band_min := interval '1 hours';
      v_band_max := interval '2 hours';

    elsif v_sender_country_code = v_recipient_country_code then

      v_band_min := interval '3 hours';
      v_band_max := interval '5 hours';

    elsif v_sender_continent = v_recipient_continent then

      v_band_min := interval '6 hours';
      v_band_max := interval '9 hours';

    else

      v_band_min := interval '10 hours';
      v_band_max := interval '14 hours';

    end if;

  end if;

  v_unit :=
    ((hashtext(p_seed::text) & 2147483647)::bigint + 1)::double precision
    / 2147483648.0;

  v_base :=
    v_band_min + (v_band_max - v_band_min) / 2;

  v_jitter :=
    (v_band_max - v_band_min)
    * 0.125
    * (v_unit * 2 - 1);

  return now() + v_base + v_jitter;

end;
$function$;
