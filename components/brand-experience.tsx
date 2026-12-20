"use client";
import { useEffect, useState } from "react";
import { BRAND } from "@/src/lib/brand";
import Image from "next/image";

export function KurdistanFlag({ className = "" }: { className?: string }) {
  return <svg className={className} viewBox="0 0 180 90" role="img" aria-label="Kurdistan flag" xmlns="http://www.w3.org/2000/svg">
    <rect width="180" height="30" fill="#ed1c24"/><rect y="30" width="180" height="30" fill="#fff"/><rect y="60" width="180" height="30" fill="#009b48"/>
    <g stroke="#f9d616" strokeWidth="2.8" strokeLinecap="round">{Array.from({length:21},(_,i)=><line key={i} x1="90" y1="31" x2="90" y2="39" transform={`rotate(${i*360/21} 90 45)`}/>)}</g>
    <circle cx="90" cy="45" r="10.5" fill="#f9d616"/><circle cx="90" cy="45" r="5.4" fill="#fff"/>
  </svg>;
}

export function BrandMarks({ light = false, compact = false }: { light?: boolean; compact?: boolean }) {
  const surface=light?"border-white/20 bg-white/[0.06]":"border-[#d6b45a]/50 bg-[#10294b]/[0.04]";
  const foreground=light?"text-[#e7cb7d]":"text-[#10294b]";
  const size=compact?"h-10 w-10":"h-[4.25rem] w-[4.25rem]";
  return <div className="flex shrink-0 items-center gap-2" aria-label="Soran University and Saen identity marks">
    <div className={`flex ${size} items-center justify-center overflow-hidden rounded-2xl border ${surface} bg-white p-1 shadow-inner`}><Image src="/brand/soran-university.jpg" alt="Soran University official logo" width={96} height={110} priority unoptimized className="h-full w-full object-contain"/></div>
    <div className={`flex ${size} items-center justify-center overflow-hidden rounded-full border ${surface} bg-white p-1 shadow-inner`}><Image src="/brand/saen.jpg" alt="Saen official emblem" width={96} height={96} priority unoptimized className="h-full w-full object-contain"/></div>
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
    const timeout=window.setTimeout(()=>{setVisible(true);window.setTimeout(()=>setVisible(false),1450);},0);
    return ()=>window.clearTimeout(timeout);
  },[]);
  return visible?<BrandLoadingScreen overlay/>:null;
}
