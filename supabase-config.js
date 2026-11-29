// Public browser configuration only. The anon/publishable key is designed to be public.
// NEVER place the Supabase service_role key or Turnstile secret in this file.
export const SUPABASE_URL = "https://YOUR_PROJECT_REF.supabase.co";
export const SUPABASE_ANON_KEY = "YOUR_SUPABASE_PUBLISHABLE_OR_ANON_KEY";
export const TURNSTILE_SITE_KEY = "YOUR_CLOUDFLARE_TURNSTILE_SITE_KEY";
export const isBackendConfigured =
  !SUPABASE_URL.includes("YOUR_PROJECT_REF") &&
  !SUPABASE_ANON_KEY.includes("YOUR_SUPABASE") &&
  !TURNSTILE_SITE_KEY.includes("YOUR_CLOUDFLARE");
