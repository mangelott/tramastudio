-- Testes de permissões, com os mesmos upserts que a app envia.
\set ON_ERROR_STOP 1
set client_min_messages = notice;

create schema t; grant usage on schema t to authenticated;
-- Falha se o comando for aceite, ou recusado por outro motivo.
create function t.recusa(nome text, cmd text, motivo text) returns void language plpgsql as $$
declare m text;
begin
  begin execute cmd;
  exception when others then m := sqlerrm; end;
  if m is null then raise exception 'FALHOU: % (foi aceite)', nome; end if;
  if m not ilike '%' || motivo || '%' then raise exception 'FALHOU: % (motivo: %)', nome, m; end if;
  raise notice 'ok  %', nome;
end $$;
create function t.igual(nome text, a text, b text) returns void language plpgsql as $$
begin
  if a is distinct from b then raise exception 'FALHOU: % (% em vez de %)', nome, a, b; end if;
  raise notice 'ok  %', nome;
end $$;
create function t.linhas(cmd text) returns text language plpgsql as $$
declare n int; begin execute cmd; get diagnostics n = row_count; return n::text; end $$;
create function t.sou(quem text) returns void language sql as $$
  select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000000' || quem, false) $$;
\o /dev/null

-- a = gestor, b e c = técnicos, d = conta por ativar
insert into auth.users (id, email) select ('00000000-0000-0000-0000-00000000000' || x)::uuid, x || '@x' from unnest(array['a','b','c','d']) with ordinality u(x, o) order by o;
select t.igual('primeiro utilizador é gestor ativo', (select papel || ' ' || ativo from perfis where email = 'a@x'), 'gestor true');
select t.igual('conta nova entra inativa', (select papel || ' ' || ativo from perfis where email = 'd@x'), 'tecnico false');

set role authenticated;
select t.sou('a');
update perfis set ativo = true where email in ('b@x', 'c@x');
select t.igual('gestor ativa técnicos', (select count(*)::text from perfis where ativo), '3');
insert into clientes (id, nome, criado_por) values ('10000000-0000-0000-0000-000000000009', 'Do gestor', auth.uid()) on conflict (id) do update set nome = excluded.nome;
insert into clientes (id, nome, criado_por) values ('10000000-0000-0000-0000-000000000008', 'Atribuído', auth.uid()) on conflict (id) do update set nome = excluded.nome;
insert into visitas (id, cliente_id, tecnico_id) values ('20000000-0000-0000-0000-000000000008', '10000000-0000-0000-0000-000000000008', '00000000-0000-0000-0000-00000000000b');

-- Conta inativa
select t.sou('d');
select t.igual('inativo não vê catálogo', (select count(*)::text from confecoes), '0');
select t.recusa('inativo não cria clientes', $$insert into clientes (nome) values ('x')$$, 'row-level security');

-- Clientes e visitas
select t.sou('b');
insert into clientes (id, nome, criado_por) values ('10000000-0000-0000-0000-000000000001', 'Ana', auth.uid()) on conflict (id) do update set nome = excluded.nome, criado_por = excluded.criado_por;
insert into clientes (id, nome, criado_por) values ('10000000-0000-0000-0000-000000000001', 'Ana R', auth.uid()) on conflict (id) do update set nome = excluded.nome, criado_por = excluded.criado_por;
select t.igual('técnico cria e edita cliente por upsert', (select nome from clientes where id = '10000000-0000-0000-0000-000000000001'), 'Ana R');
insert into clientes (id, nome, criado_por) values ('10000000-0000-0000-0000-000000000008', 'Editado', '00000000-0000-0000-0000-00000000000a') on conflict (id) do update set nome = excluded.nome, criado_por = excluded.criado_por;
select t.igual('técnico edita cliente de visita atribuída', (select nome from clientes where id = '10000000-0000-0000-0000-000000000008'), 'Editado');
update clientes set criado_por = auth.uid() where id = '10000000-0000-0000-0000-000000000008';
select t.igual('técnico não se torna criador', (select right(criado_por::text, 1) from clientes where id = '10000000-0000-0000-0000-000000000008'), 'a');
select t.recusa('técnico não escreve em cliente alheio', $$insert into clientes (id, nome, criado_por) values ('10000000-0000-0000-0000-000000000009', 'x', auth.uid()) on conflict (id) do update set nome = excluded.nome$$, 'row-level security');
select t.igual('técnico não vê cliente alheio', (select count(*)::text from clientes where id = '10000000-0000-0000-0000-000000000009'), '0');
insert into visitas (id, cliente_id, tecnico_id) values ('20000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', auth.uid()) on conflict (id) do update set estado = excluded.estado;
insert into visitas (id, cliente_id, tecnico_id, estado) values ('20000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', auth.uid(), 'em_curso') on conflict (id) do update set estado = excluded.estado, cliente_id = excluded.cliente_id;
select t.igual('técnico cria e edita visita por upsert', (select estado::text from visitas where id = '20000000-0000-0000-0000-000000000001'), 'em_curso');
select t.recusa('técnico não muda a visita para cliente alheio', $$update visitas set cliente_id = '10000000-0000-0000-0000-000000000009' where id = '20000000-0000-0000-0000-000000000001'$$, 'row-level security');
insert into janelas (id, visita_id, divisao) values ('30000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001', 'Sala') on conflict (id) do update set divisao = excluded.divisao;

-- Numeração
insert into orcamentos (id, visita_id) values ('40000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001') on conflict (id) do update set visita_id = excluded.visita_id;
insert into orcamentos (id, visita_id, subtotal, iva_valor, total) values ('40000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001', 100, 23, 123) on conflict (id) do update set subtotal = excluded.subtotal, iva_valor = excluded.iva_valor, total = excluded.total;
insert into orcamentos (id, visita_id, numero) values ('40000000-0000-0000-0000-000000000002', '20000000-0000-0000-0000-000000000001', 'ORC 9999/9999') on conflict (id) do update set numero = excluded.numero;
update orcamentos set numero = 'X' where id = '40000000-0000-0000-0000-000000000002';
select t.igual('numeração seguida e só da base de dados', (select string_agg(right(numero, 5), ' ' order by numero) from orcamentos), '/0001 /0002');

-- Aceitação e assinatura
insert into orcamento_linhas (id, orcamento_id, tipo, descricao, quantidade, preco_unitario, total) values ('60000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000001', 'artigo', 'Item', 2, 50, 100) on conflict (id) do update set total = excluded.total;
select t.recusa('não aceita sem assinatura', $$update orcamentos set estado = 'aceite' where id = '40000000-0000-0000-0000-000000000001'$$, 'depois de assinado');
select t.recusa('não cria já aceite', $$insert into orcamentos (visita_id, estado) values ('20000000-0000-0000-0000-000000000001', 'aceite')$$, 'depois de assinado');
insert into documentos (id, tipo, cliente_id, visita_id, orcamento_id, estado, sha256, storage_path) values ('50000000-0000-0000-0000-000000000001', 'orcamento', '10000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000001', 'gerado', 'AAA', 'visitas/20000000-0000-0000-0000-000000000001/d.pdf') on conflict (id) do update set estado = excluded.estado;
insert into storage.objects (bucket_id, name) values ('documentos', 'visitas/20000000-0000-0000-0000-000000000001/d.pdf'), ('documentos', 'visitas/20000000-0000-0000-0000-000000000001/rascunho.pdf');
select t.recusa('assinatura com outro hash', $$insert into assinaturas (documento_id, nome_signatario, assinado_em, sha256_pdf) values ('50000000-0000-0000-0000-000000000001', 'Ana', now(), 'BBB')$$, 'não corresponde');
insert into assinaturas (documento_id, nome_signatario, assinado_em, sha256_pdf) values ('50000000-0000-0000-0000-000000000001', 'Ana', now(), 'AAA');
select t.recusa('assinado: total não muda', $$update orcamentos set total = 1 where id = '40000000-0000-0000-0000-000000000001'$$, 'já foi assinado');
select t.recusa('assinado: linhas não mudam', $$update orcamento_linhas set total = 1 where id = '60000000-0000-0000-0000-000000000001'$$, 'orçamento assinado');
select t.recusa('assinado: não se acrescentam linhas', $$insert into orcamento_linhas (orcamento_id, tipo, descricao) values ('40000000-0000-0000-0000-000000000001', 'artigo', 'x')$$, 'orçamento assinado');
select t.recusa('assinado: não se apagam linhas', $$delete from orcamento_linhas where id = '60000000-0000-0000-0000-000000000001'$$, 'orçamento assinado');
select t.recusa('assinado: documento não muda', $$update documentos set sha256 = 'BBB' where id = '50000000-0000-0000-0000-000000000001'$$, 'assinado não pode');
select t.recusa('técnico não anula documento assinado', $$update documentos set estado = 'anulado' where id = '50000000-0000-0000-0000-000000000001'$$, 'Só o gestor');
update documentos set estado = 'enviado', enviado_para = 'ana@x', enviado_em = now() where id = '50000000-0000-0000-0000-000000000001';
select t.igual('assinado: regista o envio', (select estado::text from documentos where id = '50000000-0000-0000-0000-000000000001'), 'enviado');
insert into orcamentos (id, visita_id, estado, subtotal, iva_valor, total) values ('40000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001', 'aceite', 100, 23, 123) on conflict (id) do update set estado = excluded.estado, subtotal = excluded.subtotal, iva_valor = excluded.iva_valor, total = excluded.total;
select t.igual('aceita com assinatura e totais certos', (select estado || ' ' || right(numero, 5) from orcamentos where id = '40000000-0000-0000-0000-000000000001'), 'aceite /0001');
insert into orcamentos (id, visita_id, estado, subtotal, iva_valor, total) values ('40000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001', 'aceite', 100, 23, 123) on conflict (id) do update set estado = excluded.estado, subtotal = excluded.subtotal, iva_valor = excluded.iva_valor, total = excluded.total;
insert into orcamento_linhas (id, orcamento_id, tipo, descricao, quantidade, preco_unitario, total) values ('60000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000001', 'artigo', 'Item', 2, 50, 100) on conflict (id) do update set total = excluded.total, descricao = excluded.descricao;
select t.igual('reenvio sem alterações não falha', 'ok', 'ok');

-- Totais que não batem certo com as linhas
insert into orcamento_linhas (orcamento_id, tipo, descricao, quantidade, preco_unitario, total) values ('40000000-0000-0000-0000-000000000002', 'artigo', 'Item', 1, 80, 80);
update orcamentos set subtotal = 80, total = 0.01 where id = '40000000-0000-0000-0000-000000000002';
insert into documentos (id, tipo, cliente_id, visita_id, orcamento_id, sha256) values ('50000000-0000-0000-0000-000000000002', 'orcamento', '10000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000002', 'CCC');
insert into assinaturas (documento_id, nome_signatario, assinado_em, sha256_pdf) values ('50000000-0000-0000-0000-000000000002', 'Ana', now(), 'CCC');
select t.recusa('não aceita com totais errados', $$update orcamentos set estado = 'aceite' where id = '40000000-0000-0000-0000-000000000002'$$, 'não correspondem');

-- Outro técnico
select t.sou('c');
insert into clientes (id, nome, criado_por) values ('10000000-0000-0000-0000-000000000003', 'De C', auth.uid()) on conflict (id) do update set nome = excluded.nome;
select t.igual('técnicos isolados', (select (select count(*) from clientes) || ' ' || (select count(*) from visitas) || ' ' || (select count(*) from orcamentos) || ' ' || (select count(*) from documentos)), '1 0 0 0');
select t.recusa('não liga documento a orçamento alheio', $$insert into documentos (tipo, cliente_id, orcamento_id) values ('orcamento', '10000000-0000-0000-0000-000000000003', '40000000-0000-0000-0000-000000000001')$$, 'row-level security');
select t.igual('técnico não vê custos nem margens', (select (select count(*) from orcamento_linhas_custos) || ' ' || (select count(*) from v_orcamentos_margem)), '0 0');

-- Gestor
select t.sou('a');
select t.recusa('gestor também não altera aceite', $$update orcamentos set total = 1 where id = '40000000-0000-0000-0000-000000000001'$$, 'já foi assinado');
select t.igual('gestor vê margens', (select count(*)::text from v_orcamentos_margem), '2');
select t.igual('gestor só apaga ficheiros não assinados', t.linhas($$delete from storage.objects where bucket_id = 'documentos'$$), '1');
insert into documentos (id, tipo, cliente_id) values ('50000000-0000-0000-0000-000000000003', 'rgpd', '10000000-0000-0000-0000-000000000009') on conflict (id) do update set estado = excluded.estado;
select t.igual('gestor cria documento por upsert', (select count(*)::text from documentos where tipo = 'rgpd'), '1');
