"use client";
import { useEffect, useState } from "react";
import Image from "next/image";
import { BRAND } from "@/src/lib/brand";

export function KurdistanFlag({ className = "" }: { className?: string }) {
  return <Image src="/brand/kurdistan-flag.png" width={180} height={120} priority alt="Kurdistan flag" className={className}/>;
}

export function BrandMarks({ light = false, compact = false }: { light?: boolean; compact?: boolean }) {
  const frame=compact?"h-10 w-10":"h-[4.25rem] w-[4.25rem]";
  const shell=light?"border-white/20 bg-white/[0.06]":"border-[#d6b45a]/50 bg-white";
  return <div className="flex shrink-0 items-center gap-2" role="group" aria-label="Soran University and Saen official emblems">
    <div className={`flex ${frame} items-center justify-center overflow-hidden rounded-xl border ${shell} p-1 shadow-sm`}>
      <Image src="/brand/soran-university.png" width={120} height={138} priority alt="Soran University logo" className="h-full w-full object-contain"/>
    </div>
    <div className={`flex ${frame} items-center justify-center overflow-hidden rounded-full border ${shell} p-1 shadow-sm`}>
      <Image src="/brand/saen.png" width={128} height={128} priority alt="Saen university emblem" className="h-full w-full object-contain"/>
    </div>
  </div>;
}

export function BrandLoadingScreen({ overlay = false }: { overlay?: boolean }) {
  return <div className={overlay?"su-welcome-overlay":"su-loading-page"} role="status" aria-live="polite" aria-label="Loading SU-IFMS">
    <div className="su-welcome-glow" aria-hidden="true"/>
    <div className="relative z-10 mx-auto flex w-full max-w-xl flex-col items-center px-6 text-center">
      <BrandMarks light/>
      <p className="mt-7 text-[10px] font-bold uppercase tracking-[0.32em] text-[#e4c66e]">{BRAND.institution}</p>
      <h1 className="mt-3 text-2xl font-semibold tracking-tight text-white sm:text-3xl">{BRAND.shortName}</h1>
      <p className="mt-2 text-sm text-blue-100/70">{BRAND.name}</p>
      <p className="mt-6 max-w-md text-sm leading-7 text-blue-100/75">One unified platform for transparent, efficient and accountable university financial management.</p>
      <p className="mt-5 text-sm italic text-[#e4c66e]">{BRAND.motto}</p>
      <div className="mt-9 h-1 w-52 overflow-hidden rounded-full bg-white/10"><div className="su-loading-progress h-full rounded-full bg-gradient-to-r from-[#9a7629] via-[#f1d78e] to-[#d6b45a]"/></div>
      <div className="mt-7 flex items-center gap-3"><KurdistanFlag className="h-6 w-12 overflow-hidden rounded shadow-lg"/><span className="text-[10px] font-medium tracking-[0.18em] text-blue-100/45">KNOWLEDGE · TRUST · ACCOUNTABILITY</span></div>
    </div>
    <p className="absolute bottom-6 left-0 right-0 z-10 text-center text-[10px] text-blue-100/40">{BRAND.institution} · {BRAND.shortName}</p>
  </div>;
}

export function BrandWelcome() {
  const [visible,setVisible]=useState(false);
  useEffect(()=>{
    let show=false;
    try { show=window.sessionStorage.getItem("su-ifms:show-welcome")==="1"; if(show) window.sessionStorage.removeItem("su-ifms:show-welcome"); } catch { show=false; }
    if(!show)return;
    const showTimeout=window.setTimeout(()=>setVisible(true),0);
    const hideTimeout=window.setTimeout(()=>setVisible(false),1450);
    return ()=>{window.clearTimeout(showTimeout);window.clearTimeout(hideTimeout);};
  },[]);
  return visible?<BrandLoadingScreen overlay/>:null;
}
