'use strict';
const $ = (id) => document.getElementById(id);
const toggle = document.querySelector('.nav-toggle');
if (toggle) toggle.addEventListener('click', () => {
  const open = $('nav').classList.toggle('open');
  toggle.setAttribute('aria-expanded', String(open));
});
const search = $('search'), filter = $('filter');
if (search && filter) {
  const rows = Array.from(document.querySelectorAll('#directory-table tbody tr'));
  const apply = () => {
    const q = search.value.trim().toLocaleLowerCase('id');
    let n = 0;
    rows.forEach(row => {
      const visible = (!filter.value || row.dataset.filter === filter.value) && row.textContent.toLocaleLowerCase('id').includes(q);
      row.hidden = !visible;
      if (visible) n++;
    });
    $('row-count').textContent = n;
    $('empty-results').hidden = n !== 0;
  };
  search.addEventListener('input', apply);
  filter.addEventListener('change', apply);
}
async function checkStatus(path, id) {
  const node = $(id);
  if (!node) return;
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 7000);
  try {
    const res = await fetch(path, {cache: 'no-store', signal: controller.signal});
    const data = await res.json();
    node.textContent = res.ok && data.status === 'ok' ? 'Berjalan' : data.status === 'not_configured' ? 'Belum dikonfigurasi' : 'Tidak tersedia';
  } catch { node.textContent = 'Tidak dapat diperiksa'; }
  finally { clearTimeout(timer); }
}
checkStatus('/health', 'app-status');
checkStatus('/health/db', 'db-status');
const load = $('load-materials');
if (load) {
  let current = '/materi/';
  let entries = [];
  const root = '/materi/';
  const status = $('material-status');
  const browser = $('material-browser');
  const list = $('material-list');
  function safeURL(href, base) {
    try {
      const url = new URL(href, base);
      if (url.origin !== location.origin || !url.pathname.startsWith(root) || url.search || url.hash || /%2f|%5c/i.test(url.pathname)) return null;
      // Prevent listing outside the intended directory; reject encoded traversal.
      const decoded = decodeURIComponent(url.pathname);
      if (!decoded.startsWith(root) || decoded.split('/').some(s => s === '..' || s === '.') || decoded.includes('\\')) return null;
      return url;
    } catch { return null; }
  }
  function makeIcon(name) {
    const svg = document.createElementNS('http://www.w3.org/2000/svg','svg');
    svg.setAttribute('class','icon'); svg.setAttribute('viewBox','0 0 24 24'); svg.setAttribute('fill','none'); svg.setAttribute('stroke','currentColor'); svg.setAttribute('stroke-width','1.8'); svg.setAttribute('aria-hidden','true');
    const use = document.createElementNS('http://www.w3.org/2000/svg','use'); use.setAttribute('href','/static/icons.svg#'+name); svg.append(use); return svg;
  }
  function render() {
    list.replaceChildren();
    const q = $('material-search').value.trim().toLocaleLowerCase('id');
    const filtered = entries.filter(e => e.label.toLocaleLowerCase('id').includes(q));
    for (const entry of filtered) {
      const element = document.createElement(entry.folder ? 'button' : 'a');
      element.className = 'material-entry';
      if (entry.folder) { element.type='button'; element.addEventListener('click', () => read(entry.url)); }
      else { element.href=entry.url; element.target='_blank'; element.rel='noopener'; }
      const label=document.createElement('span'); label.textContent=entry.label;
      const type=document.createElement('span'); type.className='entry-type'; type.textContent=entry.folder?'Folder →':'Buka berkas ↗';
      element.append(makeIcon(entry.folder?'folder':'file'),label,type); list.append(element);
    }
    if (!filtered.length) { const p=document.createElement('p');p.className='notice';p.textContent=entries.length?'Tidak ada hasil pencarian.':'Folder ini kosong.';list.append(p); }
  }
  async function read(path) {
    const target=safeURL(path,location.origin);
    if (!target || !target.pathname.endsWith('/')) return;
    load.disabled=true; $('material-back').disabled=true; browser.hidden=true;
    status.textContent='Memuat daftar dari NFS…';
    const controller=new AbortController(), timer=setTimeout(()=>controller.abort(),8000);
    try {
      const res=await fetch(target.pathname,{cache:'no-store',signal:controller.signal,redirect:'error'});
      if (!res.ok) throw new Error(String(res.status));
      const doc=new DOMParser().parseFromString(await res.text(),'text/html');
      // Nginx autoindex HTML contains a <pre> with relative links.
      const pre=doc.querySelector('pre');
      if (!pre) throw new Error('format');
      const found=new Map();
      for (const a of pre.querySelectorAll('a[href]')) {
        const href=a.getAttribute('href');
        if (href==='../' || href==='./' || !href) continue;
        const url=safeURL(href,target.href);
        if (!url || !url.pathname.startsWith(target.pathname) || url.pathname===target.pathname) continue;
        const rest=url.pathname.slice(target.pathname.length).replace(/\/$/,'');
        if (!rest || rest.includes('/')) continue;
        found.set(url.pathname,{url:url.pathname,label:decodeURIComponent(rest),folder:url.pathname.endsWith('/')});
      }
      current=target.pathname; entries=[...found.values()].sort((a,b)=>Number(b.folder)-Number(a.folder)||a.label.localeCompare(b.label,'id'));
      $('material-path').textContent=decodeURIComponent(current); $('material-search').value=''; $('material-back').hidden=current===root; browser.hidden=false;
      status.textContent=`${entries.length} item tersedia pada folder ini.`; render();
    } catch(e) {
      status.textContent=e.message==='403'?'Akses ditolak. Gunakan jaringan internal yang diizinkan.': 'Daftar materi belum dapat dimuat. Periksa jaringan, server NFS, dan izin akses; coba kembali.';
      entries=[];
    } finally {clearTimeout(timer);load.disabled=false;$('material-back').disabled=false;}
  }
  load.addEventListener('click',()=>read(root));
  $('material-back').addEventListener('click',()=>read(current.replace(/[^/]+\/$/,'')));
  $('material-search').addEventListener('input',render);
}

// Close the account disclosure on outside click or Escape; retain keyboard access.
const profileMenu = $('profile-menu');
if (profileMenu) {
  const trigger = profileMenu.querySelector('summary');
  document.addEventListener('click', (event) => {
    if (profileMenu.open && !profileMenu.contains(event.target)) profileMenu.open = false;
  });
  document.addEventListener('keydown', (event) => {
    if (event.key === 'Escape' && profileMenu.open) {
      event.preventDefault();
      profileMenu.open = false;
      trigger.focus();
    }
  });
}
