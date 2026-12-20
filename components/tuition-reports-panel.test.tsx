import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";
import TuitionReportsPanel from "./tuition-reports-panel";

describe("branded tuition reports", () => {
  it("renders both official emblems and the Kurdistan flag in the report header", () => {
    const html = renderToStaticMarkup(<TuitionReportsPanel language="EN" canView />);
    expect(html).toContain("/brand/soran-university.jpg");
    expect(html).toContain("/brand/saen.jpg");
    expect(html).toContain("Kurdistan flag");
    expect(html).toContain("From Human Building towards Nation Building");
  });
});
