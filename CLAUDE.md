# Trama Studio · instruções para o Claude

PWA para iPad (visitas, medições, orçamentos, assinaturas) com backoffice para o gestor. Cortinados à medida, Portugal.

## Ler primeiro
- `docs/ESPECIFICACAO.md`: requisitos funcionais, perfis, regras de cálculo.
- `docs/ARQUITETURA.md`: componentes, dados, sincronização, segurança, deploy.
- `docs/DECISOES.md`: decisões tomadas. Não as reabrir sem o Miguel.
- `docs/ROADMAP.md`: estado e o que vem a seguir.

## Comandos
- `npm run dev` · `npm test` · `npm run test:bd` (permissões, num Postgres local) · `npm run build` (inclui `tsc --noEmit`)
- Antes de cada push: `npm test && npm run build`.

## Regras
- Português europeu em tudo: interface, código (nomes de domínio), commits e documentação.
- Maquetes aprovadas antes de código. Dúvidas esclarecidas antes de implementar.
- **Um push para `main` publica em produção** (Cloudflare Workers Builds). Trabalhar em ramo.
- Migrações: nunca editar uma já aplicada; criar sempre um ficheiro novo em `supabase/migrations/` e atualizar o README. São aplicadas à mão no SQL Editor.
- Testar cada migração num Postgres local com *stubs* de `auth` e `storage`, como gestor **e** como técnico, e com `insert … on conflict do update`, que é o que a app envia. Um `insert` simples não chega. Acrescentar os casos novos a `supabase/testes/permissoes.sql`.
- Permissões impõem-se na base de dados (RLS), nunca só no ecrã. Custos, fornecedores e margens nunca chegam ao técnico.
- Tudo na app de campo funciona offline: gravar via `gravarOffline` (`src/lib/db.ts`), nunca diretamente no Supabase. Uma coluna nova tem de entrar em `COLUNAS` (`src/lib/sync.ts`).
- O cálculo vive em `src/lib/calculo/` como funções puras, com testes. As regras estão na secção 7 da especificação.
- Nunca pôr segredos no repositório, nem a chave `service_role` na app.
- Marca: Bronze `#B0865A`, Tinta `#221F1B`, Linho `#EDE5D8`, Algodão `#FAF7F2`, Areia `#D9C7AF`, Nogueira `#4A3727`. Newsreader nos títulos e valores, Manrope no resto. Não recriar o logótipo com outra fonte.
- Alvos de toque com pelo menos 52 px nos ecrãs da visita.
- No fim de cada fase, atualizar `docs/ROADMAP.md` e, se houve decisões, `docs/DECISOES.md`.
