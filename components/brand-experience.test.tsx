import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { renderToStaticMarkup } from "react-dom/server";
import { expect, describe, it } from "vitest";
import { BRAND_ASSETS, BRAND_WELCOME_DURATION_MS, brandCopy } from "@/src/lib/brand";
import { BrandMarks, BrandLoadingScreen, BrandWelcome } from "./brand-experience";

describe("official university brand assets", () => {
  it("preserves the exact uploaded PNG bytes", () => {
    const expected = {
      university: "7225f79e82de9af7c58990e5cbb9dcb88c1c54236a265bed891746b70137b9ac",
      saen: "9f81d1ba2106c14f40178d032b321cebca5d13659899db7508cceca50972a8b1",
      flag: "c03b1579b1444dc7cfdd169d175de7368b87f2862dc5976b37eacfec5685e0b5",
    } as const;
    for (const key of Object.keys(expected) as (keyof typeof expected)[]) {
      const bytes = readFileSync(new URL(`../public${BRAND_ASSETS[key].src}`, import.meta.url));
      expect(createHash("sha256").update(bytes).digest("hex")).toBe(expected[key]);
    }
  });
  it("uses the supplied originals at their native ratios without crop classes", () => {
    const html = renderToStaticMarkup(<BrandMarks light />);
    for (const asset of [BRAND_ASSETS.university, BRAND_ASSETS.saen]) {
      expect(html).toContain(`src="${asset.src}"`);
      expect(html).toContain(`width="${asset.width}"`);
      expect(html).toContain(`height="${asset.height}"`);
      const bytes = readFileSync(new URL(`../public${asset.src}`, import.meta.url));
      expect(bytes.readUInt32BE(16)).toBe(asset.width);
      expect(bytes.readUInt32BE(20)).toBe(asset.height);
    }
    expect(html).not.toMatch(/object-cover|overflow-hidden|rounded-full/);
  });

  it("uses the original Kurdistan flag and exact Sorani motto in an RTL welcome", () => {
    const html = renderToStaticMarkup(<BrandLoadingScreen language="KU" overlay />);
    expect(html).toContain('lang="ckb" dir="rtl"');
    expect(html).toContain(BRAND_ASSETS.flag.src);
    expect(html).toContain('width="330" height="220"');
    expect(html).toContain("لە مرۆڤسازییەوە بەرەو نیشتیمانسازی");
    expect(html).toContain(brandCopy("KU").flag);
    expect(html).toContain(brandCopy("KU").welcome);
    expect(html).not.toContain(brandCopy("EN").motto);
    expect(BRAND_WELCOME_DURATION_MS).toBe(5000);
  });

  it("does not server-render the workspace behind the branded surface before checking for a welcome", () => {
    const html = renderToStaticMarkup(<BrandWelcome><main data-testid="workspace">Workspace</main></BrandWelcome>);
    expect(html).toContain("su-loading-page");
    expect(html).toContain('role="status"');
    expect(html).not.toContain('data-testid="workspace"');
  });

  it("shows Arabic labels and direction in the generic loader", () => {
    const html = renderToStaticMarkup(<BrandLoadingScreen language="AR" />);
    expect(html).toContain('lang="ar" dir="rtl"');
    expect(html).toContain(brandCopy("AR").loading);
    expect(html).toContain(brandCopy("AR").motto);
  });
});
