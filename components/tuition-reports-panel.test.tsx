import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";
import TuitionReportsPanel from "./tuition-reports-panel";

describe("branded tuition reports", () => {
  it("renders both official emblems and the Kurdistan flag in the report header", () => {
    const html = renderToStaticMarkup(<TuitionReportsPanel language="EN" canView />);
    expect(html).toContain("/brand/soran-university.png");
    expect(html).toContain("/brand/saen.png");
    expect(html).toContain("/brand/kurdistan-flag.png");
    expect(html).toContain("From Human Building towards Nation Building");
  });
});
