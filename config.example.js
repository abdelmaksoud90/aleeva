// ALEEVA — Supabase configuration (TEMPLATE — do NOT put real values here).
//
// This file is a template. The real config.js is generated at build time by
// build.js from the environment variables NEXT_PUBLIC_SUPABASE_URL and
// NEXT_PUBLIC_SUPABASE_ANON_KEY (see README.md). Never commit a config.js
// that contains a real URL or key.
//
// If the placeholders below are still present at runtime, the site runs in
// LOCAL MODE: products/orders/coupons/settings are kept in the browser only
// and the admin panel shows a "local mode - Supabase not connected" note.
window.__SUPABASE__ = {
  url: "__SUPABASE_URL__",
  anonKey: "__SUPABASE_ANON_KEY__"
};
