import { z } from "zod";

export const outboundCallSchema = z.object({
  to: z.string().regex(/^\+[1-9]\d{7,14}$/, {
    message: "Use o formato E.164, por exemplo +5571999999999.",
  }),
  leadId: z
    .string()
    .regex(/^[A-Za-z0-9_-]{1,64}$/)
    .optional(),
  firstName: z.string().trim().min(1).max(80).optional(),
});

export type OutboundCallRequest = z.infer<typeof outboundCallSchema>;

export type LeadContext = {
  id: string;
  to: string;
  firstName?: string;
  createdAt: number;
};

export class LeadContextStore {
  readonly #items = new Map<string, LeadContext>();
  readonly #ttlMs: number;

  constructor(ttlMs = 60 * 60 * 1_000) {
    this.#ttlMs = ttlMs;
  }

  set(context: LeadContext): void {
    this.#removeExpired();
    this.#items.set(context.id, context);
  }

  get(id: string): LeadContext | undefined {
    this.#removeExpired();
    return this.#items.get(id);
  }

  #removeExpired(): void {
    const cutoff = Date.now() - this.#ttlMs;

    for (const [id, item] of this.#items.entries()) {
      if (item.createdAt < cutoff) {
        this.#items.delete(id);
      }
    }
  }
}

export function createLeadId(): string {
  return crypto.randomUUID();
}
