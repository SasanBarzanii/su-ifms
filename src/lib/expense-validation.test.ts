import {describe,expect,it} from "vitest";
import {validateExpenseInsert,validateExpensePayment,validateExpenseTransition} from "@/src/lib/expense-validation";
const base={reference_number:"EXP-001",expense_type:"direct",category:"Utilities",description:"Electricity invoice",expense_date:"2026-12-01",amount:"1250.50",currency_code:"IQD"};
describe("expense validation",()=>{
 it("accepts exact decimal expense amounts with an institutionally configured currency",()=>{expect(validateExpenseInsert({...base,currency_code:"EUR"}).data?.currency_code).toBe("EUR");});
 it("rejects numeric amounts to avoid floating point conversion",()=>{expect(validateExpenseInsert({...base,amount:1250.5}).error).toBeTruthy();});
 it("rejects amounts with more than two decimal places",()=>{expect(validateExpenseInsert({...base,amount:"10.005"}).error).toBeTruthy();});
 it("rejects unsupported fields",()=>{expect(validateExpenseInsert({...base,status:"approved"}).error).toMatch(/Unsupported/);});
 it("requires supplier and invoice number for supplier invoices",()=>{expect(validateExpenseInsert({...base,expense_type:"supplier_invoice"}).error).toMatch(/Supplier/);});
 it("accepts supplier invoice with supplier and invoice reference",()=>{expect(validateExpenseInsert({...base,expense_type:"supplier_invoice",supplier_id:"bbbbbbbb-1000-4000-8000-000000000001",supplier_invoice_number:"INV-1"}).data?.expense_type).toBe("supplier_invoice");});
 it("rejects supplier links on reimbursement claims",()=>{expect(validateExpenseInsert({...base,expense_type:"reimbursement",supplier_id:"bbbbbbbb-1000-4000-8000-000000000001"}).error).toMatch(/Reimbursements/);});
 it("rejects due dates before expense dates",()=>{expect(validateExpenseInsert({...base,due_date:"2026-11-30"}).error).toMatch(/Due date/);});
 it("requires a reason when rejecting",()=>{expect(validateExpenseTransition({action:"reject"}).error).toMatch(/reason/);});
 it("accepts submit transition",()=>{expect(validateExpenseTransition({action:"submit"}).data?.action).toBe("submit");});
 it("accepts institutionally configured payment methods and currencies",()=>{expect(validateExpensePayment({amount:"50.00",currency_code:"EUR",payment_date:"2026-12-10",payment_method:"institutional_wallet",payment_reference:"VCH-1"}).data?.payment_method).toBe("institutional_wallet");});
 it("rejects payment precision beyond two decimals",()=>{expect(validateExpensePayment({amount:"50.001",currency_code:"IQD",payment_date:"2026-12-10",payment_method:"cash",payment_reference:"VCH-1"}).error).toBeTruthy();});
});
