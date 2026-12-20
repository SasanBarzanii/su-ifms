import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";
import { BrandMarks, BrandLoadingScreen } from "./brand-experience";
describe("official university brand assets",()=> {
 it("renders the supplied university and Saen emblems",()=> {
  const html=renderToStaticMarkup(<BrandMarks light/>);
  expect(html).toContain("/brand/soran-university.jpg");
  expect(html).toContain("/brand/saen.jpg");
 });
 it("shows both emblems and Kurdistan flag on the loading screen",()=> {
  const html=renderToStaticMarkup(<BrandLoadingScreen/>);
  expect(html).toContain("/brand/soran-university.jpg");
  expect(html).toContain("/brand/saen.jpg");
  expect(html).toContain("Kurdistan flag");
  expect(html).toContain("From Human Building towards Nation Building");
 });
});
