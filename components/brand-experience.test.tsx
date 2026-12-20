import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";
import { BrandLoadingScreen, BrandMarks, KurdistanFlag } from "./brand-experience";

describe("official SU-IFMS identity assets", () => {
  it("uses the supplied Soran University and Saen artwork", () => {
    const markup = renderToStaticMarkup(<BrandMarks light />);
    expect(markup).toContain("/brand/soran-university.png");
    expect(markup).toContain("/brand/saen.png");
    expect(markup).not.toContain("SAEN</span>");
    expect(markup).not.toContain(">SU</span>");
  });
  it("uses the supplied Kurdistan flag asset at its natural aspect ratio", () => {
    const markup = renderToStaticMarkup(<KurdistanFlag className="h-6 w-9" />);
    expect(markup).toContain("/brand/kurdistan-flag.png");
    expect(markup).toContain('alt="Kurdistan flag"');
  });
  it("shows both official emblems and the flag on the branded loading experience", () => {
    const markup = renderToStaticMarkup(<BrandLoadingScreen />);
    expect(markup).toContain("/brand/soran-university.png");
    expect(markup).toContain("/brand/saen.png");
    expect(markup).toContain("/brand/kurdistan-flag.png");
    expect(markup).toContain("From Human Building towards Nation Building");
  });
});
