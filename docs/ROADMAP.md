# Roadmap

Atualizado em 2026-12-26.

## Estado

| Fase | Estado |
|---|---|
| Identidade de marca | ✔ Guia v1.1 |
| 1. Base | ✔ Código · ⚠ ver «Antes da fase 3» |
| 2. Visita | ✔ Código · falta validar no iPad |
| Maquetes da app e do backoffice | ✔ |
| Maquete do website | Feita, à espera de revisão |
| Imagens do website | W01 e W08 prontas, restantes por gerar |
| 3. Orçamento e assinatura | Por começar |
| 4. Gestão | Painel, catálogo e utilizadores já existem; faltam documentos e convites na app |
| 5. Depois | Faturação, encomendas, agenda, estores |

## Antes da fase 3

- [ ] Confirmar no Supabase que as três primeiras migrações foram aplicadas e correr `20261226000000_permissoes_e_numeracao.sql`.
- [x] Corrigir a criação de clientes por técnicos.
- [x] Corrigir a numeração de orçamentos.
- [x] Rever as políticas de orçamentos e documentos.
- [x] Testes de permissões (gestor e técnico): `npm run test:bd`.
- [ ] CI: testes, build e auditoria de dependências.
- [x] Atualizar dependências com avisos de segurança.
- [ ] Cabeçalhos de segurança em `public/_headers` (CSP, `frame-ancestors`, `Referrer-Policy`).
- [ ] Teste completo de uma visita no iPad, incluindo sem rede.

## Fase 3 · Orçamento e assinatura

- [ ] Orçamento a partir das janelas: resumo por divisão, desconto, IVA, total.
- [ ] PDF com a marca, gerado no iPad.
- [ ] Assinatura em modo cliente, com hash SHA-256 e registo de prova.
- [ ] Informação RGPD e consentimentos opcionais.
- [ ] Envio por email (Edge Function + Resend, domínio verificado).
- [ ] Sincronização offline de orçamentos, documentos e assinaturas.

## Ficheiros por trazer para o repositório

- [ ] Símbolo compacto e logótipo em SVG (substituem os provisórios).
- [ ] Ícones e ilustrações SVG já desenhados.
- [ ] Scripts de dados de demonstração e de limpeza, em `supabase/demo/`.
- [ ] Imagens finais do website.
