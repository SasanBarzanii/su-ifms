import { createElement, type ComponentProps } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";
import { JournalAuditHistoryPanel } from "./journal-entry-audit-history";
import { BrandLanguageDocument } from "./brand-experience";
import { accountingText } from "./accounting-ui-language";

type PanelProps = ComponentProps<typeof JournalAuditHistoryPanel>;

const defaultProps: PanelProps = {
  expanded: true,
  loading: false,
  error: "",
  available: true,
  records: [],
  onToggle: () => {},
};

function renderPanel(overrides: Partial<PanelProps> = {}) {
  return renderToStaticMarkup(
    createElement(JournalAuditHistoryPanel, {
      ...defaultProps,
      ...overrides,
    })
  );
}

describe("Journal audit history presentation", () => {
  it("renders only the approved presentation fields", () => {
    const markup = renderPanel({
      records: [
        {
          action: "UPDATE",
          table_name: "journal_entry_lines",
          record_id: "line-1",
          description: "Journal line updated",
          created_at: "2026-12-05T13:00:00Z",
        },
      ],
    });

    expect(markup).toContain("UPDATE");
    expect(markup).toContain("journal_entry_lines");
    expect(markup).toContain("line-1");
    expect(markup).toContain("Journal line updated");
    expect(markup).toContain("2026-12-05T13:00:00Z");
  });

  it("clearly offers more history only when another page is available",()=>{expect(renderPanel({hasMore:true})).toContain("Load more history");expect(renderPanel()).not.toContain("Load more history");});
  it.each(["KU", "AR"] as const)("localizes absent journal audit descriptions in %s", (language) => {
    const markup = renderToStaticMarkup(
      <BrandLanguageDocument initialLanguage={language}>
        <JournalAuditHistoryPanel {...defaultProps} records={[{
          action: "UPDATE", table_name: "journal_entry_lines", record_id: "line-1",
          description: null, created_at: "2026-12-05T13:00:00Z",
        }]} />
      </BrandLanguageDocument>
    );
    expect(markup).toContain(accountingText("No description available.", language));
    expect(markup).not.toContain("No description available.");
  });

  it("renders an empty-history state", () => {
    expect(renderPanel()).toContain(
      "No audit history is available for this journal."
    );
  });

  it("renders a permission-denied state without audit records", () => {
    const markup = renderPanel({
      available: false,
      records: [],
    });

    expect(markup).toContain("You do not have permission to view audit history.");
  });

  it("renders safe loading and error states", () => {
    expect(
      renderPanel({ loading: true }).toLowerCase()
    ).toContain("loading journal audit history");
    expect(
      renderPanel({ error: "Unable to retrieve journal audit history." })
    ).toContain("Unable to retrieve journal audit history.");
  });
});
