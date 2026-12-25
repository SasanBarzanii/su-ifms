import {describe,it,expect} from "vitest";
import {createElement} from "react";
import {renderToStaticMarkup} from "react-dom/server";
import {blankWeek,blankShift,weeklyPayload,sessionPayload,sessionDrafts,uniqueWallOffset,WeeklyScheduleEditor,AttendanceSessionsEditor} from "./attendance-structured-editors";
import {opsError} from "@/src/lib/operations-copy";
const types=[{value:"synthetic-shift"}];
const shift={...blankShift(),shift_type:types[0].value,start_time:"08:00",end_time:"14:00",break_minutes:"20"};
describe("structured attendance authoring",()=>{
 it("preserves independent weekday shifts, explicit days off, split and overnight policy controls",()=>{
  const days=blankWeek();
  days[5].shifts=[shift]; days[2].shifts=[{...shift,start_time:"10:00",end_time:"12:00"},{...shift,start_time:"13:00",end_time:"16:00"}];
  days[3].shifts=[{...shift,start_time:"22:00",end_time:"03:00",end_day_offset:1,break_minutes:""}];
  const payload=weeklyPayload(days,types,true,true);
  expect(payload[5]).toEqual({weekday:6,shifts:[{...shift,break_minutes:20}]});
  expect(payload[2].shifts).toHaveLength(2);expect(payload[4].shifts).toEqual([]);
  expect(payload[3].shifts[0].break_minutes).toBeNull();
  expect(()=>weeklyPayload(days,types,false,true)).toThrow("Split shifts");
  expect(()=>weeklyPayload(days,types,true,false)).toThrow("Overnight shifts");
 });
 it("resolves approved-zone offsets without inventing a timezone and fails closed on ambiguous wall times",()=>{
  expect(uniqueWallOffset("2026-12-23T08:00","Asia/Baghdad")).toBe("+03:00");expect(uniqueWallOffset("2026-11-01T01:30","America/New_York")).toBe("");expect(uniqueWallOffset("2026-03-08T02:30","America/New_York")).toBe("");expect(uniqueWallOffset("2026-12-23T08:00")).toBe("");
 });
 it("keeps existing offset timestamps and supports ordered overnight sessions",()=>{
  const original=[{check_in_at:"2026-12-23T22:00:00+03:00",check_out_at:"2026-12-24T02:00:00+03:00"}];
  expect(sessionPayload(sessionDrafts(original),"required")).toEqual(original);
  expect(sessionPayload([],"forbidden")).toEqual([]);
  expect(()=>sessionPayload([],"required")).toThrow("requires at least one session");
  expect(()=>sessionPayload(sessionDrafts(original),"forbidden")).toThrow("does not allow");
  expect(()=>sessionPayload(sessionDrafts([...original,...original]))).toThrow("chronological");
 });
 it("renders structured controls across three locales; detailed messages are localized",()=>{
  for(const language of ["EN","KU","AR"] as const){
   const days=blankWeek();days[5].shifts=[shift];
   const out=renderToStaticMarkup(createElement(WeeklyScheduleEditor,{language,value:days,onChange:()=>{},types,allowSplit:true,allowOvernight:true}));
   expect(out).toContain('type="time"');expect(out).not.toContain("<textarea");
   const sessions=renderToStaticMarkup(createElement(AttendanceSessionsEditor,{language,value:sessionDrafts([{check_in_at:"2026-12-23T09:00:00Z",check_out_at:"2026-12-23T12:00:00Z"}]),onChange:()=>{},date:"2026-12-23",allowSplit:true}));
   expect(sessions).toContain('type="datetime-local"');expect(sessions).not.toContain("<textarea");
   const error=opsError(language,"Enter valid shift start and end times.","Unable to complete action.");
   expect(error).not.toEqual(opsError(language,"unknown","Unable to complete action."));
  }
 });
});
