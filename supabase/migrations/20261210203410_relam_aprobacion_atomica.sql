CREATE OR REPLACE FUNCTION public.relam_aprobar_acreditacion(p_id uuid, p_matricula text, p_ano integer, p_notas text)
RETURNS text LANGUAGE plpgsql SECURITY INVOKER SET search_path = '' AS $$
DECLARE
  a public.renmcycf_acreditaciones_relam%ROWTYPE;
  v_mat text := btrim(coalesce(p_matricula, ''));
  v_nombre text;
  v_existente text;
BEGIN
  IF auth.uid() IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.renmcycf_roles r WHERE r.user_id = auth.uid() AND r.activo
      AND (r.rol = 'superadmin' OR coalesce(r.modulos_permitidos, '[]'::jsonb) ? 'mod-sistema')
  ) THEN RAISE EXCEPTION 'No tenés permisos para aprobar acreditaciones RELAM'; END IF;
  SELECT * INTO a FROM public.renmcycf_acreditaciones_relam WHERE id = p_id AND deleted_at IS NULL FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'No se encontró el expediente RELAM'; END IF;
  IF a.estado = 'APROBADO' AND a.matricula_asignada IS NOT NULL THEN RETURN a.matricula_asignada; END IF;
  IF a.estado IS NULL OR a.estado NOT IN ('PENDIENTE','EN AUDITORIA') THEN RAISE EXCEPTION 'El expediente no está habilitado para aprobarse'; END IF;
  IF a.estado_pago IS DISTINCT FROM 'ACREDITADO' THEN RAISE EXCEPTION 'Primero acreditá el pago'; END IF;
  IF p_ano IS NULL OR p_ano < 1900 OR p_ano > EXTRACT(YEAR FROM CURRENT_DATE)::integer THEN RAISE EXCEPTION 'Ingresá un año de nacimiento válido'; END IF;
  IF v_mat = '' THEN RAISE EXCEPTION 'Ingresá un número de matrícula'; END IF;
  IF nullif(btrim(a.nombre),'') IS NULL OR nullif(btrim(a.documento),'') IS NULL OR nullif(btrim(a.profesion),'') IS NULL OR a.categoria IS NULL OR a.categoria NOT IN ('A1','A2','A3','A4') THEN
    RAISE EXCEPTION 'Completá nombre, documento, profesión y categoría antes de aprobar';
  END IF;
  SELECT matricula_oficial INTO v_existente FROM public.renmcycf_padron WHERE relam_acreditacion_id = a.id;
  IF FOUND THEN
    IF v_existente IS NULL THEN RAISE EXCEPTION 'Ya existe un registro vinculado sin número de matrícula; requiere revisión'; END IF;
    v_mat := v_existente;
    UPDATE public.renmcycf_padron SET ano_nacimiento = p_ano WHERE relam_acreditacion_id = a.id;
  ELSE
    v_nombre := regexp_replace(btrim(a.nombre), '\s+', ' ', 'g');
    IF EXISTS (SELECT 1 FROM public.renmcycf_padron WHERE dni = a.documento) THEN
      RAISE EXCEPTION 'El documento ya figura en el padrón; revisá el registro existente antes de asignar otra matrícula';
    END IF;
    IF EXISTS (SELECT 1 FROM public.renmcycf_padron WHERE matricula_oficial = v_mat) THEN
      RAISE EXCEPTION 'El número de matrícula ya está asignado; elegí otro';
    END IF;
    INSERT INTO public.renmcycf_padron(relam_acreditacion_id,matricula_oficial,fecha_alta,fecha_vencimiento,nombres,apellidos,dni,ano_nacimiento,profesion,categoria,foto_perfil_url,diploma_url,diplomas_urls,estado_legal,email,telefono,pais_codigo,pais_residencia,figurar_directorio)
    VALUES(a.id,v_mat,now(),now()+interval '1 year',split_part(v_nombre,' ',1),btrim(substr(v_nombre,length(split_part(v_nombre,' ',1))+1)),a.documento,p_ano,a.profesion,a.categoria,a.foto_perfil_url,a.titulo_url,CASE WHEN a.titulo_url IS NULL THEN '[]'::jsonb ELSE jsonb_build_array(a.titulo_url) END,'ACTIVO',a.email,a.telefono,coalesce(a.pais_codigo,'AR'),coalesce(a.pais_residencia,a.pais_codigo,'AR'),false);
  END IF;
  UPDATE public.renmcycf_acreditaciones_relam SET ano_nacimiento=p_ano,estado='APROBADO',matricula_asignada=v_mat,notas_admin=nullif(btrim(p_notas),'') WHERE id=a.id;
  IF NOT FOUND THEN RAISE EXCEPTION 'No se pudo actualizar el expediente'; END IF;
  RETURN v_mat;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.relam_aprobar_acreditacion(uuid,text,integer,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.relam_aprobar_acreditacion(uuid,text,integer,text) TO authenticated;
-- Mantener las lecturas anónimas explícitas de las columnas anteriores, sin exponer el nuevo año de nacimiento.
REVOKE SELECT ON public.renmcycf_acreditaciones_relam FROM anon;
GRANT SELECT (id,nombre,documento,pais_codigo,pais_residencia,email,telefono,profesion,categoria,foto_perfil_url,titulo_url,comprobante_url,estado_pago,estado,terminos_aceptados,fecha_aceptacion,pago_acreditado_at,pago_monto_usd,pago_referencia,matricula_asignada,notas_admin,user_id,user_email,deleted_at,created_at,updated_at) ON public.renmcycf_acreditaciones_relam TO anon;
NOTIFY pgrst, 'reload schema';
