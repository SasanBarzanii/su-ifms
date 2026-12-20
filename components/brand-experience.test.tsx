import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";
import { BrandLoadingScreen, BrandMarks, KurdistanFlag } from "./brand-experience";
import { BRAND } from "@/src/lib/brand";

describe("SU-IFMS brand experience", () => {
  it("keeps the system identity and creator attribution centralized", () => {
    expect(BRAND.shortName).toBe("SU-IFMS");
    expect(BRAND.creator).toBe("Sasan Ismat Barzani");
    expect(BRAND.creatorTitle).toBe("Founder & Lead Developer");
    expect(BRAND.creatorEmail).toBe("ss40425153@soran.edu.iq");
    expect(BRAND.version).toBe("0.1.0");
  });
  it("renders an accessible Kurdistan flag", () => {
    const markup = renderToStaticMarkup(<KurdistanFlag />);
    expect(markup).toContain('aria-label="Kurdistan flag"');
    expect(markup).toContain("#ed1c24");
    expect(markup).toContain("#009b48");
  });
  it("keeps both institutional identity positions present", () => {
    const markup = renderToStaticMarkup(<BrandMarks light />);
    expect(markup).toContain(">SU</span>");
    expect(markup).toContain(">SAEN</span>");
    expect(markup).toContain("awaiting approved official artwork");
  });
  it("shows the system name, purpose and motto on loading", () => {
    const markup = renderToStaticMarkup(<BrandLoadingScreen />);
    expect(markup).toContain("Loading SU-IFMS");
    expect(markup).toContain(BRAND.name);
    expect(markup).toContain(BRAND.motto);
    expect(markup).toContain("transparent, efficient and accountable");
  });
});
