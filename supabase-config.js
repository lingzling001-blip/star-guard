// Public browser configuration only. Supabase Publishable keys are designed for browser use.
// NEVER place a Supabase Secret/service_role key or the Turnstile secret in this file.
export const SUPABASE_URL = "https://apllglygmxtaetjpcsnd.supabase.co";
export const SUPABASE_ANON_KEY = "sb_publishable_9UwjXgi6cI9xAZnaSlm3gg_yvpnZhg4";
export const TURNSTILE_SITE_KEY = "YOUR_CLOUDFLARE_TURNSTILE_SITE_KEY";
export const isBackendConfigured =
  SUPABASE_URL.startsWith("https://") &&
  SUPABASE_ANON_KEY.startsWith("sb_publishable_") &&
  !TURNSTILE_SITE_KEY.includes("YOUR_CLOUDFLARE");
