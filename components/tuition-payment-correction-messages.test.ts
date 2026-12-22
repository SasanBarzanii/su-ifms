import { describe, expect, it } from "vitest";
import { correctionMessages } from "./tuition-payment-correction-messages";

describe("Tuition payment correction translations", () => {
  it.each(["KU", "AR"] as const)("covers every English message in %s", (language) => {
    const messages = correctionMessages[language];
    expect(Object.keys(messages).sort()).toEqual(Object.keys(correctionMessages.EN).sort());
    for (const message of Object.values(messages)) {
      expect(message).toMatch(/\p{Script=Arabic}/u);
    }
  });

  it("keeps Sorani and Arabic text out of English messages", () => {
    for (const message of Object.values(correctionMessages.EN)) {
      expect(message).not.toMatch(/\p{Script=Arabic}/u);
    }
  });
});
