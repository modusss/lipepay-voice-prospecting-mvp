export type CallHistoryRecord = {
  callSid: string;
  leadId: string;
  firstName?: string;
  destination: string;
  status: string;
  createdAt: number;
  updatedAt: number;
  durationSeconds?: number;
};

export class CallHistoryStore {
  readonly #items = new Map<string, CallHistoryRecord>();
  readonly #limit: number;

  constructor(limit = 20) {
    this.#limit = limit;
  }

  add(
    input: Omit<CallHistoryRecord, "destination" | "updatedAt"> & {
      to: string;
    },
  ): void {
    this.#items.set(input.callSid, {
      callSid: input.callSid,
      leadId: input.leadId,
      ...(input.firstName === undefined
        ? {}
        : { firstName: input.firstName }),
      destination: maskPhoneNumber(input.to),
      status: input.status,
      createdAt: input.createdAt,
      updatedAt: input.createdAt,
      ...(input.durationSeconds === undefined
        ? {}
        : { durationSeconds: input.durationSeconds }),
    });
    this.#trim();
  }

  updateStatus(
    callSid: string,
    status: string,
    durationSeconds?: number,
  ): void {
    const current = this.#items.get(callSid);
    if (current === undefined) {
      return;
    }

    this.#items.set(callSid, {
      ...current,
      status,
      updatedAt: Date.now(),
      ...(durationSeconds === undefined ? {} : { durationSeconds }),
    });
  }

  list(): CallHistoryRecord[] {
    return [...this.#items.values()].sort(
      (left, right) => right.createdAt - left.createdAt,
    );
  }

  #trim(): void {
    const overflow = this.#items.size - this.#limit;
    if (overflow <= 0) {
      return;
    }

    const oldest = [...this.#items.values()]
      .sort((left, right) => left.createdAt - right.createdAt)
      .slice(0, overflow);

    for (const item of oldest) {
      this.#items.delete(item.callSid);
    }
  }
}

function maskPhoneNumber(value: string): string {
  if (value.length <= 6) {
    return "••••";
  }

  return `${value.slice(0, 3)} •••••• ${value.slice(-4)}`;
}
