import type { LeadContext } from "./domain.js";

export function buildAgentInstructions(
  baseInstructions: string,
  lead?: LeadContext,
): string {
  const instructions = lead?.instructions ?? baseInstructions;
  const personalized =
    lead?.firstName === undefined
      ? ""
      : ` A pessoa que atendeu informou previamente o primeiro nome ${lead.firstName}. Use apenas o primeiro nome e não presuma nenhuma informação clínica.`;

  return `${instructions}${personalized} Nunca invente informações sobre agenda, preços ou tratamentos. Se a pessoa não quiser continuar, agradeça e encerre sem insistir. Antes de encerrar, chame exatamente uma vez a ferramenta record_call_outcome com o resultado factual da conversa. Use needs_review quando não houver segurança para classificar.`;
}

export const openingInstructions =
  "Inicie a conversa agora. Cumprimente de forma natural, identifique-se como assistente virtual com inteligência artificial da LipePay e LPOticas, diga que é uma ligação de teste autorizada e pergunte se a pessoa pode falar por um minuto. Seja breve.";

export function buildOpeningMessage(lead?: LeadContext): string {
  const greeting =
    lead?.firstName === undefined
      ? "Olá."
      : `Olá, ${lead.firstName}.`;

  return (
    `${greeting} Aqui é a assistente virtual com inteligência artificial ` +
    "da LipePay e LPOticas. Esta é uma ligação de teste autorizada. " +
    "Você pode falar por um minuto?"
  );
}
