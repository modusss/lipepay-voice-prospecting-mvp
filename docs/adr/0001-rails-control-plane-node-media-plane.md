# ADR 0001: Rails como plano de controle e Node como plano de mídia

- Status: aceito
- Data: 30 de julho de 2026
- Decisores: equipe LPvoz

## Contexto

O MVP de voz existente já estabelece sessões com Twilio, OpenAI Realtime e
ElevenLabs por meio de Node.js e TypeScript. O novo produto precisa acrescentar
identidade, contatos, consentimentos, agentes versionados, campanhas,
agendamentos, WhatsApp, integrações, auditoria, custos e relatórios.

O áudio em tempo real exige conexões persistentes e tratamento especializado de
WebSockets e codecs. Esses requisitos são diferentes das necessidades
transacionais e administrativas do produto.

## Decisão

O LPvoz será dividido logicamente em dois componentes:

1. **LPvoz Platform**, implementado em Ruby on Rails, será o plano de controle e
   a fonte oficial dos dados de negócio.
2. **LPvoz Voice Gateway**, evolução do serviço Node.js/TypeScript atual, será o
   plano de mídia responsável por sessões e transporte de áudio em tempo real.

O Rails iniciará operações no gateway por um contrato interno versionado. O
gateway não acessará diretamente o banco do Rails e receberá um snapshot dos
dados necessários para cada execução.

## Consequências

### Positivas

- preserva o investimento e os testes feitos no gateway atual;
- mantém o caminho de áudio pequeno e especializado;
- concentra regras de negócio e persistência em um monólito modular;
- permite trocar provedores por adaptadores;
- torna eventos, custos e decisões auditáveis.

### Custos e restrições

- existe um contrato distribuído que precisa ser versionado e testado;
- callbacks podem chegar repetidos ou fora de ordem;
- comandos e eventos precisam de autenticação, assinatura e idempotência;
- observabilidade deve correlacionar os dois processos.

## Critérios de revisão

Esta decisão deverá ser revista se o gateway deixar de atender aos requisitos de
latência ou se a separação gerar complexidade operacional maior que o benefício
medido. Preferências de linguagem, isoladamente, não justificam uma revisão.

