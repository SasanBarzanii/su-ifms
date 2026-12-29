import { describe, expect, it } from "vitest";
import { hrLeaveBalanceError } from "./hr-leave-balance-errors";
describe("HR leave balance error localization", () => {
  it.each(["KU", "AR"] as const)("renders approved workflow and fallback errors in %s", language => {
    const messages = [
      "Unable to retrieve leave balances.", "You do not have permission to view leave balances or accrual batches.",
      "Enter a valid adjustment decision.", "The adjustment creator cannot approve their own adjustment.",
      "This accrual batch has already been decided.", "Adjustment must match an approved rule that explicitly permits manual adjustments.",
      "An employee leave balance changed after batch creation. Reject this batch and create a fresh batch before approval.",
      "Authentication required.", "Failed to fetch", "arbitrary unexpected server response",
    ];
    const results = messages.map(message => hrLeaveBalanceError(language,message,"action"));
    expect(results).not.toContain("");
    results.forEach(result => { expect(result).toMatch(/\p{Script=Arabic}/u); expect(result).not.toMatch(/[a-zA-Z]/); });
    expect(hrLeaveBalanceError(language,"Failed to fetch","load")).not.toBe(hrLeaveBalanceError(language,"Failed to fetch","action"));
  });
  it("does not expose unexpected technical text in the English fallback", () => {
    const result = hrLeaveBalanceError("EN","arbitrary unexpected server response","load");
    expect(result).toBe("Unable to load leave balances. Try again or contact your administrator.");
  });
});
