-- NIGHTlife: edição segura dos cadastros gratuitos e gestão das fotos.
-- Não altera quotas, planos, pagamentos, nem a propriedade dos estabelecimentos.

CREATE OR REPLACE FUNCTION public.nightlife_listar_cadastros_gratuitos_regionais_edicao()
RETURNS TABLE(id uuid,nome text,tipo text,endereco text,telefone text,whatsapp text,horario_funcionamento text,cidade text,estado text,total_fotos bigint,fotos jsonb)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,public AS $function$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.nightlife_admins_regionais a WHERE a.usuario_id=auth.uid() AND a.ativo IS TRUE) THEN
  RAISE EXCEPTION 'Acesso regional não autorizado.';
 END IF;
 RETURN QUERY
 SELECT e.id,e.nome::text,e.tipo::text,e.endereco::text,e.telefone::text,e.whatsapp::text,
        e.horario_funcionamento::text,e.cidade::text,trim(e.estado)::text,count(f.id),
        coalesce(jsonb_agg(jsonb_build_object('id',f.id,'caminho',f.caminho,'legenda',f.legenda) ORDER BY f.criado_em DESC) FILTER(WHERE f.id IS NOT NULL),'[]'::jsonb)
 FROM public.estabelecimentos e
 LEFT JOIN public.fotos_estabelecimentos_nightlife f ON f.estabelecimento_id=e.id
 WHERE e.usuario_id=auth.uid() AND e.cadastro_regional_gratuito IS TRUE AND e.ativo IS TRUE
 GROUP BY e.id ORDER BY e.criado_em DESC;
END;$function$;

CREATE OR REPLACE FUNCTION public.nightlife_atualizar_cadastro_gratuito(
 p_estabelecimento_id uuid,p_nome text,p_tipo text,p_endereco text,p_telefone text,p_whatsapp text,p_horario text,p_cidade text
) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $function$
DECLARE v_estado text;v_usuario_id uuid;v_cidades text[];
BEGIN
 SELECT upper(trim(e.estado)),e.usuario_id INTO v_estado,v_usuario_id
 FROM public.estabelecimentos e WHERE e.id=p_estabelecimento_id AND e.cadastro_regional_gratuito IS TRUE FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Cadastro gratuito não encontrado.'; END IF;
 IF NOT public.nightlife_eh_admin_supremo() THEN
  IF v_usuario_id IS DISTINCT FROM auth.uid() OR NOT public.nightlife_admin_regional_tem_acesso(p_estabelecimento_id) THEN
   RAISE EXCEPTION 'Você não tem permissão para editar este estabelecimento.';
  END IF;
  SELECT coalesce(a.cidades,'{}'::text[]) INTO v_cidades FROM public.nightlife_admins_regionais a
  WHERE a.usuario_id=auth.uid() AND a.ativo IS TRUE AND upper(trim(a.estado))=v_estado LIMIT 1;
  IF cardinality(v_cidades)>0 AND NOT EXISTS(SELECT 1 FROM unnest(v_cidades) c WHERE lower(trim(c))=lower(trim(coalesce(p_cidade,'')))) THEN
   RAISE EXCEPTION 'Cidade fora da sua autorização regional.';
  END IF;
 END IF;
 IF p_nome IS NULL OR length(trim(p_nome))<2 OR length(trim(p_nome))>120 THEN RAISE EXCEPTION 'Informe um nome válido.'; END IF;
 IF p_endereco IS NULL OR length(trim(p_endereco))<5 THEN RAISE EXCEPTION 'Informe o endereço completo.'; END IF;
 IF p_cidade IS NULL OR length(trim(p_cidade))<2 THEN RAISE EXCEPTION 'Informe uma cidade válida.'; END IF;
 IF p_tipo IS NULL OR p_tipo NOT IN ('Restaurante familiar','Cafeteria','Lanchonete','Sorveteria','Padaria','Parque','Museu','Centro cultural','Shopping','Livraria','Centro esportivo','Praça') THEN
  RAISE EXCEPTION 'Categoria não permitida para o catálogo de todas as idades.';
 END IF;
 UPDATE public.estabelecimentos SET nome=trim(p_nome),tipo=trim(p_tipo),endereco=trim(p_endereco),
  telefone=nullif(trim(coalesce(p_telefone,'')),''),whatsapp=nullif(trim(coalesce(p_whatsapp,'')),''),
  horario_funcionamento=nullif(trim(coalesce(p_horario,'')),''),cidade=trim(p_cidade)
 WHERE id=p_estabelecimento_id AND cadastro_regional_gratuito IS TRUE;
END;$function$;

REVOKE ALL ON FUNCTION public.nightlife_listar_cadastros_gratuitos_regionais_edicao() FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.nightlife_atualizar_cadastro_gratuito(uuid,text,text,text,text,text,text,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.nightlife_listar_cadastros_gratuitos_regionais_edicao() TO authenticated;
GRANT EXECUTE ON FUNCTION public.nightlife_atualizar_cadastro_gratuito(uuid,text,text,text,text,text,text,text) TO authenticated;

DROP POLICY IF EXISTS "NIGHTlife supremo insere fotos gratuitas" ON public.fotos_estabelecimentos_nightlife;
CREATE POLICY "NIGHTlife supremo insere fotos gratuitas" ON public.fotos_estabelecimentos_nightlife
FOR INSERT TO authenticated WITH CHECK(public.nightlife_eh_admin_supremo() AND EXISTS(
 SELECT 1 FROM public.estabelecimentos e WHERE e.id=estabelecimento_id AND e.cadastro_regional_gratuito IS TRUE));
DROP POLICY IF EXISTS "NIGHTlife supremo remove fotos gratuitas" ON public.fotos_estabelecimentos_nightlife;
CREATE POLICY "NIGHTlife supremo remove fotos gratuitas" ON public.fotos_estabelecimentos_nightlife
FOR DELETE TO authenticated USING(public.nightlife_eh_admin_supremo() AND EXISTS(
 SELECT 1 FROM public.estabelecimentos e WHERE e.id=estabelecimento_id AND e.cadastro_regional_gratuito IS TRUE));

DROP POLICY IF EXISTS "NIGHTlife supremo envia arquivos de cadastros gratuitos" ON storage.objects;
CREATE POLICY "NIGHTlife supremo envia arquivos de cadastros gratuitos" ON storage.objects
FOR INSERT TO authenticated WITH CHECK(bucket_id='nightlife-estabelecimentos'
 AND (storage.foldername(name))[1]=(auth.uid())::text AND public.nightlife_eh_admin_supremo()
 AND EXISTS(SELECT 1 FROM public.estabelecimentos e WHERE e.id::text=(storage.foldername(name))[2] AND e.cadastro_regional_gratuito IS TRUE));
DROP POLICY IF EXISTS "NIGHTlife supremo apaga arquivos de cadastros gratuitos" ON storage.objects;
CREATE POLICY "NIGHTlife supremo apaga arquivos de cadastros gratuitos" ON storage.objects
FOR DELETE TO authenticated USING(bucket_id='nightlife-estabelecimentos'
 AND (storage.foldername(name))[1]=(auth.uid())::text AND public.nightlife_eh_admin_supremo()
 AND EXISTS(SELECT 1 FROM public.estabelecimentos e WHERE e.id::text=(storage.foldername(name))[2] AND e.cadastro_regional_gratuito IS TRUE));
