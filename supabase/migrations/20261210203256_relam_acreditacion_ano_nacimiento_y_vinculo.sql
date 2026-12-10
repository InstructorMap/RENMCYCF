ALTER TABLE public.renmcycf_acreditaciones_relam ADD COLUMN ano_nacimiento integer CHECK (ano_nacimiento BETWEEN 1900 AND EXTRACT(YEAR FROM CURRENT_DATE)::integer);
ALTER TABLE public.renmcycf_padron ADD COLUMN relam_acreditacion_id uuid UNIQUE REFERENCES public.renmcycf_acreditaciones_relam(id) ON DELETE SET NULL;
NOTIFY pgrst, 'reload schema';
