import { createHmac, timingSafeEqual } from "node:crypto";

const MAX_SIGNATURE_AGE_MS = 5 * 60 * 1_000;

export function signPayload(
  rawBody: string,
  timestamp: string,
  secret: string,
): string {
  const digest = createHmac("sha256", secret)
    .update(`${timestamp}.${rawBody}`)
    .digest("hex");
  return `sha256=${digest}`;
}

export function verifyPayloadSignature(input: {
  rawBody: string;
  timestamp: string;
  signature: string;
  secret: string;
  now?: number;
}): boolean {
  const signedAt = Date.parse(input.timestamp);
  const now = input.now ?? Date.now();
  if (!Number.isFinite(signedAt) || Math.abs(now - signedAt) > MAX_SIGNATURE_AGE_MS) {
    return false;
  }

  const expected = Buffer.from(
    signPayload(input.rawBody, input.timestamp, input.secret),
  );
  const actual = Buffer.from(input.signature);
  return expected.length === actual.length && timingSafeEqual(expected, actual);
}
