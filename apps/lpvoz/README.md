# LPvoz

Aplicação Rails que funciona como plano de controle da Plataforma de Operações
Conversacionais da LipePay.

O LPvoz administrará workspaces, usuários, contatos, consentimentos, agentes,
campanhas, tarefas, WhatsApp, resultados, auditoria e custos. O transporte de
áudio em tempo real continuará no Voice Gateway Node.js/TypeScript.

## Stack

- Ruby 3.3;
- Rails 8;
- PostgreSQL;
- Hotwire, Turbo e Stimulus;
- Tailwind CSS;
- Active Job com Solid Queue;
- Active Storage;
- Minitest.

## Funcionalidades internas atuais

- autenticação por e-mail e senha, sem cadastro público;
- sessões persistidas com cookie assinado e `HttpOnly`;
- limitação de tentativas de login;
- recuperação de senha com invalidação das sessões anteriores;
- workspaces e perfis `owner`, `admin`, `operator` e `analyst`;
- dashboard com métricas reais;
- tarefas manuais, de ligação, WhatsApp ou integração;
- criação, edição, exclusão, filtros e busca;
- agendamento, prioridade, responsável e prazo;
- transições para iniciar, concluir, cancelar e reabrir;
- agentes com identidade, instruções, conhecimento, roteiro, voz, modelo,
  ferramentas, coleta de dados e classificações;
- publicação de versões imutáveis dos agentes;
- fluxos lineares com ligação, WhatsApp, espera, condição, webhook, tarefa
  manual e encerramento;
- editor de etapas com inclusão, edição, exclusão e reordenação;
- publicação de versões imutáveis dos fluxos;
- contatos com origem, tags, consentimento e supressão;
- campanhas com agente, fluxo, janela, canais e contatos inscritos;
- ativação, pausa e conclusão manual das campanhas;
- isolamento de tarefas, agentes, fluxos, contatos e campanhas pelo workspace.

## Estado e foco de execução

Este repositório é o destino canônico do produto, mas a implementação
experimental equivalente possui um commit adicional com estruturas de agentes,
cadências, contatos e campanhas. O primeiro marco é consolidar essa divergência
sem manter duas linhas de desenvolvimento.

Depois da consolidação, o caminho crítico é a ligação individual durável.
Campanhas, canvas, CRM, inbox própria e conexão WhatsApp não devem ser expandidos
antes dos gates do MVP. Estruturas administrativas existentes não comprovam a
execução operacional do recurso.

## Preparação local

O projeto usa a versão definida em `.ruby-version`. O rbenv deve estar
inicializado no shell.

```sh
cd apps/lpvoz
bin/setup --skip-server
```

Se o shell ainda estiver usando o Ruby do macOS:

```sh
eval "$(rbenv init - zsh)"
cd apps/lpvoz
ruby --version
bin/setup --skip-server
```

## Criar o primeiro administrador

Não existe cadastro público. Informe as credenciais somente no processo local:

```sh
LPVOZ_ADMIN_EMAIL="admin@empresa.com.br" \
LPVOZ_ADMIN_PASSWORD="uma-senha-segura-com-12-caracteres" \
LPVOZ_ADMIN_NAME="Nome do administrador" \
LPVOZ_WORKSPACE_NAME="Nome da empresa" \
bin/rails lpvoz:admin:create
```

O comando cria ou atualiza o usuário, o workspace e a associação com papel de
proprietário. A senha não é salva em arquivo nem exibida pelo comando.

## Carregar o cenário de demonstração

Para preencher o dashboard e as páginas operacionais com um exemplo completo e
seguro para desenvolvimento:

```sh
bin/rails db:seed
```

O seed é idempotente: pode ser executado novamente sem duplicar registros. Ele
cria o workspace `LPvoz Demonstração`, quatro usuários com os papéis `owner`,
`admin`, `operator` e `analyst`, dois agentes, dois fluxos lineares, 12 contatos
fictícios, três campanhas e 14 tarefas. Quando o workspace `lipepay` já existe,
o mesmo conjunto de agentes, fluxos, contatos e campanhas também é adicionado
a ele, sem alterar seus usuários ou tarefas.

Para preencher outro workspace existente:

```sh
LPVOZ_SEED_WORKSPACE_SLUG="minha-empresa" bin/rails db:seed
```

Credencial principal de desenvolvimento:

```text
E-mail: dono@demo.lpvoz.test
Senha:  LPvoz-demo-2026!
```

Para definir outra senha para todos os usuários de demonstração:

```sh
LPVOZ_SEED_PASSWORD="uma-senha-segura-com-12-caracteres" bin/rails db:seed
```

O cenário não é carregado em produção por padrão. Caso seja necessário em um
ambiente descartável, habilite-o explicitamente com
`LPVOZ_ENABLE_DEMO_SEED=1` e sempre informe `LPVOZ_SEED_PASSWORD`.

## Execução

```sh
bin/dev
```

Depois, acesse:

- aplicação: <http://localhost:3000>;
- login interno: <http://localhost:3000/login>;
- tarefas: <http://localhost:3000/tarefas>;
- agentes: <http://localhost:3000/agentes>;
- fluxos: <http://localhost:3000/fluxos>;
- campanhas: <http://localhost:3000/campanhas>;
- contatos: <http://localhost:3000/contatos>;
- healthcheck: <http://localhost:3000/up>.

## Verificações

```sh
bin/rails test
bin/rubocop
bin/brakeman --no-pager
```

## Papel arquitetural

O LPvoz é a fonte oficial dos dados de negócio. Ele pode comandar o Voice
Gateway por uma API interna versionada, mas o gateway não acessa diretamente o
banco do Rails.

Consulte também:

- [Roadmap executável do MVP](../../docs/MVP_EXECUTION_ROADMAP.md);
- [Arquitetura e roadmap](../../docs/PRODUCT_ARCHITECTURE_ROADMAP.md);
- [ADR 0001 — Rails e Node](../../docs/adr/0001-rails-control-plane-node-media-plane.md);
- [ADR 0002 — Multi-tenancy por workspace](../../docs/adr/0002-multi-tenancy-by-workspace.md);
- [ADR 0003 — LPVoz separado e corte clínico](../../docs/adr/0003-lpvoz-separate-clinical-vertical-slice.md).
