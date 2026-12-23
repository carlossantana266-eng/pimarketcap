-- PiMarket Cap V7: moderação segura. Execute no SQL Editor do MESMO projeto.
BEGIN;
CREATE TABLE IF NOT EXISTS public.profiles (
 id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
 display_name text,
 role text NOT NULL DEFAULT 'member' CHECK (role IN ('member','moderator','admin')),
 created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
-- Impede alteração de cargo via API do navegador, mesmo se uma política antiga permitir UPDATE.
REVOKE UPDATE ON public.profiles FROM anon, authenticated;
GRANT SELECT ON public.profiles TO authenticated;
GRANT UPDATE(display_name) ON public.profiles TO authenticated;
DROP POLICY IF EXISTS profiles_select_own ON public.profiles;
CREATE POLICY profiles_select_own ON public.profiles FOR SELECT TO authenticated USING (id = (SELECT auth.uid()));
DROP POLICY IF EXISTS profiles_update_own_name ON public.profiles;
CREATE POLICY profiles_update_own_name ON public.profiles FOR UPDATE TO authenticated
 USING (id = (SELECT auth.uid())) WITH CHECK (id = (SELECT auth.uid()));
-- Perfis para contas anteriores à criação da tabela; todas começam como member.
INSERT INTO public.profiles(id, role)
 SELECT id, 'member' FROM auth.users ON CONFLICT (id) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.project_moderation_log (
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 project_id uuid NOT NULL REFERENCES public.community_projects(id) ON DELETE CASCADE,
 moderator_id uuid NOT NULL REFERENCES auth.users(id),
 old_status text NOT NULL,
 new_status text NOT NULL,
 note text,
 created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.project_moderation_log ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.project_moderation_log FROM anon, authenticated;

CREATE OR REPLACE FUNCTION public.pimc_admin_list_projects()
RETURNS TABLE(id uuid, name text, category text, url text, description text, status text, created_at timestamptz, reviewed_at timestamptz)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
 IF NOT EXISTS (SELECT 1 FROM public.profiles p WHERE p.id = (SELECT auth.uid()) AND p.role IN ('admin','moderator')) THEN
   RAISE EXCEPTION 'Acesso negado: conta sem permissão de moderação' USING ERRCODE='42501';
 END IF;
 RETURN QUERY SELECT cp.id, cp.name, cp.category, cp.url, cp.description, cp.status, cp.created_at, cp.reviewed_at
 FROM public.community_projects cp ORDER BY CASE cp.status WHEN 'pending' THEN 0 ELSE 1 END, cp.created_at DESC LIMIT 300;
END; $$;

CREATE OR REPLACE FUNCTION public.pimc_admin_review_project(p_project_id uuid, p_decision text, p_note text DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE previous_status text;
BEGIN
 IF NOT EXISTS (SELECT 1 FROM public.profiles p WHERE p.id = (SELECT auth.uid()) AND p.role IN ('admin','moderator')) THEN
   RAISE EXCEPTION 'Acesso negado: conta sem permissão de moderação' USING ERRCODE='42501';
 END IF;
 IF p_decision NOT IN ('approved','rejected') THEN
   RAISE EXCEPTION 'Decisão inválida';
 END IF;
 SELECT status INTO previous_status FROM public.community_projects WHERE id=p_project_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Projeto não encontrado'; END IF;
 IF previous_status <> 'pending' THEN RAISE EXCEPTION 'Somente projetos pendentes podem ser revisados'; END IF;
 UPDATE public.community_projects SET status=p_decision, reviewed_at=now(), reviewed_by=(SELECT auth.uid()) WHERE id=p_project_id;
 INSERT INTO public.project_moderation_log(project_id,moderator_id,old_status,new_status,note)
 VALUES(p_project_id,(SELECT auth.uid()),previous_status,p_decision,left(coalesce(p_note,''),500));
END; $$;
REVOKE ALL ON FUNCTION public.pimc_admin_list_projects() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.pimc_admin_review_project(uuid,text,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.pimc_admin_list_projects() TO authenticated;
GRANT EXECUTE ON FUNCTION public.pimc_admin_review_project(uuid,text,text) TO authenticated;
COMMIT;
NOTIFY pgrst, 'reload schema';

-- APÓS executar: descubra seu UUID em Authentication > Users.
-- Substitua UUID-DA-SUA-CONTA pelo ID real e execute ESTA linha SEPARADAMENTE:
-- INSERT INTO public.profiles(id,role) VALUES ('UUID-DA-SUA-CONTA','admin')
-- ON CONFLICT(id) DO UPDATE SET role='admin';
-- Nunca execute a promoção com um UUID que não seja o seu.
