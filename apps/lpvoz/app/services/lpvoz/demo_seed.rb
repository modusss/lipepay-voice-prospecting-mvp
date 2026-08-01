module Lpvoz
  class DemoSeed
    WORKSPACE_ATTRIBUTES = {
      name: "LPvoz Demonstração",
      slug: "lpvoz-demo",
      active: true
    }.freeze

    USER_DEFINITIONS = {
      owner: {
        name: "Marina Costa",
        email_address: "dono@demo.lpvoz.test",
        role: :owner
      },
      admin: {
        name: "Rafael Lima",
        email_address: "admin@demo.lpvoz.test",
        role: :admin
      },
      operator: {
        name: "Camila Souza",
        email_address: "operador@demo.lpvoz.test",
        role: :operator
      },
      analyst: {
        name: "Bruno Rocha",
        email_address: "analista@demo.lpvoz.test",
        role: :analyst
      }
    }.freeze

    def self.run!(password:, now: Time.current)
      new(password:, now:).run!
    end

    def self.run_for_workspace!(workspace:, user:, now: Time.current)
      new(password: nil, now:).run_for_workspace!(workspace:, user:)
    end

    def initialize(password:, now:)
      @password = password.to_s
      @now = now
    end

    def run!
      raise ArgumentError, "A senha do seed precisa ter pelo menos 12 caracteres." if @password.length < 12

      ActiveRecord::Base.transaction do
        workspace = upsert_workspace
        users = upsert_users(workspace)
        agents = upsert_agents(workspace, users)
        cadences = upsert_cadences(workspace, users, agents)
        contacts = upsert_contacts(workspace, users)
        campaigns = upsert_campaigns(workspace, users, agents, cadences, contacts)
        tasks = upsert_tasks(workspace, users)

        { workspace:, users:, agents:, cadences:, contacts:, campaigns:, tasks: }
      end
    end

    def run_for_workspace!(workspace:, user:)
      users = { owner: user, admin: user, operator: user, analyst: user }

      ActiveRecord::Base.transaction do
        agents = upsert_agents(workspace, users)
        cadences = upsert_cadences(workspace, users, agents)
        contacts = upsert_contacts(workspace, users)
        campaigns = upsert_campaigns(workspace, users, agents, cadences, contacts)

        { workspace:, users:, agents:, cadences:, contacts:, campaigns: }
      end
    end

    private
      def upsert_workspace
        Workspace.find_or_initialize_by(slug: WORKSPACE_ATTRIBUTES.fetch(:slug)).tap do |workspace|
          workspace.update!(WORKSPACE_ATTRIBUTES)
        end
      end

      def upsert_users(workspace)
        USER_DEFINITIONS.to_h do |key, definition|
          user = User.find_or_initialize_by(email_address: definition.fetch(:email_address))
          user.update!(
            name: definition.fetch(:name),
            password: @password,
            password_confirmation: @password,
            active: true
          )

          membership = Membership.find_or_initialize_by(user:, workspace:)
          membership.update!(role: definition.fetch(:role))

          [ key, user ]
        end
      end

      def upsert_tasks(workspace, users)
        task_definitions(users).map do |definition|
          attributes = definition.dup
          seed_key = attributes.delete(:seed_key)
          seeded_created_at = attributes.delete(:created_at)

          task = workspace.operation_tasks
            .where("metadata ->> 'seed_key' = ?", seed_key)
            .first_or_initialize

          task.assign_attributes(attributes)
          task.metadata = task.metadata.merge(
            "demo_seed" => true,
            "seed_key" => seed_key
          )
          task.created_at ||= seeded_created_at
          task.save!
          task
        end
      end

      def upsert_agents(workspace, users)
        agent_definitions.to_h do |key, definition|
          attributes = definition.dup
          should_publish = attributes.delete(:published)
          agent = workspace.agents.find_or_initialize_by(slug: attributes.fetch(:slug))
          agent.assign_attributes(attributes.merge(created_by: users.fetch(:owner)))
          agent.save!

          if should_publish
            agent.publish!(user: users.fetch(:owner)) if agent.agent_versions.empty?
            latest_version = agent.agent_versions.order(:version_number).last
            agent.update_columns(
              status: "published",
              published_version_number: latest_version.version_number,
              published_at: latest_version.published_at
            )
          end

          [ key, agent ]
        end
      end

      def upsert_cadences(workspace, users, agents)
        cadence_definitions.to_h do |key, definition|
          attributes = definition.dup
          steps = attributes.delete(:steps)
          should_publish = attributes.delete(:published)
          agent_key = attributes.delete(:agent_key)

          cadence = workspace.cadences.find_or_initialize_by(slug: attributes.fetch(:slug))
          cadence.assign_attributes(
            attributes.merge(
              created_by: users.fetch(:owner),
              agent: agents.fetch(agent_key)
            )
          )
          cadence.save!
          create_seed_steps(cadence, steps) if cadence.cadence_steps.empty?

          if should_publish
            cadence.publish!(user: users.fetch(:owner)) if cadence.cadence_versions.empty?
            latest_version = cadence.cadence_versions.order(:version_number).last
            cadence.update_columns(
              status: "published",
              published_version_number: latest_version.version_number,
              published_at: latest_version.published_at
            )
          end

          [ key, cadence ]
        end
      end

      def create_seed_steps(cadence, definitions)
        definitions.each_with_index do |definition, index|
          attributes = definition.dup
          seed_key = attributes.delete(:seed_key)
          configuration = attributes.delete(:configuration).merge(
            "demo_seed" => true,
            "seed_key" => seed_key
          )

          cadence.cadence_steps.create!(
            attributes.merge(
              position: index + 1,
              configuration:
            )
          )
        end
      end

      def upsert_contacts(workspace, users)
        contact_definitions.to_h do |key, definition|
          attributes = definition.dup
          seed_key = attributes.delete(:seed_key)
          contact = workspace.contacts.where("metadata ->> 'seed_key' = ?", seed_key).first_or_initialize
          contact.assign_attributes(attributes.merge(created_by: users.fetch(:owner)))
          contact.metadata = contact.metadata.merge("sample_seed" => true, "seed_key" => seed_key)
          contact.save!
          [ key, contact ]
        end
      end

      def upsert_campaigns(workspace, users, agents, cadences, contacts)
        campaign_definitions.to_h do |key, definition|
          attributes = definition.dup
          contact_states = attributes.delete(:contacts)
          agent_key = attributes.delete(:agent_key)
          cadence_key = attributes.delete(:cadence_key)
          desired_status = attributes.delete(:status).to_s

          campaign = workspace.campaigns.find_or_initialize_by(slug: attributes.fetch(:slug))
          campaign.assign_attributes(
            attributes.merge(
              status: :draft,
              created_by: users.fetch(:owner),
              agent: agents.fetch(agent_key),
              cadence: cadences.fetch(cadence_key)
            )
          )
          campaign.save!
          sync_campaign_contacts(campaign, contacts, contact_states)
          campaign.update!(status: desired_status)
          [ key, campaign ]
        end
      end

      def sync_campaign_contacts(campaign, contacts, definitions)
        desired_contact_ids = definitions.map { |definition| contacts.fetch(definition.fetch(:contact_key)).id }
        campaign.campaign_contacts.where.not(contact_id: desired_contact_ids).destroy_all

        definitions.each do |definition|
          attributes = definition.dup
          contact = contacts.fetch(attributes.delete(:contact_key))
          entry = campaign.campaign_contacts.find_or_initialize_by(contact:)
          entry.update!(attributes.merge(workspace: campaign.workspace))
        end
      end

      def agent_definitions
        {
          qualification: {
            name: "Laura · Qualificação LPÓticas",
            slug: "laura-qualificacao-lpoticas",
            description: "Agente de voz para qualificar interesse e organizar o retorno de um especialista.",
            channel_mode: :outbound,
            language: "pt-BR",
            provider: :openai,
            llm_model: "gpt-realtime",
            voice_name: "marin",
            instructions: <<~TEXT.strip,
              Você é Laura, assistente virtual da LPÓticas. Fale em português do Brasil,
              seja breve, cordial e transparente. Identifique-se como inteligência
              artificial, informe que a ligação é autorizada e permita que a pessoa
              encerre a conversa a qualquer momento. Não faça diagnóstico e não solicite
              dados clínicos. Seu objetivo é confirmar interesse e o melhor período para
              retorno de um especialista humano.
            TEXT
            initial_message: "Olá, {{primeiro_nome}}. Eu sou Laura, assistente virtual da LPÓticas. Esta é uma ligação autorizada e rápida. Você pode falar por um minuto?",
            script: <<~TEXT.strip,
              1. Identificar-se e confirmar disponibilidade para conversar.
              2. Explicar brevemente o motivo do contato.
              3. Confirmar se existe interesse em receber atendimento humano.
              4. Coletar somente o melhor período para retorno.
              5. Repetir o combinado e encerrar cordialmente.
            TEXT
            knowledge_base: <<~TEXT.strip,
              A LPÓticas atende clientes que desejam conhecer opções de lentes e armações.
              A assistente não informa diagnóstico, prescrição ou disponibilidade final.
              Um especialista humano confirma produtos, valores, horários e condições.
            TEXT
            tools: %w[consultar_horarios solicitar_atendimento_humano registrar_opt_out],
            collection_fields: %w[interesse_confirmado melhor_periodo_retorno observacoes],
            outcome_definitions: %w[interessado contato_futuro nao_atendeu pessoa_errada opt_out],
            settings: {
              "temperature" => "0.4",
              "max_response_tokens" => "220",
              "speaking_speed" => "1.0"
            },
            published: true
          },
          scheduling: {
            name: "Clara · Agendamento",
            slug: "clara-agendamento",
            description: "Rascunho de agente para confirmar janelas de agendamento e transferir para atendimento humano.",
            channel_mode: :multichannel,
            language: "pt-BR",
            provider: :elevenlabs,
            llm_model: "gemini-2.5-flash",
            voice_name: "voz-brasileira-feminina",
            instructions: "Confirme o interesse e o período preferido sem prometer um horário ainda indisponível.",
            initial_message: "Olá, {{primeiro_nome}}. Posso ajudar a organizar o melhor período para seu atendimento?",
            script: "Confirmar interesse, período, canal de retorno e encaminhar para confirmação humana.",
            knowledge_base: "A confirmação final do agendamento sempre é realizada por uma pessoa da equipe.",
            tools: %w[consultar_horarios solicitar_atendimento_humano],
            collection_fields: %w[periodo_preferido canal_preferido],
            outcome_definitions: %w[periodo_coletado contato_futuro sem_interesse],
            settings: {
              "stability" => "0.45",
              "similarity" => "0.8",
              "speaking_speed" => "1.0"
            },
            published: false
          }
        }
      end

      def cadence_definitions
        {
          qualification: {
            name: "Qualificação e acompanhamento",
            slug: "qualificacao-acompanhamento",
            description: "Liga para o contato autorizado e usa WhatsApp como acompanhamento quando não houver atendimento.",
            trigger_type: :contact_added,
            agent_key: :qualification,
            published: true,
            steps: [
              {
                seed_key: "first-call",
                name: "Primeira tentativa de ligação",
                description: "Usar o agente Laura para confirmar interesse.",
                step_type: :phone_call,
                configuration: { "outcome" => "qualificado" }
              },
              {
                seed_key: "no-answer-condition",
                name: "Verificar se não atendeu",
                description: "Prosseguir somente quando a tentativa não gerar conversa.",
                step_type: :condition,
                configuration: {
                  "condition_field" => "resultado",
                  "condition_operator" => "igual_a",
                  "condition_value" => "nao_atendeu"
                }
              },
              {
                seed_key: "wait-two-hours",
                name: "Aguardar duas horas",
                step_type: :wait,
                configuration: { "wait_amount" => "2", "wait_unit" => "horas" }
              },
              {
                seed_key: "whatsapp-follow-up",
                name: "Enviar WhatsApp autorizado",
                description: "Enviar a mensagem aprovada com identificação e opt-out.",
                step_type: :whatsapp_message,
                configuration: { "message_template" => "acompanhamento_lpoticas_v1" }
              },
              {
                seed_key: "finish-flow",
                name: "Encerrar cadência",
                step_type: :end_flow,
                configuration: {}
              }
            ]
          },
          human_review: {
            name: "Revisão e retorno humano",
            slug: "revisao-retorno-humano",
            description: "Organiza a revisão manual de resultados classificados pela IA.",
            trigger_type: :api,
            agent_key: :scheduling,
            published: false,
            steps: [
              {
                seed_key: "manual-review",
                name: "Revisar classificação",
                step_type: :manual_task,
                configuration: { "task_instructions" => "Validar resumo, classificação e consentimento antes do retorno." }
              },
              {
                seed_key: "notify-crm",
                name: "Notificar sistema próprio",
                step_type: :webhook,
                configuration: { "webhook_url" => "https://example.test/webhooks/lpvoz" }
              },
              {
                seed_key: "finish-review",
                name: "Finalizar revisão",
                step_type: :end_flow,
                configuration: {}
              }
            ]
          }
        }
      end

      def contact_definitions
        {
          ana: {
            seed_key: "contact-ana",
            name: "Ana Ribeiro",
            phone_e164: "+5571900000101",
            email: "ana.ribeiro@example.test",
            status: :active,
            consent_status: :granted,
            source: "Formulário LPÓticas",
            tags: %w[salvador multifocal],
            consented_at: @now - 12.days,
            last_contacted_at: @now - 2.days,
            notes: "Prefere contato no período da manhã. Dados inteiramente fictícios."
          },
          bruno: {
            seed_key: "contact-bruno",
            name: "Bruno Almeida",
            phone_e164: "+5571900000102",
            email: "bruno.almeida@example.test",
            status: :active,
            consent_status: :granted,
            source: "Indicação autorizada",
            tags: %w[salvador retorno],
            consented_at: @now - 10.days,
            last_contacted_at: @now - 1.day
          },
          carla: {
            seed_key: "contact-carla",
            name: "Carla Mendes",
            phone_e164: "+5571900000103",
            email: "carla.mendes@example.test",
            status: :active,
            consent_status: :granted,
            source: "CRM LipePay",
            tags: %w[lauro-de-freitas whatsapp],
            consented_at: @now - 8.days,
            last_contacted_at: @now - 3.hours
          },
          diego: {
            seed_key: "contact-diego",
            name: "Diego Santos",
            phone_e164: "+5571900000104",
            email: "diego.santos@example.test",
            status: :active,
            consent_status: :granted,
            source: "Landing page",
            tags: %w[camacari primeira-compra],
            consented_at: @now - 7.days
          },
          elisa: {
            seed_key: "contact-elisa",
            name: "Elisa Nascimento",
            phone_e164: "+5571900000105",
            email: "elisa.nascimento@example.test",
            status: :active,
            consent_status: :granted,
            source: "Evento autorizado",
            tags: %w[salvador lentes],
            consented_at: @now - 6.days,
            last_contacted_at: @now - 5.hours
          },
          fabio: {
            seed_key: "contact-fabio",
            name: "Fábio Oliveira",
            phone_e164: "+5571900000106",
            email: "fabio.oliveira@example.test",
            status: :active,
            consent_status: :granted,
            source: "CRM LipePay",
            tags: %w[feira-de-santana retorno],
            consented_at: @now - 5.days
          },
          gabriela: {
            seed_key: "contact-gabriela",
            name: "Gabriela Lima",
            phone_e164: "+5571900000107",
            email: "gabriela.lima@example.test",
            status: :active,
            consent_status: :pending,
            source: "Importação CSV",
            tags: %w[validar-consentimento]
          },
          henrique: {
            seed_key: "contact-henrique",
            name: "Henrique Costa",
            phone_e164: "+5571900000108",
            email: "henrique.costa@example.test",
            status: :active,
            consent_status: :pending,
            source: "Importação CSV",
            tags: %w[validar-consentimento]
          },
          isabela: {
            seed_key: "contact-isabela",
            name: "Isabela Rocha",
            phone_e164: "+5571900000109",
            email: "isabela.rocha@example.test",
            status: :active,
            consent_status: :granted,
            source: "Formulário LPÓticas",
            tags: %w[salvador agendamento],
            consented_at: @now - 4.days
          },
          joao: {
            seed_key: "contact-joao",
            name: "João Ferreira",
            phone_e164: "+5571900000110",
            email: "joao.ferreira@example.test",
            status: :active,
            consent_status: :granted,
            source: "Indicação autorizada",
            tags: %w[retorno tarde],
            consented_at: @now - 3.days
          },
          karina: {
            seed_key: "contact-karina",
            name: "Karina Souza",
            phone_e164: "+5571900000111",
            email: "karina.souza@example.test",
            status: :suppressed,
            consent_status: :revoked,
            source: "CRM LipePay",
            tags: %w[opt-out],
            consented_at: @now - 20.days,
            last_contacted_at: @now - 1.day,
            notes: "Solicitou opt-out em todos os canais. Registro fictício."
          },
          lucas: {
            seed_key: "contact-lucas",
            name: "Lucas Barbosa",
            phone_e164: "+5571900000112",
            email: "lucas.barbosa@example.test",
            status: :active,
            consent_status: :granted,
            source: "Landing page",
            tags: %w[salvador prospect],
            consented_at: @now - 2.days
          }
        }
      end

      def campaign_definitions
        {
          pilot: {
            name: "Piloto LPÓticas Salvador",
            slug: "piloto-lpoticas-salvador",
            description: "Campanha fictícia para validar qualificação por voz e acompanhamento autorizado por WhatsApp.",
            status: :active,
            channel_mode: :multichannel,
            timezone: "America/Bahia",
            starts_at: @now - 2.days,
            ends_at: @now + 5.days,
            settings: { "daily_start" => "09:00", "daily_end" => "18:00", "max_attempts" => 2 },
            agent_key: :qualification,
            cadence_key: :qualification,
            contacts: [
              { contact_key: :ana, status: :completed, attempts_count: 1, outcome: "interessado", last_attempt_at: @now - 2.days },
              { contact_key: :bruno, status: :completed, attempts_count: 2, outcome: "contato_futuro", last_attempt_at: @now - 1.day },
              { contact_key: :carla, status: :in_progress, attempts_count: 1, last_attempt_at: @now - 3.hours },
              { contact_key: :diego, status: :eligible, attempts_count: 0, next_attempt_at: @now + 1.hour },
              { contact_key: :elisa, status: :failed, attempts_count: 1, outcome: "nao_atendeu", last_attempt_at: @now - 5.hours, next_attempt_at: @now + 1.day },
              { contact_key: :fabio, status: :pending, attempts_count: 0, next_attempt_at: @now + 2.hours }
            ]
          },
          callbacks: {
            name: "Retornos autorizados de agosto",
            slug: "retornos-autorizados-agosto",
            description: "Fila programada de pessoas que solicitaram novo contato em outro período.",
            status: :scheduled,
            channel_mode: :voice,
            timezone: "America/Bahia",
            starts_at: @now + 1.day,
            ends_at: @now + 10.days,
            settings: { "daily_start" => "09:00", "daily_end" => "17:00", "max_attempts" => 1 },
            agent_key: :qualification,
            cadence_key: :qualification,
            contacts: [
              { contact_key: :isabela, status: :eligible, attempts_count: 0, next_attempt_at: @now + 1.day + 2.hours },
              { contact_key: :joao, status: :eligible, attempts_count: 0, next_attempt_at: @now + 1.day + 4.hours },
              { contact_key: :lucas, status: :pending, attempts_count: 0 }
            ]
          },
          consent_review: {
            name: "Revisão de consentimentos importados",
            slug: "revisao-consentimentos-importados",
            description: "Campanha em rascunho; os contatos não podem ser acionados antes da validação de consentimento.",
            status: :draft,
            channel_mode: :multichannel,
            timezone: "America/Bahia",
            starts_at: @now + 3.days,
            ends_at: @now + 12.days,
            settings: { "requires_manual_review" => true },
            agent_key: :scheduling,
            cadence_key: :human_review,
            contacts: [
              { contact_key: :gabriela, status: :skipped, attempts_count: 0, outcome: "consentimento_pendente" },
              { contact_key: :henrique, status: :skipped, attempts_count: 0, outcome: "consentimento_pendente" }
            ]
          }
        }
      end

      def task_definitions(users)
        [
          {
            seed_key: "review-campaign-consent",
            title: "Revisar consentimentos da campanha LPÓticas",
            description: "Conferir origem, finalidade e validade dos consentimentos antes de liberar o primeiro lote de chamadas.",
            task_type: :manual,
            status: :pending,
            priority: :urgent,
            created_by: users.fetch(:owner),
            assignee: users.fetch(:admin),
            due_at: @now + 3.hours,
            created_at: @now - 35.minutes,
            metadata: {
              "campaign" => "Piloto LPÓticas Salvador",
              "contact_count" => 25,
              "legal_basis" => "consentimento"
            }
          },
          {
            seed_key: "morning-callback",
            title: "Ligar para contato que pediu retorno pela manhã",
            description: "Executar retorno autorizado, confirmar interesse e registrar o melhor período para atendimento humano.",
            task_type: :phone_call,
            status: :scheduled,
            priority: :high,
            created_by: users.fetch(:owner),
            assignee: users.fetch(:operator),
            scheduled_at: @now + 35.minutes,
            due_at: @now + 1.hour,
            created_at: @now - 1.hour,
            metadata: {
              "campaign" => "Retornos autorizados",
              "contact_name" => "Contato de demonstração 01",
              "contact_phone" => "+55 71 90000-0001",
              "attempt" => 1
            }
          },
          {
            seed_key: "whatsapp-confirmation",
            title: "Enviar confirmação autorizada por WhatsApp",
            description: "Enviar a mensagem aprovada com identificação da operação e opção clara de não receber novos contatos.",
            task_type: :whatsapp_message,
            status: :scheduled,
            priority: :normal,
            created_by: users.fetch(:admin),
            assignee: users.fetch(:operator),
            scheduled_at: @now + 1.hour + 25.minutes,
            due_at: @now + 2.hours,
            created_at: @now - 2.hours,
            metadata: {
              "template" => "confirmacao_retorno_v1",
              "contact_name" => "Contato de demonstração 02",
              "contact_phone" => "+55 71 90000-0002"
            }
          },
          {
            seed_key: "afternoon-callback",
            title: "Retornar contato no período da tarde",
            description: "A pessoa não podia falar e pediu uma nova tentativa no próximo período da tarde.",
            task_type: :phone_call,
            status: :scheduled,
            priority: :high,
            created_by: users.fetch(:operator),
            assignee: users.fetch(:operator),
            scheduled_at: @now + 1.day + 4.hours,
            due_at: @now + 1.day + 5.hours,
            created_at: @now - 5.hours,
            metadata: {
              "campaign" => "Retornos autorizados",
              "contact_name" => "Contato de demonstração 03",
              "contact_phone" => "+55 71 90000-0003",
              "attempt" => 2
            }
          },
          {
            seed_key: "sync-authorized-leads",
            title: "Sincronizar contatos autorizados com o CRM",
            description: "Importar somente os contatos elegíveis e registrar a referência externa para evitar duplicidade.",
            task_type: :integration,
            status: :in_progress,
            priority: :high,
            created_by: users.fetch(:admin),
            assignee: users.fetch(:admin),
            started_at: @now - 18.minutes,
            due_at: @now + 45.minutes,
            created_at: @now - 3.hours,
            metadata: {
              "integration" => "CRM LipePay",
              "batch_reference" => "DEMO-CRM-2026-07",
              "processed" => 18,
              "total" => 25
            }
          },
          {
            seed_key: "qualified-interest",
            title: "Qualificar interesse em lentes multifocais",
            description: "Ligação atendida e concluída. A pessoa demonstrou interesse e autorizou contato de um especialista.",
            task_type: :phone_call,
            status: :completed,
            priority: :high,
            created_by: users.fetch(:owner),
            assignee: users.fetch(:operator),
            started_at: @now - 2.days,
            completed_at: @now - 2.days + 3.minutes,
            created_at: @now - 2.days - 10.minutes,
            metadata: {
              "campaign" => "Piloto LPÓticas Salvador",
              "contact_name" => "Contato de demonstração 04",
              "provider" => "ElevenLabs",
              "duration_seconds" => 182,
              "outcome" => "possivel_interessado"
            }
          },
          {
            seed_key: "send-conversation-summary",
            title: "Enviar resumo autorizado após a conversa",
            description: "Mensagem entregue com o resumo solicitado e o canal de atendimento humano.",
            task_type: :whatsapp_message,
            status: :completed,
            priority: :normal,
            created_by: users.fetch(:operator),
            assignee: users.fetch(:operator),
            started_at: @now - 1.day,
            completed_at: @now - 1.day + 1.minute,
            created_at: @now - 1.day - 15.minutes,
            metadata: {
              "template" => "resumo_conversa_v1",
              "delivery_status" => "delivered",
              "external_reference" => "DEMO-WA-0001"
            }
          },
          {
            seed_key: "audit-call-costs",
            title: "Auditar custos das chamadas concluídas",
            description: "Comparar duração, custo informado pelo provedor e custo consolidado do lote piloto.",
            task_type: :manual,
            status: :completed,
            priority: :low,
            created_by: users.fetch(:admin),
            assignee: users.fetch(:analyst),
            started_at: @now - 3.days,
            completed_at: @now - 3.days + 20.minutes,
            created_at: @now - 3.days - 30.minutes,
            metadata: {
              "campaign" => "Piloto LPÓticas Salvador",
              "calls_reviewed" => 12,
              "currency" => "BRL",
              "total_cost" => "18.75"
            }
          },
          {
            seed_key: "retry-rejected-webhook",
            title: "Reprocessar webhook recusado pelo sistema externo",
            description: "A entrega falhou com resposta 503. Validar idempotência antes de liberar uma nova tentativa.",
            task_type: :integration,
            status: :failed,
            priority: :high,
            created_by: users.fetch(:admin),
            assignee: users.fetch(:admin),
            started_at: @now - 5.hours,
            completed_at: @now - 5.hours + 2.minutes,
            due_at: @now + 30.minutes,
            created_at: @now - 6.hours,
            metadata: {
              "integration" => "Webhook CRM",
              "http_status" => 503,
              "attempt" => 2,
              "idempotency_key" => "demo-result-0001"
            }
          },
          {
            seed_key: "investigate-silent-call",
            title: "Investigar chamada atendida sem áudio",
            description: "Correlacionar os eventos Twilio e do provedor de voz para identificar em qual trecho o áudio foi interrompido.",
            task_type: :phone_call,
            status: :failed,
            priority: :urgent,
            created_by: users.fetch(:operator),
            assignee: users.fetch(:admin),
            started_at: @now - 8.hours,
            completed_at: @now - 8.hours + 1.minute,
            due_at: @now + 2.hours,
            created_at: @now - 9.hours,
            metadata: {
              "provider" => "OpenAI Realtime",
              "call_reference" => "DEMO-CALL-0007",
              "failure_reason" => "media_stream_without_output"
            }
          },
          {
            seed_key: "contact-opt-out",
            title: "Interromper contato após solicitação de opt-out",
            description: "A tarefa foi cancelada porque a pessoa solicitou o bloqueio de voz e WhatsApp.",
            task_type: :phone_call,
            status: :cancelled,
            priority: :urgent,
            created_by: users.fetch(:operator),
            assignee: users.fetch(:operator),
            completed_at: @now - 6.hours,
            created_at: @now - 7.hours,
            metadata: {
              "contact_name" => "Contato de demonstração 05",
              "contact_phone" => "+55 71 90000-0005",
              "outcome" => "opt_out",
              "blocked_channels" => %w[voice whatsapp]
            }
          },
          {
            seed_key: "review-classification",
            title: "Revisar resultado classificado como possível interessado",
            description: "Conferir o resumo da conversa e validar se o contato deve ser encaminhado para atendimento humano.",
            task_type: :manual,
            status: :pending,
            priority: :high,
            created_by: users.fetch(:operator),
            assignee: users.fetch(:analyst),
            due_at: @now + 1.day,
            created_at: @now - 4.hours,
            metadata: {
              "campaign" => "Piloto LPÓticas Salvador",
              "classification" => "possivel_interessado",
              "confidence" => 0.84
            }
          },
          {
            seed_key: "approve-whatsapp-template",
            title: "Aprovar template de acompanhamento no WhatsApp",
            description: "Revisar identificação, finalidade, variáveis e instrução de opt-out antes da publicação.",
            task_type: :whatsapp_message,
            status: :pending,
            priority: :normal,
            created_by: users.fetch(:admin),
            assignee: users.fetch(:admin),
            due_at: @now + 2.days,
            created_at: @now - 1.day,
            metadata: {
              "template" => "acompanhamento_interesse_v1",
              "language" => "pt_BR",
              "approval_status" => "draft"
            }
          },
          {
            seed_key: "publish-result-webhook",
            title: "Publicar webhook de resultado para o sistema próprio",
            description: "Preparar o contrato versionado e a assinatura do evento de conclusão da tarefa.",
            task_type: :integration,
            status: :pending,
            priority: :normal,
            created_by: users.fetch(:owner),
            assignee: users.fetch(:admin),
            due_at: @now + 1.day + 6.hours,
            created_at: @now - 8.hours,
            metadata: {
              "event_type" => "operation_task.completed",
              "contract_version" => "v1",
              "delivery_mode" => "signed_webhook"
            }
          }
        ]
      end
  end
end
