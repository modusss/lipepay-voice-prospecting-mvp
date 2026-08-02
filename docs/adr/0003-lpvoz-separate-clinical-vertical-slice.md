# ADR 0003: LPVoz separado com primeiro corte vertical clínico

- **Status:** aceito
- **Data:** 2 de agosto de 2026
- **Decisores:** produto e engenharia LipePay

## Contexto

Existem duas alternativas: colocar toda a operação de voz no LPÓticas ou criar
o LPVoz como produto separado. A primeira reduz o esforço inicial, mas mistura
telefonia, mídia em tempo real e estado operacional em um monólito já amplo e
replicado em diferentes instâncias. A segunda cria uma fronteira reutilizável,
mas pode induzir a construção antecipada de campanhas, CRM, WhatsApp e canvas.

O primeiro problema concreto é melhorar confirmação e recuperação de
comparecimento no `clinic_management`. O LPÓticas já possui pacientes,
agendamentos e canais de WhatsApp; o gateway de voz já prova o transporte de
áudio, mas ainda não possui estado durável de negócio.

## Decisão

O LPVoz permanece uma aplicação separada e será a fonte oficial de agentes,
versões, operações, tentativas, eventos, resultados e custos de voz.

O primeiro caso de uso será entregue como corte vertical integrado ao LPÓticas:

- LPÓticas solicita a operação e mantém os dados clínicos;
- LPVoz orquestra, persiste e classifica a ligação;
- Voice Gateway transporta áudio e emite eventos técnicos;
- LPVoz devolve o resultado ao LPÓticas;
- LPÓticas executa o fallback de WhatsApp existente.

Campanhas, canvas, inbox própria, CRM, billing e novos provedores não fazem
parte do caminho crítico até a validação desse fluxo.

## Consequências

### Positivas

- a integração multiaplicação é validada desde a primeira entrega;
- o LPÓticas não absorve o domínio de telefonia e mídia;
- o MVP reutiliza agenda e WhatsApp já existentes;
- a mesma operação individual poderá sustentar campanhas futuras;
- falha do LPVoz não deve bloquear o atendimento clínico principal.

### Custos e restrições

- contratos, autenticação, idempotência e observabilidade são obrigatórios cedo;
- existe mais um deploy e uma base operacional;
- os dois repositórios LPVoz atuais precisam ser consolidados antes de novas
  features;
- dados enviados ao LPVoz devem ser minimizados e ter retenção definida;
- a UI pode mostrar estruturas congeladas que ainda não representam execução.

## Critérios de revisão

Reavaliar esta decisão se:

- a operação individual não puder ser tornada confiável sem acoplamento direto
  ao banco clínico;
- o custo operacional do serviço separado superar o benefício medido;
- restrições regulatórias exigirem outra fronteira de dados;
- o piloto indicar ausência de benefício clínico suficiente.

## Documentos relacionados

- [`MVP_EXECUTION_ROADMAP.md`](../MVP_EXECUTION_ROADMAP.md)
- [`PRODUCT_ARCHITECTURE_ROADMAP.md`](../PRODUCT_ARCHITECTURE_ROADMAP.md)
- [`0001-rails-control-plane-node-media-plane.md`](0001-rails-control-plane-node-media-plane.md)
- [`0002-multi-tenancy-by-workspace.md`](0002-multi-tenancy-by-workspace.md)
