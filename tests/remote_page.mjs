// Abre a página do controle num Chrome em tamanho de celular e clica nos botões. uso: node remote_page.mjs URL pasta [faixas]
import { spawn } from 'node:child_process'; import { writeFileSync, mkdtempSync, rmSync } from 'node:fs'; import { tmpdir } from 'node:os';
const [url, out, only] = process.argv.slice(2), dir = mkdtempSync(tmpdir() + '/mt-'), port = 9333, wait = ms => new Promise(r => setTimeout(r, ms));
const ch = spawn('/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', ['--headless=new', `--remote-debugging-port=${port}`, `--user-data-dir=${dir}`, '--lang=pt-BR', '--no-first-run', 'about:blank'], { stdio: 'ignore' });
let bad = 0;
try {
  let t; for (let i = 0; i < 40 && !t; i++) { await wait(250); try { t = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find(x => x.type === 'page'); } catch {} }
  const ws = new WebSocket(t.webSocketDebuggerUrl); await new Promise(r => ws.onopen = r);
  let id = 0; const p = new Map(); ws.onmessage = m => { const d = JSON.parse(m.data); if (d.method === 'Runtime.exceptionThrown' || (d.method === 'Log.entryAdded' && d.params.entry.level === 'error')) console.log('ERRO na pagina:', JSON.stringify(d.params).slice(0, 300)); p.get(d.id)?.(d.result); };
  const cdp = (method, params = {}) => new Promise(r => { p.set(++id, r); ws.send(JSON.stringify({ id, method, params })); });
  const js = async e => (await cdp('Runtime.evaluate', { expression: e, awaitPromise: true, returnByValue: true })).result?.value;
  const shot = async n => writeFileSync(`${out}/${n}.png`, Buffer.from((await cdp('Page.captureScreenshot')).data, 'base64'));
  const until = async (name, e, s = 15) => { for (let i = 0; i < s * 5; i++) { if (await js(e)) { console.log('ok    ', name); return; } await wait(200); } bad++; console.log('FALHOU', name, '|', await js('document.querySelector("header").innerText')); };
  await cdp('Runtime.enable'); await cdp('Log.enable');
  await cdp('Emulation.setDeviceMetricsOverride', { width: 390, height: 844, deviceScaleFactor: 2, mobile: true });
  await cdp('Page.navigate', { url });
  await until('abre e esconde o segredo da barra', `location.hash===''&&$('title').textContent&&![t.pair,t.off].includes($('msg').textContent)`);
  if (only !== 'faixas') {
  await js(`$('q').value='falsa baiana roberta sá';$('f').requestSubmit()`);
  await until('pesquisa mostra 20 itens', `$('list').children.length===20`);
  await js(`$('list').children[0].firstChild.click()`);
  await until('tocar item da lista', `$('tp').getAttribute('d').startsWith('M6')&&$('list').children[0].firstChild.getAttribute('aria-current')==='true'&&+$('seek').max>60`);
  await js(`$('seek').value=90;$('seek').dispatchEvent(new Event('input'));$('seek').dispatchEvent(new Event('change'))`);
  await until('saltar para 1:30', `+$('seek').value>=90&&+$('seek').value<100`);
  await js(`$('fwd').click()`); await until('+10 s', `+$('seek').value>=100`);
  await js(`$('vol').value=40;$('vol').dispatchEvent(new Event('input'))`); await wait(1500); await until('volume 40%', `$('vol').value==='40'`);
  await wait(1500); await shot('celular');
  await js(`$('full').click()`); await until('tela cheia liga', `$('full').getAttribute('aria-pressed')==='true'&&$('side').getAttribute('aria-pressed')==='false'`);
  await wait(2000);
  await js(`$('q').value='cartola';$('f').requestSubmit()`); await until('nova pesquisa em tela cheia, sem cobrir o video', `version>1&&$('list').children.length===20&&$('side').getAttribute('aria-pressed')==='false'`);
  await js(`$('next').click()`); await until('proximo', `$('list').children[0].firstChild.getAttribute('aria-current')==='true'&&$('tp').getAttribute('d').startsWith('M6')`);
  await js(`$('toggle').click()`); await wait(4000); await until('pausar durante o carregamento', `$('tp').getAttribute('d').startsWith('M7')`);
  await js(`$('toggle').click()`); await until('voltar a tocar', `$('tp').getAttribute('d').startsWith('M6')&&+$('seek').value>0`);
  await js(`$('toggle').click()`); await until('pausar', `$('tp').getAttribute('d').startsWith('M7')`);
  await js(`$('full').click()`); await until('tela cheia desliga', `$('full').getAttribute('aria-pressed')==='false'`);
  }
  // Vídeo com dublagens e legendas.
  await js(`$('q').value='texto antigo';{const d=new DataTransfer();d.setData('text','Veja: https://youtu.be/aircAruvnKk?si=x&t=60');$('q').dispatchEvent(new ClipboardEvent('paste',{clipboardData:d,cancelable:true}))}`);
  await until('colar substitui o texto', `$('q').value==='https://youtu.be/aircAruvnKk?si=x&t=60'`);
  await until('abre video com varias faixas', `$('seek').max>600&&$('tp').getAttribute('d').startsWith('M6')&&+$('seek').value>=61`, 25);
  await js(`$('ccb').click()`); await until('lista faixas; audio original', `$('aud').options.length>5&&$('aud').selectedIndex===0&&$('sub').options.length>10`);
  const pick = (id, re) => js(`(()=>{const o=[...$('${id}').options].find(x=>${re}.test(x.value));$('${id}').value=o.value;$('${id}').onchange();return o.textContent})()`);
  console.log('       legenda:', await pick('sub', '/^\\.pt/')); await until('legenda ligada', `$('ccb').getAttribute('aria-pressed')==='true'&&$('sub').value.startsWith('.pt')`);
  for (const [k, i] of [['size', 2], ['color', 1], ['back', 0]]) await js(`$('s-${k}').children[${i}].click()`);
  await until('estilo', `['size','color','back'].map(k=>[...$('s-'+k).children].findIndex(b=>b.getAttribute('aria-pressed')==='true')).join()==='2,1,0'`);
  await wait(3000); await shot('faixas'); console.log('CAPTURA legenda');
  console.log('       audio:', await pick('aud', '/^es/')); await until('dublagem toca da mesma posicao', `$('aud').value.startsWith('es')&&$('tp').getAttribute('d').startsWith('M6')&&!$('msg').textContent&&+$('seek').value>62&&+$('seek').value<140`, 25);
  await until('legenda continua', `$('sub').value.startsWith('.pt')`);
  await js(`$('sub').value='';$('sub').onchange()`); await until('legenda desligada', `$('ccb').getAttribute('aria-pressed')==='false'`);
  await js(`$('paste').click()`); await until('botao colar prepara o campo', `document.activeElement===$('q')&&($('q').value===''||urlIn($('q').value))`);
  await js(`$('q').value='velho ';$('q').focus();typed='velho ';$('q').setSelectionRange(6,6)`); await cdp('Input.insertText', { text: 'https://youtu.be/2jNQ1bKSX34?t=20' });
  await until('colar pelo teclado abre', `$('title').textContent.includes('Falsa Baiana')&&$('q').value.startsWith('https://youtu.be/2jN')&&$('tp').getAttribute('d').startsWith('M6')&&+$('seek').value>20`, 20);
  await js(`token='0'.repeat(32);poll()`); await until('segredo errado pede novo QR', `$('msg').textContent===t.pair`, 5);
  ws.close();
} finally { ch.kill(); await wait(500); try { rmSync(dir, { recursive: true, force: true }); } catch {} }
console.log(bad ? `${bad} falhas` : 'pagina: tudo ok'); process.exit(bad ? 1 : 0);
