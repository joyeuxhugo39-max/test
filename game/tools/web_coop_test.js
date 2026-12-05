// Test de bout en bout de la coopération dans le navigateur (WebRTC par codes d'invitation).
// Deux onglets Chromium : l'hôte crée une partie et un code, l'invité le colle et répond,
// l'hôte valide ; l'invité envoie ensuite un message de discussion.
//
// Usage (depuis game/, après l'export Web) :
//   python3 tools/serve_web.py ../build/web 8765 &
//   node tools/web_coop_test.js /tmp/captures
// Prérequis : Node.js et le paquet playwright (avec Chromium).
// Les clics visent la mise en page 1280x720 du menu et de l'écran Multijoueur.
const { chromium } = require('playwright');
const OUT = process.argv[2] || '.';
const URL = process.env.CENDRES_URL || 'http://127.0.0.1:8765/index.html';
const wait = (p, ms) => p.waitForTimeout(ms);
(async () => {
  const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader',
    '--ignore-gpu-blocklist', '--disable-features=WebRtcHideLocalIpsWithMdns'] });
  const mk = async (tag) => {
    const ctx = await browser.newContext({ viewport: { width: 1280, height: 720 }, permissions: ['clipboard-read', 'clipboard-write'] });
    const page = await ctx.newPage();
    page.logs = [];
    page.on('console', m => { const t = m.text(); if (!t.includes('GPU stall') && !t.includes('AudioContext')) page.logs.push(`[${tag}] ${t}`); });
    page.on('pageerror', e => page.logs.push(`[${tag}] pageerror ${e.message}`));
    await page.goto(URL);
    return page;
  };
  const host = await mk('hôte');
  const guest = await mk('invité');
  await wait(host, 40000);
  // Deux onglets en rendu logiciel partagent le même processus graphique : pendant que l'un
  // charge une zone et précompile ses shaders, la capture de l'autre peut attendre bien
  // au-delà des 30 s par défaut de Playwright (42 s mesurées pour l'invité).
  const shot = (p, n) => p.screenshot({ path: `${OUT}/${n}.png`, timeout: 120000 });
  const clip = (p) => p.evaluate(() => navigator.clipboard.readText());
  const paste = async (p, text, x, y) => {
    await p.bringToFront();
    await p.mouse.click(x, y); await wait(p, 400);
    // Ce que fait le navigateur lors d'un Ctrl+V : événement « paste » portant le texte
    // (Chromium sans écran ne le produit pas tout seul), puis la touche elle-même.
    await p.evaluate(t => { const dt = new DataTransfer(); dt.setData('text', t);
      window.dispatchEvent(new ClipboardEvent('paste', { clipboardData: dt })); }, text);
    await p.keyboard.press('Control+V'); await wait(p, 1200);
  };
  // Hôte : nouvelle partie, ouverture de la session, invitation.
  await host.mouse.click(200, 275); await wait(host, 1500);
  await host.mouse.click(956, 563); await wait(host, 25000);
  await host.keyboard.press('F2'); await wait(host, 2500);
  await host.mouse.click(640, 264); await wait(host, 2500);
  await host.mouse.click(640, 273);
  let invite = '';
  for (let i = 0; i < 30 && !invite.startsWith('CENDRES-'); i++) { await wait(host, 1000); invite = await clip(host); }
  console.log('code d\'invitation :', invite.length, 'caractères');
  await shot(host, 'w1_host_invite');
  // Invité : rejoindre avec le code.
  await guest.bringToFront();
  await guest.mouse.click(200, 370); await wait(guest, 1500);
  await paste(guest, invite, 956, 368);
  await guest.mouse.click(956, 424);
  let answer = '';
  for (let i = 0; i < 30; i++) { await wait(guest, 1000); answer = await clip(guest); if (answer.startsWith('CENDRES-') && answer !== invite) break; }
  console.log('code de réponse :', answer.length, 'caractères');
  await shot(guest, 'w2_guest_answer');
  // Hôte : valide la réponse.
  await host.bringToFront();
  await paste(host, answer, 640, 455);
  await host.mouse.click(640, 510);
  await wait(host, 30000);
  await shot(host, 'w3_host_connected');
  await shot(guest, 'w4_guest_ingame');
  // Discussion depuis l'invité.
  await guest.bringToFront();
  await guest.keyboard.press('t'); await wait(guest, 800);
  await guest.keyboard.type('Salut depuis le navigateur'); await guest.keyboard.press('Enter');
  await host.bringToFront();
  await host.keyboard.press('Escape'); await wait(host, 4000);
  await shot(host, 'w5_host_chat');
  await shot(guest, 'w6_guest_chat');
  // Verdict : codes échangés, invité accueilli par l'hôte, message reçu par l'hôte.
  // Le jeu expose l'état de la session dans window.cendresStatus (version navigateur).
  const status = (p) => p.evaluate(() => window.cendresStatus ? JSON.parse(window.cendresStatus) : {});
  const hs = await status(host);
  const gs = await status(guest);
  console.log('état hôte :', JSON.stringify(hs));
  console.log('état invité :', JSON.stringify(gs));
  const all = [...host.logs, ...guest.logs];
  const checks = [
    ['code d\'invitation produit', invite.startsWith('CENDRES-')],
    ['code de réponse produit', answer.startsWith('CENDRES-') && answer !== invite],
    ['hôte : deux joueurs dans la session', hs.role === 'hôte' && (hs.players || []).length === 2],
    ['invité : connecté à l\'hôte', gs.role === 'invité' && (gs.players || []).length === 2],
    ['message de l\'invité reçu par l\'hôte', (hs.chat || []).some(([a, t]) => a === gs.me && t === 'Salut depuis le navigateur')],
    ['aucune erreur de page', !all.some(l => l.includes('pageerror'))],
  ];
  let failed = 0;
  for (const [name, ok] of checks) { console.log(`${ok ? '[OK]' : '[ÉCHEC]'} ${name}`); if (!ok) failed++; }
  if (failed) console.log(all.slice(-40).join('\n'));
  console.log(`${checks.length - failed} / ${checks.length} vérifications réussies`);
  await browser.close();
  process.exit(failed ? 1 : 0);
})();
