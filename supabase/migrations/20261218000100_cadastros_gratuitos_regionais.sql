-- NIGHTlife: cadastros gratuitos regionais, publicados por estado.
-- Escopo restrito à nova funcionalidade; preserva cadastros e planos existentes.
ALTER TABLE public.estabelecimentos
 ADD COLUMN IF NOT EXISTS cadastro_regional_gratuito boolean NOT NULL DEFAULT false,
 ADD COLUMN IF NOT EXISTS adequado_todas_idades boolean NOT NULL DEFAULT false;

ALTER TABLE public.estabelecimentos DROP CONSTRAINT IF EXISTS estabelecimentos_cadastro_regional_gratuito_check;
ALTER TABLE public.estabelecimentos ADD CONSTRAINT estabelecimentos_cadastro_regional_gratuito_check CHECK (
 NOT cadastro_regional_gratuito OR (
  usuario_id IS NOT NULL AND status_plano='informativo' AND mensalidade=0
  AND cadastro_informativo IS FALSE AND adequado_todas_idades IS TRUE
  AND cidade IS NOT NULL AND estado IS NOT NULL
 )
);
CREATE INDEX IF NOT EXISTS idx_estabelecimentos_cadastros_gratuitos_regionais
 ON public.estabelecimentos(usuario_id,estado,ativo) WHERE cadastro_regional_gratuito IS TRUE;

DROP POLICY IF EXISTS "Publico le apenas estabelecimentos publicados" ON public.estabelecimentos;
CREATE POLICY "Publico le apenas estabelecimentos publicados" ON public.estabelecimentos FOR SELECT TO anon
USING (ativo IS TRUE AND visivel_publico IS TRUE AND (
 (cadastro_informativo IS TRUE AND status_plano='informativo')
 OR (cadastro_informativo IS FALSE AND status_plano IN ('teste','ativo','tolerancia'))
 OR (cadastro_regional_gratuito IS TRUE AND adequado_todas_idades IS TRUE AND status_plano='informativo')
));
GRANT SELECT (id,nome,endereco,telefone,horario_funcionamento,tipo,cidade,estado,ativo,criado_em,latitude,longitude,cadastro_informativo,cadastro_regional_gratuito,adequado_todas_idades,fonte_url,fonte_consultada_em) ON public.estabelecimentos TO anon;

-- Sessões autenticadas também podem ler somente os registros já publicados.
-- A política administrativa existente continua preservando o acesso interno autorizado.
DROP POLICY IF EXISTS "Usuarios autenticados leem estabelecimentos publicados" ON public.estabelecimentos;
CREATE POLICY "Usuarios autenticados leem estabelecimentos publicados" ON public.estabelecimentos FOR SELECT TO authenticated
USING (ativo IS TRUE AND visivel_publico IS TRUE AND (
 (cadastro_informativo IS TRUE AND status_plano='informativo')
 OR (cadastro_informativo IS FALSE AND status_plano IN ('teste','ativo','tolerancia'))
 OR (cadastro_regional_gratuito IS TRUE AND adequado_todas_idades IS TRUE AND status_plano='informativo')
));

CREATE OR REPLACE VIEW public.estabelecimentos_publicos WITH (security_barrier=true,security_invoker=true) AS
SELECT id,nome,endereco,telefone,horario_funcionamento,tipo,cidade,estado,ativo,criado_em,latitude,longitude,cadastro_informativo,fonte_url,fonte_consultada_em,cadastro_regional_gratuito,adequado_todas_idades
FROM public.estabelecimentos;
GRANT SELECT ON public.estabelecimentos_publicos TO anon,authenticated;

CREATE OR REPLACE FUNCTION public.nightlife_criar_estabelecimento_regional_gratuito(
 p_nome text,p_tipo text,p_endereco text,p_telefone text,p_horario text,p_cidade text,p_latitude numeric DEFAULT NULL,p_longitude numeric DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE v_estado text;v_cidades text[];v_total integer;v_id uuid;
BEGIN
 PERFORM 1 FROM public.nightlife_admins_regionais a WHERE a.usuario_id=auth.uid() AND a.ativo IS TRUE FOR UPDATE;
 SELECT upper(trim(a.estado)),coalesce(a.cidades,'{}'::text[]) INTO v_estado,v_cidades
 FROM public.nightlife_admins_regionais a WHERE a.usuario_id=auth.uid() AND a.ativo IS TRUE LIMIT 1;
 IF v_estado IS NULL THEN RAISE EXCEPTION 'Acesso regional não autorizado.'; END IF;
 IF p_nome IS NULL OR length(trim(p_nome))<2 OR length(trim(p_nome))>120 THEN RAISE EXCEPTION 'Informe um nome válido.'; END IF;
 IF p_endereco IS NULL OR length(trim(p_endereco))<5 THEN RAISE EXCEPTION 'Informe o endereço completo.'; END IF;
 IF p_cidade IS NULL OR length(trim(p_cidade))<2 THEN RAISE EXCEPTION 'Informe a cidade.'; END IF;
 IF cardinality(v_cidades)>0 AND NOT EXISTS(SELECT 1 FROM unnest(v_cidades) c WHERE lower(trim(c))=lower(trim(p_cidade))) THEN RAISE EXCEPTION 'Cidade fora da sua autorização regional.'; END IF;
 IF p_tipo IS NULL OR p_tipo NOT IN ('Restaurante familiar','Cafeteria','Lanchonete','Sorveteria','Padaria','Parque','Museu','Centro cultural','Shopping','Livraria','Centro esportivo','Praça') THEN RAISE EXCEPTION 'Categoria não permitida para o catálogo de todas as idades.'; END IF;
 IF (p_latitude IS NULL) <> (p_longitude IS NULL) THEN RAISE EXCEPTION 'Latitude e longitude devem ser informadas juntas.'; END IF;
 IF p_latitude IS NOT NULL AND (p_latitude < -90 OR p_latitude > 90 OR p_longitude < -180 OR p_longitude > 180) THEN RAISE EXCEPTION 'Coordenadas fora dos limites válidos.'; END IF;
 SELECT count(*) INTO v_total FROM public.estabelecimentos WHERE usuario_id=auth.uid() AND estado=v_estado AND cadastro_regional_gratuito IS TRUE AND ativo IS TRUE;
 IF v_total>=25 THEN RAISE EXCEPTION 'Limite de 25 cadastros gratuitos ativos. Exclua um para liberar uma vaga.'; END IF;
 INSERT INTO public.estabelecimentos(nome,tipo,endereco,telefone,horario_funcionamento,cidade,estado,latitude,longitude,usuario_id,status_plano,mensalidade,teste_termina_em,vencimento_em,tolerancia_ate,cadastro_informativo,cadastro_regional_gratuito,adequado_todas_idades,ativo,visivel_publico)
 VALUES(trim(p_nome),trim(p_tipo),trim(p_endereco),nullif(trim(coalesce(p_telefone,'')),''),nullif(trim(coalesce(p_horario,'')),''),trim(p_cidade),v_estado,p_latitude,p_longitude,auth.uid(),'informativo',0,NULL,NULL,NULL,false,true,true,true,true)
 RETURNING id INTO v_id;
 RETURN v_id;
END;$$;

CREATE OR REPLACE FUNCTION public.nightlife_listar_cadastros_gratuitos_regionais()
RETURNS TABLE(id uuid,nome text,tipo text,endereco text,telefone text,horario_funcionamento text,cidade text,estado text,total_fotos bigint)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,public AS $$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.nightlife_admins_regionais a WHERE a.usuario_id=auth.uid() AND a.ativo IS TRUE) THEN RAISE EXCEPTION 'Acesso regional não autorizado.'; END IF;
 RETURN QUERY SELECT e.id,e.nome::text,e.tipo::text,e.endereco::text,e.telefone::text,e.horario_funcionamento::text,e.cidade::text,trim(e.estado)::text,count(f.id)
 FROM public.estabelecimentos e LEFT JOIN public.fotos_estabelecimentos_nightlife f ON f.estabelecimento_id=e.id
 WHERE e.usuario_id=auth.uid() AND e.cadastro_regional_gratuito IS TRUE AND e.ativo IS TRUE
 GROUP BY e.id ORDER BY e.criado_em DESC;
END;$$;

CREATE OR REPLACE FUNCTION public.nightlife_excluir_cadastro_gratuito_regional(p_estabelecimento_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
BEGIN
 UPDATE public.estabelecimentos SET ativo=false,visivel_publico=false,cadastro_regional_gratuito=false
 WHERE id=p_estabelecimento_id AND usuario_id=auth.uid() AND cadastro_regional_gratuito IS TRUE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Cadastro gratuito não encontrado ou sem permissão.'; END IF;
END;$$;

CREATE OR REPLACE FUNCTION public.nightlife_limitar_fotos_cadastro_gratuito()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE v_total integer;
BEGIN
 PERFORM 1 FROM public.estabelecimentos e WHERE e.id=NEW.estabelecimento_id FOR UPDATE;
 IF EXISTS(SELECT 1 FROM public.estabelecimentos e WHERE e.id=NEW.estabelecimento_id AND e.cadastro_regional_gratuito IS TRUE) THEN
  SELECT count(*) INTO v_total FROM public.fotos_estabelecimentos_nightlife f WHERE f.estabelecimento_id=NEW.estabelecimento_id;
  IF v_total>=6 THEN RAISE EXCEPTION 'Cada cadastro gratuito pode ter no máximo 6 fotos.'; END IF;
 END IF;
 RETURN NEW;
END;$$;
DROP TRIGGER IF EXISTS nightlife_limite_fotos_cadastro_gratuito ON public.fotos_estabelecimentos_nightlife;
CREATE TRIGGER nightlife_limite_fotos_cadastro_gratuito BEFORE INSERT ON public.fotos_estabelecimentos_nightlife FOR EACH ROW EXECUTE FUNCTION public.nightlife_limitar_fotos_cadastro_gratuito();


-- Reativação de cadastro gratuito também respeita o limite de 25.
-- O bloqueio da linha do administrador serializa criação e reativação concorrentes.
CREATE OR REPLACE FUNCTION public.nightlife_alterar_status_estabelecimento_regional(
 p_estabelecimento_id uuid,p_ativo boolean
) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $function$
DECLARE v_estado text;v_regional boolean;v_dono uuid;v_total integer;
BEGIN
 IF NOT public.nightlife_admin_regional_tem_acesso(p_estabelecimento_id) THEN
  RAISE EXCEPTION 'Você só pode administrar estabelecimentos da sua região.';
 END IF;
 SELECT upper(trim(e.estado)),e.cadastro_regional_gratuito,e.usuario_id
 INTO v_estado,v_regional,v_dono
 FROM public.estabelecimentos e
 WHERE e.id=p_estabelecimento_id
 FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Estabelecimento não encontrado.'; END IF;

 -- A quota é vinculada ao criador, mesmo quando outro administrador regional opera a região.
 IF p_ativo IS TRUE AND v_regional IS TRUE THEN
  IF v_dono IS NULL THEN RAISE EXCEPTION 'O cadastro gratuito não possui administrador responsável.'; END IF;
  PERFORM 1 FROM public.nightlife_admins_regionais a
  WHERE a.usuario_id=v_dono AND a.ativo IS TRUE
    AND upper(trim(a.estado))=v_estado
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'O administrador responsável pelo cadastro não possui acesso regional ativo.'; END IF;

  SELECT count(*) INTO v_total FROM public.estabelecimentos e
  WHERE e.usuario_id=v_dono AND upper(trim(e.estado))=v_estado
    AND e.cadastro_regional_gratuito IS TRUE AND e.ativo IS TRUE
    AND e.id<>p_estabelecimento_id;
  IF v_total>=25 THEN
   RAISE EXCEPTION 'Limite de 25 cadastros gratuitos ativos para o administrador responsável. Desative ou exclua outro cadastro antes de reativar.';
  END IF;
 END IF;
 UPDATE public.estabelecimentos SET ativo=p_ativo WHERE id=p_estabelecimento_id;
END;
$;

REVOKE ALL ON FUNCTION public.nightlife_criar_estabelecimento_regional_gratuito(text,text,text,text,text,text,numeric,numeric) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.nightlife_listar_cadastros_gratuitos_regionais() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.nightlife_excluir_cadastro_gratuito_regional(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.nightlife_criar_estabelecimento_regional_gratuito(text,text,text,text,text,text,numeric,numeric) TO authenticated;
GRANT EXECUTE ON FUNCTION public.nightlife_listar_cadastros_gratuitos_regionais() TO authenticated;
GRANT EXECUTE ON FUNCTION public.nightlife_excluir_cadastro_gratuito_regional(uuid) TO authenticated;

REVOKE ALL ON FUNCTION public.nightlife_limitar_fotos_cadastro_gratuito() FROM PUBLIC,anon,authenticated;
