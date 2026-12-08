// Dois modos: demonstração local sem servidor ou aplicação online autenticada.
const conf = window.BONIVERSO_CONFIG || {};
const ready = /^https:\/\/[a-z0-9-]+\.supabase\.co\/?$/i.test(conf.supabaseUrl || '') &&
  /^(sb_publishable_|eyJ)/.test(conf.supabasePublishableKey || '');
if (!ready) {
  window.BV_BOOT?.fail('A configuração de acesso está indisponível. Tente novamente.');
} else {
  try {
    // Biblioteca com versão fixa. Nunca compartilhar chave secreta no navegador.
    const lib = await import('https://esm.sh/@supabase/supabase-js@2.102.0');
    const online = await import('./online-app.js?v=20261208-secure-start');
    const recoveryLink = new URLSearchParams(location.hash.slice(1)).get('type') === 'recovery' || new URLSearchParams(location.search).get('type') === 'recovery';
    const sb = lib.createClient(conf.supabaseUrl.replace(/\/$/, ''), conf.supabasePublishableKey, {
      auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true }
    });
    // Compartilhar somente o cliente autenticado (sem service_role) com os módulos da interface.
    window.BONIVERSO_DB = sb;
    const startup = online.startBoniVerso(sb,{recoveryLink});
    window.dispatchEvent(new Event('boniverso-db-ready'));
    await startup;
  } catch (err) {
    window.BV_BOOT?.fail('Não foi possível iniciar a conexão segura. Confira a internet e tente novamente.');
    console.error('BoniVerso backend initialization:', err);
  }
}
