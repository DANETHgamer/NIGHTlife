-- Permite que somente o Administrador Supremo publique estabelecimentos gratuitos nacionais.
-- Mantém os cadastros regionais existentes e suas quotas independentes.
CREATE OR REPLACE FUNCTION public.nightlife_criar_estabelecimento_supremo_gratuito(
 p_nome text,
 p_tipo text,
 p_endereco text,
 p_telefone text,
 p_horario text,
 p_cidade text,
 p_estado text,
 p_latitude numeric DEFAULT NULL,
 p_longitude numeric DEFAULT NULL
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,public
AS $function$
DECLARE
 v_estado text;
 v_total integer;
 v_id uuid;
BEGIN
 IF NOT public.nightlife_eh_admin_supremo() THEN
  RAISE EXCEPTION 'Acesso exclusivo do Administrador Supremo.';
 END IF;

 PERFORM pg_advisory_xact_lock(hashtextextended(auth.uid()::text,0));
 v_estado:=upper(trim(coalesce(p_estado,'')));
 IF v_estado NOT IN ('AC','AL','AP','AM','BA','CE','DF','ES','GO','MA','MT','MS','MG','PA','PB','PR','PE','PI','RJ','RN','RS','RO','RR','SC','SP','SE','TO') THEN
  RAISE EXCEPTION 'Selecione um estado válido.';
 END IF;
 IF p_nome IS NULL OR length(trim(p_nome))<2 OR length(trim(p_nome))>120 THEN
  RAISE EXCEPTION 'Informe um nome válido.';
 END IF;
 IF p_endereco IS NULL OR length(trim(p_endereco))<5 THEN
  RAISE EXCEPTION 'Informe o endereço completo.';
 END IF;
 IF p_cidade IS NULL OR length(trim(p_cidade))<2 THEN
  RAISE EXCEPTION 'Informe a cidade.';
 END IF;
 IF p_tipo IS NULL OR p_tipo NOT IN ('Restaurante familiar','Cafeteria','Lanchonete','Sorveteria','Padaria','Parque','Museu','Centro cultural','Shopping','Livraria','Centro esportivo','Praça') THEN
  RAISE EXCEPTION 'Categoria não permitida para o catálogo de todas as idades.';
 END IF;
 IF (p_latitude IS NULL) <> (p_longitude IS NULL) THEN
  RAISE EXCEPTION 'A localização GPS deve conter latitude e longitude.';
 END IF;
 IF p_latitude IS NOT NULL AND (p_latitude < -90 OR p_latitude > 90 OR p_longitude < -180 OR p_longitude > 180) THEN
  RAISE EXCEPTION 'Coordenadas GPS inválidas.';
 END IF;

 SELECT count(*) INTO v_total
 FROM public.estabelecimentos
 WHERE usuario_id=auth.uid() AND cadastro_regional_gratuito IS TRUE AND ativo IS TRUE;
 IF v_total>=25 THEN
  RAISE EXCEPTION 'Limite de 25 cadastros gratuitos ativos nesta conta Suprema.';
 END IF;

 INSERT INTO public.estabelecimentos(
  nome,tipo,endereco,telefone,horario_funcionamento,cidade,estado,latitude,longitude,
  usuario_id,status_plano,mensalidade,teste_termina_em,vencimento_em,tolerancia_ate,
  cadastro_informativo,cadastro_regional_gratuito,adequado_todas_idades,ativo,visivel_publico
 ) VALUES (
  trim(p_nome),trim(p_tipo),trim(p_endereco),nullif(trim(coalesce(p_telefone,'')),''),
  nullif(trim(coalesce(p_horario,'')),''),trim(p_cidade),v_estado,p_latitude,p_longitude,
  auth.uid(),'informativo',0,NULL,NULL,NULL,false,true,true,true,true
 ) RETURNING id INTO v_id;
 RETURN v_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.nightlife_criar_estabelecimento_supremo_gratuito(text,text,text,text,text,text,text,numeric,numeric) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.nightlife_criar_estabelecimento_supremo_gratuito(text,text,text,text,text,text,text,numeric,numeric) TO authenticated;
