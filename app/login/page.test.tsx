import { readFileSync } from "node:fs";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";
import { BrandLanguageDocument } from "@/components/brand-experience";
import { BRAND_ASSETS } from "@/src/lib/brand";
import LoginPage from "./page";

describe("campus login branding", () => {
  it.each([["EN", "en", "ltr", "Delizyan campus photo"], ["KU", "ckb", "rtl", "وێنەی کەمپی دێڵزیان"], ["AR", "ar", "rtl", "صورة حرم ديلزيان"]] as const)("preserves sign-in and local attribution in %s", (language, lang, dir, credit) => {
    const markup = renderToStaticMarkup(<BrandLanguageDocument initialLanguage={language}><LoginPage /></BrandLanguageDocument>);
    expect(markup).toContain(`lang="${lang}" dir="${dir}"`);
    expect(markup).toContain('aria-hidden="true" class="su-login-campus"');
    expect(markup).toContain(credit);
    expect(markup).toContain("Serchia");
    expect(markup).toContain("https://creativecommons.org/licenses/by-sa/4.0/");
    expect(markup).toContain("https://commons.wikimedia.org/wiki/File:Soran_University_-_Delizyan_Cumpus.jpg");
    expect(markup).toContain('id="email"');
    expect(markup).toContain('id="password"');
    expect(markup).toContain('type="submit"');
    for (const asset of Object.values(BRAND_ASSETS)) expect(markup).toContain(asset.src);
  });
  it("serves an optimized local licensed campus photograph", () => {
    const image = readFileSync(new URL("../../public/brand/soran-campus.webp", import.meta.url));
    const css = readFileSync(new URL("../globals.css", import.meta.url), "utf8");
    expect(image.subarray(8, 12).toString()).toBe("WEBP");
    expect(image.length).toBeLessThan(250_000);
    expect(css).toContain("url('/brand/soran-campus.webp')");
    expect(readFileSync(new URL("../../public/brand/soran-campus.LICENSE.md", import.meta.url), "utf8")).toContain("Creative Commons Attribution-ShareAlike 4.0 International");
  });
});
