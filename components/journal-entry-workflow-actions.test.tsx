import { createElement, type ComponentProps } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { afterEach, describe, expect, it, vi } from "vitest";
import {
  handleJournalActionResponse,
  JournalEntryWorkflowActions,
  loadJournalActionPermissions,
} from "./journal-entry-workflow-actions";

type WorkflowActionProps = ComponentProps<
  typeof JournalEntryWorkflowActions
>;

const defaultProps: WorkflowActionProps = {
  status: "draft",
  canSubmit: false,
  canApprove: false,
  submitting: false,
  posting: false,
  submissionError: "",
  postingError: "",
  onSubmit: () => {},
  onPost: () => {},
};

function renderActions(overrides: Partial<WorkflowActionProps> = {}) {
  return renderToStaticMarkup(
    createElement(JournalEntryWorkflowActions, {
      ...defaultProps,
      ...overrides,
    })
  );
}

afterEach(() => {
  vi.unstubAllGlobals();
  vi.restoreAllMocks();
});

describe("Journal entry workflow action visibility", () => {
  it("shows Submit only for Draft with accounting.create", () => {
    const markup = renderActions({
      status: "draft",
      canSubmit: true,
      canApprove: true,
    });

    expect(markup).toContain("Submit Journal");
    expect(markup).not.toContain("Approve and Post");
  });

  it("shows Approve and Post only for Submitted with accounting.approve", () => {
    const markup = renderActions({
      status: "submitted",
      canSubmit: true,
      canApprove: true,
    });

    expect(markup).toContain("Approve and Post");
    expect(markup).not.toContain("Submit Journal");
  });

  it.each([
    ["draft", false, true],
    ["submitted", true, false],
    ["posted", true, true],
  ] as const)(
    "hides actions when status or permission does not allow them",
    (status, canSubmit, canApprove) => {
      const markup = renderActions({ status, canSubmit, canApprove });

      expect(markup).not.toContain("Submit Journal");
      expect(markup).not.toContain("Approve and Post");
    }
  );

  it("hides journal actions when permission loading fails", async () => {
    vi.spyOn(console, "error").mockImplementation(() => {});
    vi.stubGlobal(
      "fetch",
      vi.fn().mockResolvedValue(new Response(null, { status: 500 }))
    );

    const permissions = await loadJournalActionPermissions();
    const markup = renderActions({
      status: "draft",
      canSubmit: permissions.canSubmit,
      canApprove: permissions.canApprove,
    });

    expect(permissions).toEqual({ canSubmit: false, canApprove: false, canReverse: false });
    expect(markup).not.toContain("Submit Journal");
    expect(markup).not.toContain("Approve and Post");
  });

  it("hides journal actions when the permission response is malformed", async () => {
    vi.spyOn(console, "error").mockImplementation(() => {});
    vi.stubGlobal(
      "fetch",
      vi.fn().mockResolvedValue(
        new Response("{malformed", {
          status: 200,
          headers: { "Content-Type": "application/json" },
        })
      )
    );

    await expect(loadJournalActionPermissions()).resolves.toEqual({
      canSubmit: false,
      canApprove: false,
      canReverse: false,
    });
  });

  it("loads only the two journal-action permissions", async () => {
    vi.stubGlobal(
      "fetch",
      vi.fn().mockResolvedValue(
        new Response(
          JSON.stringify({
            permissions: ["accounting.create", "accounting.approve", "other.view"],
            email: "private@example.test",
          }),
          { status: 200, headers: { "Content-Type": "application/json" } }
        )
      )
    );

    await expect(loadJournalActionPermissions()).resolves.toEqual({
      canSubmit: true,
      canApprove: true,
      canReverse: false,
    });
  });
});

describe("Journal action response handling", () => {
  it.each([
    ["submission", "Unable to submit the journal entry."],
    ["posting", "Unable to post the journal entry."],
  ])("preserves valid JSON server errors for %s", async (_action, fallback) => {
    const response = new Response(
      JSON.stringify({ error: "The journal is no longer eligible." }),
      { status: 409, headers: { "Content-Type": "application/json" } }
    );

    await expect(
      handleJournalActionResponse(response, fallback, () => {})
    ).rejects.toThrow("The journal is no longer eligible.");
  });

  it.each([
    ["submission", "Unable to submit the journal entry."],
    ["posting", "Unable to post the journal entry."],
  ])("uses the action fallback for unexpected %s errors", async (
    _action,
    fallback
  ) => {
    const responses = [
      new Response("<html>server details</html>", {
        status: 500,
        headers: { "Content-Type": "text/html" },
      }),
      new Response(null, { status: 500 }),
      new Response("{malformed", {
        status: 500,
        headers: { "Content-Type": "application/json" },
      }),
      new Response(JSON.stringify({ message: "unexpected server details" }), {
        status: 500,
        headers: { "Content-Type": "application/json" },
      }),
    ];

    for (const response of responses) {
      await expect(
        handleJournalActionResponse(response, fallback, () => {})
      ).rejects.toMatchObject({ message: fallback });
    }
  });

  it.each(["submission", "posting"])(
    "refreshes journal details after successful %s",
    async () => {
      const refreshDetails = vi.fn();

      await handleJournalActionResponse(
        new Response(null, { status: 200 }),
        "Unable to update the journal entry.",
        refreshDetails
      );

      expect(refreshDetails).toHaveBeenCalledTimes(1);
    }
  );
});
