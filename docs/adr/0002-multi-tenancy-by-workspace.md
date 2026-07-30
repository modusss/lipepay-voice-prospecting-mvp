# ADR 0002: Multi-tenancy por workspace

- Status: aceito
- Data: 30 de julho de 2026
- Decisores: equipe LPvoz

## Contexto

O LPvoz começa atendendo a operação interna da LipePay, mas precisa se conectar
a outros sistemas e evoluir para atender organizações diferentes. Usuários
podem participar de uma ou mais operações, e nenhum dado operacional deve ser
exposto entre elas.

Criar bancos ou schemas separados neste estágio aumentaria a complexidade de
provisionamento, migração e observabilidade antes de existir necessidade
comprovada.

## Decisão

O tenant do domínio será representado por `Workspace`.

- usuários acessam workspaces por `Membership`;
- o papel de acesso pertence à associação, não ao usuário global;
- dados operacionais carregam `workspace_id`;
- consultas em controllers partem sempre de `Current.workspace`;
- IDs recebidos pela interface não podem remover o escopo do workspace;
- índices e constraints devem incluir o tenant quando necessário;
- tarefas assíncronas futuras receberão `workspace_id` explicitamente.

Os papéis iniciais são:

- `owner`: proprietário e responsável administrativo;
- `admin`: administração do workspace;
- `operator`: execução da operação;
- `analyst`: consulta sem mutação.

## Consequências

### Positivas

- isolamento explícito desde a primeira tabela de negócio;
- um usuário pode participar de vários workspaces;
- operação local simples em um único PostgreSQL;
- caminho preparado para API externa e produto multiempresa.

### Custos e restrições

- toda consulta operacional deve ser revisada quanto ao escopo;
- testes precisam incluir tentativa de acesso cruzado;
- a troca de workspace deverá ser implementada antes de permitir múltiplas
  associações por usuário na interface.

## Critérios de revisão

A estratégia poderá evoluir para bancos separados quando requisitos contratuais,
regulatórios ou de escala justificarem o custo operacional. A mudança deverá
preservar os identificadores e contratos públicos.

