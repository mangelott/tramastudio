# Trama Studio · Arquitetura técnica

Descreve o que está no código em dezembro de 2026. O que ainda não existe está marcado como *previsto*.

## 1. Visão geral

```mermaid
flowchart LR
  subgraph iPad["iPad · PWA (Safari, ecrã principal)"]
    UI["React 19<br/>/app e /admin"] --> DX[("Dexie<br/>IndexedDB")]
    DX --> FILA["Fila de pendentes"]
    SW["Service worker<br/>(ficheiros da app)"]
  end
  FILA -->|"upsert"| API["Supabase API"]
  API -->|"alterações por updated_at"| DX
  UI -->|"backoffice, só online"| API
  API --> PG[("Postgres + RLS")]
  API --> ST[("Storage privado<br/>fotos, documentos")]
  API --> AU["Auth"]
  GH["GitHub main"] -->|"Workers Builds"| CF["Cloudflare Workers<br/>ficheiros estáticos"]
  CF --> SW
```

| Camada | Tecnologia |
|---|---|
| App | React 19, TypeScript, Vite 8, Tailwind 4, React Router 8 |
| Offline | vite-plugin-pwa (Workbox), Dexie 4 |
| Backend | Supabase: Postgres, Auth, Storage (UE, Frankfurt) |
| Alojamento | Cloudflare Workers com *static assets* em modo SPA (`wrangler.jsonc`) |
| Testes | Vitest |
| *Previsto (fase 3)* | pdf-lib, signature_pad, Edge Function com Resend |

## 2. Rotas

| Rota | Conteúdo | Acesso |
|---|---|---|
| `/login`, `/definir-palavra-passe` | Entrada, convite e recuperação | público |
| `/app` | Hoje | utilizador ativo |
| `/app/clientes`, `/app/calculadora`, `/app/visitas` | Clientes, calculadora, visitas | utilizador ativo |
| `/app/visitas/:id/obra` → `janelas` → `janelas/:janelaId/confecao` | Fluxo da visita | utilizador ativo |
| `/admin/*` | Painel, catálogo, fornecedores, parâmetros, utilizadores | gestor |

O backoffice carrega em separado (*lazy*) e precisa de rede.

## 3. Modelo de dados

- **Identidade:** `perfis` (1:1 com `auth.users`; papel `gestor` ou `tecnico`).
- **Catálogo (preço de venda):** `tecidos`, `confecoes`, `artigos`, `parametros`.
- **Só gestor:** `fornecedores`, `tecidos_custos`, `confecoes_custos`, `artigos_custos`, `orcamento_linhas_custos`.
- **Trabalho de campo:** `clientes` → `visitas` → `janelas` → `fotos`.
- **Orçamento** (esquema criado, ecrãs previstos na fase 3): `orcamentos` → `orcamento_linhas`; numeração em `contadores`.
- **Prova e RGPD** (idem): `documentos`, `assinaturas`, `consentimentos`.

Os ids são UUID gerados no iPad. `clientes`, `visitas`, `janelas`, `fotos`, `orcamentos` e `documentos` usam apagamento lógico (`deleted_at`). O custo de cada linha de orçamento é copiado por *trigger*, para a margem não mudar com o catálogo.

## 4. Sincronização

1. `gravarOffline` grava o registo e a entrada na fila numa só transação. Edições seguidas do mesmo registo resultam num só envio.
2. `enviarPendentes` envia por ordem, com `upsert` por `id`. Um erro de rede interrompe; um erro de dados ou permissões fica marcado e segue para o próximo.
3. `receber` pede as alterações desde o último `updated_at`, em páginas de 1000. Uma vez por dia recebe tudo, para retirar o que o utilizador deixou de poder ver.
4. Catálogo e parâmetros são substituídos por inteiro.
5. Corre ao arrancar, ao recuperar a rede, ao voltar à app e de minuto a minuto. O Safari não sincroniza em segundo plano.

**Conflitos:** `updated_at` é definido pelo servidor à chegada. Na prática prevalece o **último envio**, não a última edição, e por registo inteiro.

As fotografias são reduzidas a 1600 px (JPEG) e enviadas antes do respetivo registo.

## 5. Segurança

- RLS ativo em todas as tabelas. As regras usam funções `security definer` com `search_path` vazio.
- O técnico acede aos clientes que criou ou visita e às visitas que lhe estão atribuídas.
- Contas novas entram como técnico inativo; o gestor ativa-as. Só o primeiro utilizador entra ativo, como gestor.
- `assinaturas` e `consentimentos` só aceitam inserções: a sincronização deve enviá-las com `ignoreDuplicates`.
- Orçamento e documento ficam fechados após a assinatura. Ordem de envio obrigatória: orçamento → linhas → documento → assinatura → orçamento `aceite`.
- O número do orçamento é atribuído só pela base de dados. Reenviar um registo não gasta números.
- *Buckets* privados; os ficheiros abrem com links temporários (1 hora).
- Só a chave `anon` vai para o cliente. Registos públicos têm de estar desligados no Supabase.
- Terminar sessão apaga a base local e avisa se houver alterações por enviar.
- Assinatura eletrónica simples, com registo de prova (especificação, secção 5).

## 6. Ambientes e deploy

- **Produção:** push para `main` → Workers Builds → `tramastudio.mangelott.workers.dev`. Domínio previsto: `app.tramastudio.pt`.
- **Base de dados:** migrações aplicadas à mão, por ordem, no SQL Editor.
- Testes de permissões: `npm run test:bd`, num Postgres local. Não há ambiente de testes nem CI (ver roadmap).

## 7. Limites conhecidos

- O Safari não suporta Web Bluetooth: as medidas do laser são escritas no teclado do ecrã.
- O plano gratuito do Supabase suspende projetos sem atividade durante cerca de uma semana. Tem de ser resolvido antes do uso real.
- A faturação certificada pela AT fica fora da app.
