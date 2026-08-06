# LPvoz

Aplicação Rails que funciona como plano de controle da Plataforma de Operações
Conversacionais da LipePay.

O LPvoz administra workspaces, contatos, consentimentos, agentes, operações de
voz, resultados, auditoria e custos. O transporte de áudio em tempo real
continua no Voice Gateway Node.js/TypeScript. WhatsApp e campanhas permanecem
fora do caminho ativo do piloto.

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
- dashboard com funil factual de voz, resultados e custos persistidos;
- tarefas manuais, de ligação, WhatsApp ou integração;
- criação, edição, exclusão, filtros e busca;
- agendamento, prioridade, responsável e prazo;
- transições para iniciar, concluir, cancelar e reabrir;
- agentes com identidade, instruções, conhecimento, roteiro, voz, modelo,
  ferramentas, coleta de dados e classificações;
- publicação de versões imutáveis dos agentes;
- fluxos lineares do MVP com ligação, espera, solicitação de WhatsApp ao sistema
  clínico, handoff humano e encerramento;
- editor de etapas com inclusão, edição, exclusão e reordenação;
- publicação de versões imutáveis dos fluxos;
- contatos com origem, tags, consentimento e supressão;
- operação individual idempotente com tentativas, eventos, resultado e custo;
- integração por tenant com segredo criptografado, HMAC, rotação e callbacks;
- cadência de até duas tentativas, janela de contato, cancelamento e supressão;
- classificação estruturada vinda do agente Realtime e revisão manual;
- timeline operacional, auditoria e reenvio manual de callbacks;
- isolamento de todos os registros operacionais pelo workspace.

## Estado e foco de execução

Este repositório é o destino canônico do produto. Em 2 de agosto de 2026, o
commit adicional da implementação experimental foi incorporado por
fast-forward, reunindo agentes, cadências, contatos e campanhas na mesma linha
de desenvolvimento.

O lado LPVoz da ligação individual, integração e cadência mínima está pronto
para o gate ponta a ponta com o LPÓticas. Campanhas, canvas, CRM, inbox própria
e conexão WhatsApp continuam bloqueados até a decisão do piloto.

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

O caminho recomendado inicia Rails e Voice Gateway, aplica migrações e
pré-compila os assets. Execute a partir desta pasta (`apps/lpvoz`):

```sh
./start.sh
```

A aplicação fica disponível em <http://localhost:3002>. `Ctrl+C` encerra os
dois processos.

Para executar somente o Rails durante desenvolvimento:

```sh
bin/dev
```

Depois, acesse:

- aplicação: <http://localhost:3002>;
- login interno: <http://localhost:3002/login>;
- tarefas: <http://localhost:3002/tarefas>;
- agentes: <http://localhost:3002/agentes>;
- fluxos: <http://localhost:3002/fluxos>;
- contatos: <http://localhost:3002/contatos>;
- ligações: <http://localhost:3002/ligacoes>;
- integrações: <http://localhost:3002/integracoes>;
- healthcheck: <http://localhost:3002/up>.

## Verificações

```sh
bin/rails test
bin/rubocop
bin/brakeman --no-pager
```

## Deploy de produção

O deploy usa Capistrano, releases atômicos e Passenger. Execute a partir desta
pasta com acesso SSH ao usuário `deploy`:

```sh
./dep                    # deploy completo (abreviação)
./dep deploy:check       # verificar pré-requisitos
./dep deploy:rollback    # voltar ao release anterior
```

Comandos operacionais:

```sh
./dep env:edit           # editar /var/www/lpvoz/shared/.env.production
TARGET=gateway ./dep env:edit   # editar .env do Voice Gateway
./dep rails:c            # console Rails em produção
./dep db:migrate         # migrar banco e reiniciar Passenger
./dep db:seed            # carregar seeds (exige LPVOZ_ENABLE_DEMO_SEED=1 em produção)
```

Equivalentes explícitos:

```sh
bundle exec cap production deploy
bundle exec cap production env:edit
bundle exec cap production rails:c
bundle exec cap production db:migrate
bundle exec cap production db:seed
```

`env:edit` abre `nano` por padrão; use `EDITOR=vim` ou outro editor quando
preferir. Antes de editar, a task cria um backup com sufixo `.backup`, preserva
a permissão `600` e restaura o arquivo anterior se a sintaxe ficar inválida.
Ao editar o ambiente do gateway, o serviço Node é reiniciado automaticamente.
Para o ambiente Rails, execute `bundle exec cap production deploy:restart`
depois de salvar.

Para testar uma branch antes de incorporá-la à `main`:

```sh
BRANCH=nome-da-branch ./dep
```

Rollback para o release anterior:

```sh
./dep deploy:rollback
```

### Acesso SSH

Antes de qualquer comando Capistrano, valide a conexão:

```sh
./bin/ssh-check
```

O Capistrano conecta como `deploy@169.58.81.102` com a chave
`~/.ssh/id_ed25519`. Se você entra como `root` com **outra chave**, autorize
o `deploy` assim:

```sh
ROOT_SSH_KEY=~/.ssh/sua_chave_root bin/setup-deploy-ssh
# ou: bin/setup-deploy-ssh root@169.58.81.102 ~/.ssh/id_ed25519.pub
```

Teste antes de rodar o Capistrano:

```sh
ssh deploy@169.58.81.102 "echo OK"
./dep rails:c
```

Variáveis opcionais:

```sh
CAP_SSH_USER=deploy CAP_SSH_KEY=~/.ssh/id_ed25519 ./dep rails:c
CAP_SSH_FORWARD_AGENT=true ./dep
LPVOZ_SKIP_SSH_CHECK=1 ./dep deploy   # pula o pré-check
```

Override local permanente (não vai para o Git):

```sh
cp config/deploy/local.rb.example config/deploy/local.rb
```

## Integração e gateway local

Execute o Rails na porta `3000` e o gateway na porta `3100`. No ambiente do
Rails, configure:

```text
VOICE_GATEWAY_ADAPTER=http
VOICE_GATEWAY_URL=http://127.0.0.1:3100
VOICE_GATEWAY_SHARED_SECRET=<mesmo segredo do gateway>
INTEGRATION_DELIVERY_ADAPTER=http
```

No gateway, use `CONTROL_PLANE_CALLBACK_URL` apontando para
`http://127.0.0.1:3000/internal/v1/voice_events`. O gateway deriva desse
endereço o endpoint de recuperação de contexto. O contrato completo está em
[`contracts/internal-api.openapi.yml`](../../contracts/internal-api.openapi.yml).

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
- [ADR 0004 — Resultado estruturado e cadência linear](../../docs/adr/0004-structured-realtime-outcome-and-linear-cadence.md).
