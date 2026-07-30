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
- isolamento das tarefas pelo workspace.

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

## Execução

```sh
bin/dev
```

Depois, acesse:

- aplicação: <http://localhost:3000>;
- login interno: <http://localhost:3000/login>;
- tarefas: <http://localhost:3000/tarefas>;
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

- [Arquitetura e roadmap](../../docs/PRODUCT_ARCHITECTURE_ROADMAP.md);
- [ADR 0001 — Rails e Node](../../docs/adr/0001-rails-control-plane-node-media-plane.md);
- [ADR 0002 — Multi-tenancy por workspace](../../docs/adr/0002-multi-tenancy-by-workspace.md).
