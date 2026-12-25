# Registo de decisões

| # | Data | Decisão | Motivo |
|---|---|---|---|
| 1 | 2026-10 | Stack aberta (PWA + Supabase + Cloudflare) em vez de OutSystems | Custo quase nulo no arranque e controlo total |
| 2 | 2026-10 | iPad como dispositivo de campo, PWA instalada pelo Safari | Sem App Store; a versão instalada protege melhor os dados offline |
| 3 | 2026-10 | Dois perfis: gestor e técnico | O técnico vê só o que precisa; custos e margens ficam no backoffice |
| 4 | 2026-10 | Permissões impostas por RLS e custos em tabelas separadas | Esconder no ecrã não protege a API |
| 5 | 2026-10 | Assinatura no iPad, sem código por email ou SMS | Simplicidade na visita; a prova vem do registo (hash, data, técnico, dispositivo) |
| 6 | 2026-10 | Informação RGPD sempre mostrada; assinatura opcional e configurável | Dever de informar cumprido sem obrigar a assinar |
| 7 | 2026-10 | Consentimentos de imagem e marketing separados, desligados por omissão | São opcionais e revogáveis |
| 8 | 2026-10 | Faturação fora da app; mais tarde por API (InvoiceXpress ou Moloni) | Exige software certificado pela AT |
| 9 | 2026-10 | Todas as maquetes aprovadas antes do código | Mudar uma maquete custa menos do que mudar código |
| 10 | 2026-10 | Cloudflare **Workers** em vez de Pages; SPA em `wrangler.jsonc`, sem `_redirects` | O projeto foi criado como Worker; `_redirects` causava um ciclo infinito |
| 11 | 2026-10 | Símbolo oficial em Bronze plano `#B0865A` e símbolo compacto para tamanhos pequenos | Refinamentos de marca aprovados |

## Em aberto

- Valores reais: fatores de franzido, folgas, preços de venda e custos.
- Condições de pagamento (faseamento) e textos legais do orçamento.
- NIF, telefone, IBAN e número MB WAY para os documentos.
- Onde vive o website: neste repositório ou num próprio.
- Plano Supabase antes do uso real.
