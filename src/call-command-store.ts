import { createHash } from "node:crypto";

type StoredCommand<T> = {
  fingerprint: string;
  promise: Promise<T>;
  createdAt: number;
};

export class IdempotencyConflictError extends Error {}

export class CallCommandStore {
  readonly #items = new Map<string, StoredCommand<unknown>>();
  readonly #limit: number;

  constructor(limit = 1_000) {
    this.#limit = limit;
  }

  execute<T>(
    key: string,
    input: unknown,
    operation: () => Promise<T>,
  ): Promise<T> {
    const fingerprint = createHash("sha256")
      .update(JSON.stringify(canonicalize(input)))
      .digest("hex");
    const existing = this.#items.get(key);
    if (existing !== undefined) {
      if (existing.fingerprint !== fingerprint) {
        throw new IdempotencyConflictError(
          "A chave de idempotência já foi usada com outro payload.",
        );
      }
      return existing.promise as Promise<T>;
    }

    const promise = operation();
    this.#items.set(key, { fingerprint, promise, createdAt: Date.now() });
    this.#trim();
    return promise;
  }

  #trim(): void {
    const overflow = this.#items.size - this.#limit;
    if (overflow <= 0) return;

    const oldest = [...this.#items.entries()]
      .sort((left, right) => left[1].createdAt - right[1].createdAt)
      .slice(0, overflow);
    for (const [key] of oldest) this.#items.delete(key);
  }
}

function canonicalize(value: unknown): unknown {
  if (Array.isArray(value)) return value.map(canonicalize);
  if (typeof value !== "object" || value === null) return value;

  return Object.fromEntries(
    Object.entries(value)
      .sort(([left], [right]) => left.localeCompare(right))
      .map(([key, item]) => [key, canonicalize(item)]),
  );
}
