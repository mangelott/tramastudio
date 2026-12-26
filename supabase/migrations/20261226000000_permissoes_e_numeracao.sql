-- =====================================================================
-- Permissões e numeração
-- A app envia sempre com upsert (insert … on conflict do update). O Postgres
-- aplica então à linha proposta as regras de insert E de leitura, e corre os
-- triggers de insert mesmo quando o registo já existe. As regras abaixo
-- contam com isso, e com o reenvio de um registo já recebido.
-- Correr UMA vez, inteiro. Não altera nem apaga dados existentes.
-- =====================================================================
begin;

-- ---------------------------------------------------------------------
-- Perfis: o primeiro utilizador é gestor ativo; os seguintes entram como
-- técnicos inativos, até o gestor os ativar em Backoffice → Utilizadores.
-- ---------------------------------------------------------------------
alter table public.perfis alter column ativo set default false;

create or replace function public.criar_perfil()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  primeiro boolean := not exists (select 1 from public.perfis);
begin
  insert into public.perfis (id, nome, email, papel, ativo)
  values (
    new.id,
    coalesce(new.raw_user_meta_data ->> 'nome', split_part(new.email, '@', 1)),
    new.email,
    case when primeiro then 'gestor'::public.papel else 'tecnico'::public.papel end,
    primeiro
  );
  return new;
end $$;

-- ---------------------------------------------------------------------
-- Clientes
-- ---------------------------------------------------------------------
-- Um cliente acabado de criar ainda não existe na tabela: decide-se pela linha.
drop policy clientes_ler on public.clientes;
create policy clientes_ler on public.clientes for select to authenticated
  using (public.pode_ver_cliente(id) or (criado_por = auth.uid() and public.eh_ativo()));

-- O upsert de um cliente já existente também passa por aqui.
drop policy clientes_criar on public.clientes;
create policy clientes_criar on public.clientes for insert to authenticated
  with check (public.eh_ativo()
              and (criado_por = auth.uid() or public.eh_gestor() or public.pode_ver_cliente(id)));

-- Quem criou o cliente não muda (só o gestor o pode alterar).
create or replace function public.manter_criador()
returns trigger language plpgsql as $$
begin
  if not public.eh_gestor() then
    new.criado_por := old.criado_por;
  end if;
  return new;
end $$;
create trigger clientes_criador before update on public.clientes
  for each row execute function public.manter_criador();

-- ---------------------------------------------------------------------
-- Visitas: o cliente da visita tem de ser visível para quem a altera.
-- ---------------------------------------------------------------------
drop policy visitas_alterar on public.visitas;
create policy visitas_alterar on public.visitas for update to authenticated
  using (public.eh_gestor() or (tecnico_id = auth.uid() and public.eh_ativo()))
  with check (public.eh_gestor() or (tecnico_id = auth.uid() and public.pode_ver_cliente(cliente_id)));

-- ---------------------------------------------------------------------
-- Numeração: um número por orçamento, atribuído só pela base de dados.
-- ---------------------------------------------------------------------
create or replace function public.numerar_orcamento()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  s text := 'ORC' || to_char(now(), 'YYYY');
  n int;
begin
  -- Reenvio de um orçamento que já existe: não gasta número.
  if exists (select 1 from public.orcamentos o where o.id = new.id) then
    return new;
  end if;
  insert into public.contadores (serie, ultimo) values (s, 1)
    on conflict (serie) do update set ultimo = public.contadores.ultimo + 1
    returning ultimo into n;
  new.numero := 'ORC ' || to_char(now(), 'YYYY') || '/' || lpad(n::text, 4, '0');
  return new;
end $$;

create or replace function public.manter_numero()
returns trigger language plpgsql as $$
begin
  new.numero := old.numero;
  return new;
end $$;
-- «a_» para correr antes dos restantes triggers de update (ordem alfabética).
create trigger a_orcamentos_manter_numero before update on public.orcamentos
  for each row execute function public.manter_numero();

-- ---------------------------------------------------------------------
-- Orçamentos: aceitação com assinatura e conteúdo fechado depois dela.
-- ---------------------------------------------------------------------
create or replace function public.orcamento_assinado(oid uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.documentos d
    join public.assinaturas a on a.documento_id = d.id
    where d.orcamento_id = oid and d.tipo = 'orcamento'
      and d.estado <> 'anulado' and d.deleted_at is null)
$$;

create or replace function public.validar_aceitacao()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  soma numeric;
  linhas int;
  linhas_erradas int;
begin
  if new.estado <> 'aceite' then return new; end if;
  if tg_op = 'UPDATE' then
    if old.estado = 'aceite' then return new; end if;
  elsif exists (select 1 from public.orcamentos o where o.id = new.id) then
    return new; -- upsert de um orçamento existente: valida-se no update
  end if;

  if not public.orcamento_assinado(new.id) then
    raise exception 'O orçamento só pode ser aceite depois de assinado pelo cliente.';
  end if;

  select count(*), coalesce(sum(l.total), 0),
         count(*) filter (where abs(l.total - l.quantidade * l.preco_unitario) > 0.01)
    into linhas, soma, linhas_erradas
    from public.orcamento_linhas l where l.orcamento_id = new.id;

  -- Tolerância de 1 cêntimo para arredondamentos.
  if linhas = 0 or linhas_erradas > 0
     or new.subtotal <> soma
     or abs(new.desconto_valor - new.subtotal * new.desconto_pct / 100) > 0.01
     or abs(new.iva_valor - (new.subtotal - new.desconto_valor) * new.iva_pct / 100) > 0.01
     or new.total <> new.subtotal - new.desconto_valor + new.iva_valor then
    raise exception 'Os totais do orçamento não correspondem às linhas.';
  end if;
  return new;
end $$;
create trigger orcamentos_aceitar before insert or update on public.orcamentos
  for each row execute function public.validar_aceitacao();

-- Assinado: só o estado pode mudar. Aceite: nada muda.
-- Um reenvio sem alterações é ignorado, para a sincronização não falhar.
create or replace function public.bloquear_orcamento_aceite()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if old.estado <> 'aceite' and not public.orcamento_assinado(old.id) then
    return coalesce(new, old);
  end if;
  if tg_op = 'UPDATE' then
    if to_jsonb(new) - 'updated_at' = to_jsonb(old) - 'updated_at' then
      return null;
    end if;
    if old.estado <> 'aceite'
       and to_jsonb(new) - 'updated_at' - 'estado' = to_jsonb(old) - 'updated_at' - 'estado' then
      return new;
    end if;
  end if;
  raise exception 'O orçamento % já foi assinado e não pode ser alterado.', old.numero;
end $$;

create or replace function public.bloquear_linhas_aceites()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  fechado boolean;
begin
  -- Reenvio de uma linha que já existe: decide-se no update.
  if tg_op = 'INSERT' then
    if exists (select 1 from public.orcamento_linhas l where l.id = new.id) then
      return new;
    end if;
  end if;

  select exists (
    select 1 from public.orcamentos o
    where o.id in (new.orcamento_id, old.orcamento_id)
      and (o.estado = 'aceite' or public.orcamento_assinado(o.id))) into fechado;
  if not fechado then return coalesce(new, old); end if;

  -- Sem alterações: ignora, e assim o custo registado também não é recalculado.
  if tg_op = 'UPDATE' then
    if to_jsonb(new) - 'updated_at' = to_jsonb(old) - 'updated_at' then
      return null;
    end if;
  end if;
  raise exception 'As linhas de um orçamento assinado não podem ser alteradas.';
end $$;

-- ---------------------------------------------------------------------
-- Documentos e assinaturas
-- ---------------------------------------------------------------------
drop policy documentos_ler on public.documentos;
create policy documentos_ler on public.documentos for select to authenticated
  using (public.eh_gestor()
         or (visita_id is not null and public.pode_ver_visita(visita_id))
         or (visita_id is null and public.pode_ver_cliente(cliente_id)));

drop policy documentos_criar on public.documentos;
create policy documentos_criar on public.documentos for insert to authenticated
  with check (public.eh_ativo() and public.pode_ver_cliente(cliente_id)
              and (visita_id is null or public.pode_ver_visita(visita_id))
              and (orcamento_id is null or public.pode_ver_orcamento(orcamento_id)));

drop policy documentos_alterar on public.documentos;
create policy documentos_alterar on public.documentos for update to authenticated
  using (public.pode_ver_documento(id))
  with check (public.eh_ativo() and public.pode_ver_cliente(cliente_id)
              and (visita_id is null or public.pode_ver_visita(visita_id))
              and (orcamento_id is null or public.pode_ver_orcamento(orcamento_id)));

-- Depois de assinado, só mudam o estado e os dados de envio.
create or replace function public.congelar_documento()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  livres text[] := array['estado', 'enviado_para', 'enviado_em', 'deleted_at', 'updated_at'];
begin
  if old.estado <> 'assinado'
     and not exists (select 1 from public.assinaturas a where a.documento_id = old.id) then
    return new;
  end if;
  if to_jsonb(new) - livres <> to_jsonb(old) - livres then
    raise exception 'Um documento assinado não pode ser alterado.';
  end if;
  if new.estado is distinct from old.estado then
    if new.estado = 'gerado' or old.estado = 'anulado' then
      raise exception 'Um documento assinado não volta a um estado anterior.';
    end if;
    if new.estado = 'anulado' and not public.eh_gestor() then
      raise exception 'Só o gestor pode anular um documento assinado.';
    end if;
  end if;
  return new;
end $$;
create trigger documentos_congelar before update on public.documentos
  for each row execute function public.congelar_documento();

-- A assinatura refere-se exatamente ao PDF registado.
create or replace function public.validar_assinatura()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if not exists (
    select 1 from public.documentos d
    where d.id = new.documento_id and d.sha256 = new.sha256_pdf
      and d.estado <> 'anulado' and d.deleted_at is null) then
    raise exception 'A assinatura não corresponde ao documento registado.';
  end if;
  return new;
end $$;
create trigger assinaturas_validar before insert on public.assinaturas
  for each row execute function public.validar_assinatura();

-- Ficheiros de documentos assinados não se apagam.
create or replace function public.ficheiro_assinado(caminho text)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.assinaturas a
    join public.documentos d on d.id = a.documento_id
    where d.storage_path = caminho or a.imagem_path = caminho)
$$;
drop policy ficheiros_apagar on storage.objects;
create policy ficheiros_apagar on storage.objects for delete to authenticated
  using (bucket_id in ('fotos', 'documentos') and public.eh_gestor()
         and not public.ficheiro_assinado(name));

-- Só usada dentro de triggers: não fica disponível na API.
revoke execute on function public.orcamento_assinado(uuid) from public, anon, authenticated;

commit;
