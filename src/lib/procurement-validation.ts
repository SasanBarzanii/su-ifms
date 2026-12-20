export type SupplierInsert = {
  supplier_code: string;
  supplier_name: string;
  contact_person: string | null;
  email: string | null;
  phone: string | null;
  address: string | null;
  tax_id: string | null;
};

export type PurchaseOrderInsert = {
  po_number: string;
  supplier_id: string;
  order_date: string;
  description: string | null;
  currency_code: string;
  procurement_method: string;
  purchasing_category: string;
};

type Validation<T> = { data?: T; error?: string };

const UUID_REGEX =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function isRecord(value: unknown): value is Record<string, unknown> {
  return Boolean(value) && typeof value === "object" && !Array.isArray(value);
}

function optionalText(
  body: Record<string, unknown>,
  field: string,
  maxLength?: number
): Validation<string | null> {
  const value = body[field];
  if (value === undefined || value === null) return { data: null };
  if (typeof value !== "string" || (maxLength && value.length > maxLength)) {
    return { error: `${field} must be text${maxLength ? ` with a maximum of ${maxLength} characters` : ""}.` };
  }
  return { data: value.trim() || null };
}

export function validateSupplierInsert(body: unknown): Validation<SupplierInsert> {
  if (!isRecord(body)) return { error: "Invalid request body." };
  const allowed = new Set([
    "supplier_code", "supplier_name", "contact_person", "email", "phone",
    "address", "tax_id",
  ]);
  if (Object.keys(body).some((field) => !allowed.has(field))) {
    return { error: "Unsupported supplier field." };
  }

  for (const [field, max] of [["supplier_code", 50], ["supplier_name", 200]] as const) {
    if (typeof body[field] !== "string" || !body[field].trim() || body[field].length > max) {
      return { error: `A valid ${field.replace("_", " ")} is required (maximum ${max} characters).` };
    }
  }

  const contactPerson = optionalText(body, "contact_person", 150);
  const email = optionalText(body, "email", 255);
  const phone = optionalText(body, "phone", 50);
  const address = optionalText(body, "address", 2000);
  const taxId = optionalText(body, "tax_id", 100);
  for (const result of [contactPerson, email, phone, address, taxId]) {
    if (result.error) return { error: result.error };
  }
  if (email.data && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email.data)) {
    return { error: "A valid supplier email address is required." };
  }
  return {
    data: {
      supplier_code: (body.supplier_code as string).trim(),
      supplier_name: (body.supplier_name as string).trim(),
      contact_person: contactPerson.data ?? null,
      email: email.data ?? null,
      phone: phone.data ?? null,
      address: address.data ?? null,
      tax_id: taxId.data ?? null,
    },
  };
}

export function validatePurchaseOrderInsert(body: unknown): Validation<PurchaseOrderInsert> {
  if (!isRecord(body)) return { error: "Invalid request body." };
  const allowed = new Set([
    "po_number", "supplier_id", "order_date", "description", "currency_code", "procurement_method", "purchasing_category",
  ]);
  if (Object.keys(body).some((field) => !allowed.has(field))) {
    return { error: "Unsupported purchase order field." };
  }
  if (typeof body.po_number !== "string" || !body.po_number.trim() || body.po_number.length > 50) {
    return { error: "A valid PO number is required (maximum 50 characters)." };
  }
  if (typeof body.supplier_id !== "string" || !UUID_REGEX.test(body.supplier_id)) {
    return { error: "A valid supplier is required." };
  }
  const currencyCode = body.currency_code;
  if (typeof currencyCode !== "string" || !/^[A-Z]{3}$/.test(currencyCode)) {
    return { error: "Select a currency configured for the order date." };
  }
  for (const field of ["procurement_method", "purchasing_category"] as const) {
    if (typeof body[field] !== "string" || !body[field].trim() || body[field].length > 120) {
      return { error: `Select a configured ${field.replace("_", " ")}.` };
    }
  }
  if (typeof body.order_date !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(body.order_date)) {
    return { error: "A valid order date is required." };
  }
  const date = new Date(`${body.order_date}T00:00:00Z`);
  if (Number.isNaN(date.getTime()) || date.toISOString().slice(0, 10) !== body.order_date) {
    return { error: "A valid order date is required." };
  }
  const description = optionalText(body, "description", 2000);
  if (description.error) return { error: description.error };
  return {
    data: {
      po_number: body.po_number.trim(),
      supplier_id: body.supplier_id.toLowerCase(),
      order_date: body.order_date,
      description: description.data ?? null,
      currency_code: currencyCode,
      procurement_method: (body.procurement_method as string).trim(),
      purchasing_category: (body.purchasing_category as string).trim(),
    },
  };
}
