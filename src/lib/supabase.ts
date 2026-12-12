
import { createClient } from "@supabase/supabase-js";
import { getPublicSupabaseConfig } from "@/src/lib/supabase-config";

const { url: supabaseUrl, publishableKey: supabasePublishableKey } = getPublicSupabaseConfig();

export const supabase = createClient(
  supabaseUrl,
  supabasePublishableKey
);
