import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it, vi } from "vitest";
import { syncPortalDocumentLanguage, useBrandLanguage } from "@/components/brand-experience";
const preference=vi.hoisted(()=>({value:undefined as string|undefined}));
vi.mock("next/headers",()=>({cookies:async()=>({get:()=>({value:preference.value})})}));
vi.mock("next/font/google",()=>({Geist:()=>({variable:"geistsans"}),Geist_Mono:()=>({variable:"geistmono"})}));
import RootLayout from "./layout";

function PreferenceProbe(){return <div>{useBrandLanguage()}</div>;}

describe("actual portal document language",()=>{
 it.each([
  [undefined,"EN","en","ltr"],["EN","EN","en","ltr"],["KU","KU","ckb","rtl"],["AR","AR","ar","rtl"],["unexpected","EN","en","ltr"],
 ])("renders language preference %s on <html> and the page's initial client language",async(value,appLang,htmlLang,dir)=>{
  preference.value=value;
  const html=renderToStaticMarkup(await RootLayout({children:createElement(PreferenceProbe),params:Promise.resolve({})}));
  expect(html).toContain(`<html lang="${htmlLang}" dir="${dir}"`);
  expect(html).toContain(`<div>${appLang}</div>`);
 });
 it("updates the actual document attributes when the client preference changes",()=>{
  const element={lang:"en",dir:"ltr"};
  syncPortalDocumentLanguage(element,"KU");
  expect(element).toEqual({lang:"ckb",dir:"rtl"});
  syncPortalDocumentLanguage(element,"AR");
  expect(element).toEqual({lang:"ar",dir:"rtl"});
  syncPortalDocumentLanguage(element,"EN");
  expect(element).toEqual({lang:"en",dir:"ltr"});
 });
});
