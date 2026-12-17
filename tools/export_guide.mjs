// Uses existing local renderer packages only; never invokes a package installer.
import {readFile,writeFile,mkdir} from 'node:fs/promises';
import {existsSync} from 'node:fs';
import {resolve,join} from 'node:path';
import {pathToFileURL,fileURLToPath} from 'node:url';
import assert from 'node:assert/strict';

const root=resolve(fileURLToPath(new URL('../',import.meta.url)));
const [modulesArg,workArg]=process.argv.slice(2);
assert.ok(modulesArg&&workArg,'Supply installed node_modules and a registered test work directory.');
const modules=resolve(modulesArg),work=resolve(workArg);
const {marked}=await import(pathToFileURL(join(modules,'marked/lib/marked.esm.js')));
const {default:puppeteer}=await import(pathToFileURL(join(modules,'puppeteer/lib/esm/puppeteer/puppeteer.js')));
const chrome=['C:/Program Files/Google/Chrome/Application/chrome.exe','C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe'].find(existsSync);
assert.ok(chrome,'Installed Chromium required.');
await mkdir(work,{recursive:true});
const browser=await puppeteer.launch({executablePath:chrome,headless:true,userDataDir:join(work,'profile'),args:['--disable-background-networking','--disable-extensions','--no-first-run']});
try {
  const page=await browser.newPage();
  await page.setRequestInterception(true);
  page.on('request',request=>/^https?:/i.test(request.url())?request.abort():request.continue());
  await page.setContent('<html lang="zh-Hant"><body></body></html>');
  await page.addScriptTag({content:await readFile(join(modules,'mermaid/dist/mermaid.min.js'),'utf8')});
  await page.evaluate(()=>mermaid.initialize({startOnLoad:false,securityLevel:'strict',theme:'neutral',fontFamily:'Microsoft JhengHei, sans-serif'}));
  const source=await readFile(join(root,'docs/PROJECT_GUIDE.md'),'utf8');
  let count=0;
  const transformed=await (async()=>{
    let out='',last=0;
    for(const match of source.matchAll(/```mermaid\r?\n([^]*?)```/g)) {
      out+=source.slice(last,match.index);
      const svg=await page.evaluate(async({text,id})=>(await mermaid.render(id,text)).svg,{text:match[1],id:'s4flow'+(++count)});
      out+='<div class="diagram">'+svg+'</div>';
      last=match.index+match[0].length;
    }
    return out+source.slice(last);
  })();
  assert.equal(count,2,'Expected maintained architecture and update diagrams.');
  const style=`body{font:17px/1.65 "Segoe UI","Microsoft JhengHei",sans-serif;max-width:1000px;margin:24px auto;padding:0 20px;color:#20252b}h1{font-size:28px}h2{font-size:23px;margin-top:1.6em}h3{font-size:19px}a{color:#006999}table{width:100%;border-collapse:collapse;font-size:15px}th,td{padding:7px;border:1px solid #c8cdd2;text-align:left;vertical-align:top}pre{padding:12px;background:#f3f4f5;white-space:pre-wrap;overflow-wrap:anywhere}code{font-family:Consolas,monospace}.diagram{margin:18px 0}.diagram svg{max-width:100%;height:auto}li{margin:5px 0}@media print{@page{size:A4;margin:14mm}body{font-size:11pt;max-width:none;margin:0;padding:0}h1{font-size:20pt}h2{font-size:16pt;break-after:avoid-page}h3{font-size:13pt;break-after:avoid-page}table{font-size:9pt}tr,pre,.diagram{break-inside:avoid-page}.diagram svg{max-height:210mm}a{color:#006999}p{orphans:3;widows:3}}`;
  const tableStyle='.table-scroll{overflow-x:auto;max-width:100%}td,th{overflow-wrap:anywhere}table{min-width:580px}body{overflow-wrap:anywhere}@media print{.table-scroll{overflow:visible}table{min-width:0}}';
  const article=marked(transformed).replaceAll('<table>','<div class="table-scroll" role="region" aria-label="對照表" tabindex="0"><table>').replaceAll('</table>','</table></div>');
  const html='<!doctype html><html lang="zh-Hant"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>RH850 F1KM-S1 I2C Boot/App Guide</title><style>'+style+tableStyle+'</style></head><body><main>'+article+'</main></body></html>';
  await writeFile(join(root,'docs/PROJECT_GUIDE.html'),html);
  const pdfBase='https://github.com/released/'+root.split(/[\\/]/).pop()+'/blob/main/docs/';
  await page.setContent(html.replace('<head>','<head><base href="'+pdfBase+'">'),{waitUntil:'load'});
  await page.evaluate(()=>document.fonts.ready);
  await page.pdf({path:join(root,'docs/PROJECT_GUIDE.pdf'),format:'A4',preferCSSPageSize:true,printBackground:true,displayHeaderFooter:false});
  await page.setViewport({width:1366,height:900});
  await page.screenshot({path:join(work,'guide-wide.png'),fullPage:true});
  await page.setViewport({width:390,height:844});
  await page.screenshot({path:join(work,'guide-narrow.png'),fullPage:true});
  const report=await page.evaluate(()=>({svg:document.querySelectorAll('svg').length,overflow:document.documentElement.scrollWidth>innerWidth,brokenImages:[...document.images].filter(x=>!x.complete||!x.naturalWidth).length}));
  assert.equal(report.svg,2);assert.equal(report.brokenImages,0);assert.equal(report.overflow,false);
  await writeFile(join(root,'docs/internal/guide_render.json'),JSON.stringify({diagrams:count,...report,hardware:'NOT RUN'},null,2));
  console.log('PASS embedded offline HTML/PDF; two rendered Mermaid diagrams.');
} finally {await browser.close();}
