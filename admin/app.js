(() => {
  const $ = id => document.getElementById(id);
  const cfg = window.ARTHIQ_ADMIN || {};
  if (!cfg.url || !cfg.anonKey || cfg.url.includes('YOUR-') || cfg.anonKey.includes('YOUR-')) {
    $('setup').classList.remove('hide');
    return;
  }
  const sb = window.supabase.createClient(cfg.url, cfg.anonKey);
  const root = document.documentElement;
  const MAX_APK = 50 * 1024 * 1024; // Supabase free plan limit per file

  // ---- theme ----------------------------------------------------------------------------
  const setTheme = (t, keep) => {
    root.setAttribute('data-theme', t);
    $('theme').textContent = t === 'light' ? '🌙' : '☀';
    if (keep) { try { localStorage.setItem('arthiqTheme', t); } catch (e) {} }
  };
  setTheme(root.getAttribute('data-theme') === 'light' ? 'light' : 'dark', false);
  $('theme').onclick = () => setTheme(root.getAttribute('data-theme') === 'light' ? 'dark' : 'light', true);

  // ---- helpers --------------------------------------------------------------------------
  let page = 0, rows = [], events = [], release = null, sortKey = 'last_seen', sortDir = -1;
  const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const pad = n => String(n).padStart(2, '0');
  const day = d => { const x = new Date(d); return x.getFullYear() + '-' + pad(x.getMonth() + 1) + '-' + pad(x.getDate()); };
  const ago = d => {
    const m = (Date.now() - new Date(d)) / 6e4;
    return m < 1 ? 'just now' : m < 60 ? Math.round(m) + ' min ago' : m < 1440 ? Math.round(m / 60) + ' h ago' : Math.round(m / 1440) + ' d ago';
  };
  const cmpVer = (a, b) => {
    const p = v => String(v || '').split('+')[0].split('.').map(x => parseInt(x, 10) || 0);
    const x = p(a), y = p(b);
    for (let i = 0; i < 3; i++) { const d = (x[i] || 0) - (y[i] || 0); if (d) return d; }
    return 0;
  };
  const sha256 = async file => {
    const buf = await file.arrayBuffer();
    const h = await crypto.subtle.digest('SHA-256', buf);
    return [...new Uint8Array(h)].map(b => b.toString(16).padStart(2, '0')).join('');
  };
  const mb = n => (n / 1048576).toFixed(1) + ' MB';

  // ---- sign in --------------------------------------------------------------------------
  async function show() {
    const { data: { session } } = await sb.auth.getSession();
    $('login').classList.toggle('hide', !!session);
    $('app').classList.toggle('hide', !session);
    if (session) { $('who').textContent = session.user.email; load(); }
  }
  $('go').onclick = async () => {
    $('err').textContent = '';
    const { error } = await sb.auth.signInWithPassword({ email: $('email').value.trim(), password: $('pass').value });
    if (error) $('err').textContent = error.message; else show();
  };
  $('pass').onkeydown = e => { if (e.key === 'Enter') $('go').click(); };
  $('out').onclick = async () => { await sb.auth.signOut(); show(); };
  $('refresh').onclick = () => load();
  $('q').oninput = $('f').onchange = () => { page = 0; renderTable(); };
  $('psize').value = window.innerWidth < 720 ? '10' : '25';
  $('psize').onchange = () => { page = 0; renderTable(); };
  $('prev').onclick = () => { page--; renderTable(); };
  $('next').onclick = () => { page++; renderTable(); };

  // ---- load -----------------------------------------------------------------------------
  async function pageAll(table, build) {
    let all = [], from = 0;
    for (;;) {
      const { data, error } = await build(sb.from(table).select('*')).range(from, from + 999);
      if (error) return { error };
      all = all.concat(data);
      if (data.length < 1000) break;
      from += 1000;
    }
    return { data: all };
  }

  async function load() {
    const inst = await pageAll('installs', q => q.order('last_seen', { ascending: false }));
    if (inst.error) {
      const e = inst.error;
      $('banner').textContent = 'Could not load installs: ' + e.message + (e.code ? ' [' + e.code + ']' : '') +
        '. Run the latest schema.sql in Supabase and check that this email is in the admins table.';
      $('banner').classList.remove('hide');
      rows = []; events = []; render();
      return;
    }
    rows = inst.data;
    const since = new Date(Date.now() - 120 * 864e5).toISOString();
    const ev = await pageAll('install_events', q => q.gte('at', since).order('at', { ascending: false }));
    events = ev.error ? [] : ev.data;
    $('banner').classList.add('hide');
    await loadRelease();
    render();
  }

  // ---- publish update -------------------------------------------------------------------
  async function loadRelease() {
    const { data, error } = await sb.rpc('latest_release');
    if (error) {
      release = null;
      $('live').innerHTML = '<dt>Status</dt><dd>Update publishing is not set up yet: run the latest schema.sql in Supabase.</dd>';
      return;
    }
    release = data && data.version ? data : null;
    $('live').innerHTML = release
      ? `<dt>Live now</dt><dd><b>${esc(release.version)}</b> · published ${esc(ago(release.updated_at))}</dd>` +
        `<dt>Notes</dt><dd>${esc(release.notes) || '<span class="muted">none</span>'}</dd>` +
        `<dt>64-bit file</dt><dd><a href="${esc(release.url)}" rel="noopener noreferrer" style="color:var(--green)">${esc(release.url.split('/').pop())}</a></dd>` +
        (release.url32 ? `<dt>32-bit file</dt><dd>${esc(release.url32.split('/').pop())}</dd>` : '')
      : '<dt>Live now</dt><dd>Nothing published yet.</dd>';
  }

  $('rSave').onclick = async () => {
    const msg = t => { $('rMsg').textContent = t; };
    const ver = $('rVer').value.trim();
    const f64 = $('rApk').files[0], f32 = $('rApk32').files[0];
    if (!/^\d+\.\d+\.\d+$/.test(ver)) return msg('Version must look like 1.0.1');
    if (!f64) return msg('Choose the arm64 APK first.');
    for (const f of [f64, f32]) {
      if (!f) continue;
      if (!/\.apk$/i.test(f.name)) return msg(f.name + ' is not an .apk file.');
      if (f.size > MAX_APK) return msg(f.name + ' is ' + mb(f.size) + '; the limit is 50 MB.');
      if (f.size < 1048576) return msg(f.name + ' is too small to be the app.');
    }
    if (release && cmpVer(ver, release.version) <= 0 &&
        !confirm(`${ver} is not higher than the live version ${release.version}. Phones on ${release.version} will not be offered it. Publish anyway?`)) return;
    $('rSave').disabled = true;
    try {
      const up = async (file, abi) => {
        msg(`Checking ${abi} file…`);
        const hash = await sha256(file);
        msg(`Uploading ${abi} file (${mb(file.size)})…`);
        const path = `arthiq-${ver}-${abi}.apk`;
        const { error } = await sb.storage.from('releases').upload(path, file, {
          contentType: 'application/vnd.android.package-archive', upsert: true, cacheControl: '300',
        });
        if (error) throw new Error('Upload failed: ' + error.message);
        const { data } = sb.storage.from('releases').getPublicUrl(path);
        return { url: data.publicUrl, hash };
      };
      const a = await up(f64, 'arm64-v8a');
      const b = f32 ? await up(f32, 'armeabi-v7a') : { url: '', hash: '' };
      msg('Publishing…');
      const { error } = await sb.rpc('set_release', {
        p_version: ver, p_notes: $('rNotes').value.trim(),
        p_url: a.url, p_sha256: a.hash, p_url32: b.url, p_sha256_32: b.hash,
      });
      if (error) throw new Error(error.message);
      await loadRelease();
      msg(`Published ${ver}. People see it when they tap Check for updates.`);
      $('rApk').value = ''; $('rApk32').value = '';
    } catch (e) {
      msg(String(e.message || e));
    } finally {
      $('rSave').disabled = false;
    }
  };

  // ---- charts ---------------------------------------------------------------------------
  function tally(list, key, top = 8) {
    const m = new Map();
    list.forEach(r => { const k = key(r); if (k) m.set(k, (m.get(k) || 0) + 1); });
    return [...m.entries()].sort((a, b) => b[1] - a[1]).slice(0, top);
  }
  function bars(el, entries) {
    const max = Math.max(1, ...entries.map(e => e[1]));
    el.innerHTML = entries.length ? entries.map(([k, v]) =>
      `<div class="row"><span title="${esc(k)}" style="overflow:hidden;text-overflow:ellipsis;white-space:nowrap">${esc(k)}</span><div class="track"><div class="fill" style="width:${v / max * 100}%"></div></div><b>${v}</b></div>`).join('')
      : '<span class="muted">No data yet</span>';
  }
  function spark(el, kind) {
    const now = Date.now(), D = 864e5, counts = {};
    events.filter(e => e.event === kind).forEach(e => { const k = day(e.at); counts[k] = (counts[k] || 0) + 1; });
    const days = [...Array(30)].map((_, i) => day(now - (29 - i) * D));
    const max = Math.max(1, ...days.map(d => counts[d] || 0));
    el.innerHTML = days.map(d => `<i style="height:${(counts[d] || 0) / max * 100}%" data-t="${d}: ${counts[d] || 0}"></i>`).join('');
  }

  // ---- routes ---------------------------------------------------------------------------
  function route() {
    const inst = location.hash === '#installs';
    $('viewHome').classList.toggle('hide', inst);
    $('viewInstalls').classList.toggle('hide', !inst);
    window.scrollTo(0, 0);
  }
  window.addEventListener('hashchange', route);
  $('more').onclick = () => { location.hash = 'installs'; };
  $('back').onclick = () => { location.hash = ''; };

  function renderRecent() {
    const byId = new Map(rows.map(r => [r.device_id, r]));
    const top = events.slice(0, 5);
    $('recent').innerHTML = top.length ? top.map(e => {
      const r = byId.get(e.device_id) || {};
      const nm = r.full_name || 'Unnamed';
      const where = [r.city, r.country].filter(Boolean).join(', ');
      return `<div class="rc"><div class="av">${esc(nm[0].toUpperCase())}</div><div style="min-width:0"><div class="t">${esc(nm)}${r.age ? ', ' + esc(r.age) : ''}</div>` +
        `<div class="s">${esc([r.device_model, r.os_version && 'Android ' + r.os_version, where].filter(Boolean).join(' · ') || 'No details')}</div></div>` +
        `<div class="r">${esc(ago(e.at))}<br><span class="pill ${e.event === 'install' ? 'yes' : 'gold'}">${e.event === 'install' ? 'Installed' : 'Updated'} ${esc(e.version || '')}</span></div></div>`;
    }).join('') : '<span class="muted">Nothing yet</span>';
    $('more').classList.toggle('hide', rows.length <= 5);
    $('more').textContent = `Show all ${rows.length} installs →`;
  }

  function render() {
    const now = Date.now(), D = 864e5;
    const total = rows.length;
    const inst = (days) => events.filter(e => e.event === 'install' && now - new Date(e.at) < days * D).length;
    const upd = (days) => events.filter(e => e.event === 'update' && now - new Date(e.at) < days * D).length;
    // "latest" = the published release, or else the highest version anyone reported
    let latest = release ? release.version : '';
    rows.forEach(r => { if (!latest || cmpVer(r.app_version, latest) > 0) latest = r.app_version || latest; });
    const onLatest = latest ? rows.filter(r => cmpVer(r.app_version, latest) === 0).length : 0;
    const countries = new Set(rows.map(r => r.country).filter(Boolean)).size;
    $('stats').innerHTML = [
      [total, 'Total installs'], [inst(1), 'New installs, 24 h'], [inst(7), 'New installs, 7 days'], [inst(30), 'New installs, 30 days'],
      [upd(1), 'Updates, 24 h'], [upd(7), 'Updates, 7 days'],
      [total ? Math.round(onLatest / total * 100) + '%' : '0%', latest ? 'On version ' + latest : 'On latest version'], [countries, 'Countries'],
    ].map(([n, l]) => `<div class="card stat"><b>${typeof n === 'number' ? n.toLocaleString() : esc(n)}</b><span>${esc(l)}</span></div>`).join('');

    spark($('sparkInstall'), 'install');
    spark($('sparkUpdate'), 'update');
    bars($('vers'), tally(rows, r => r.app_version));
    bars($('oses'), tally(rows, r => r.os_version && 'Android ' + r.os_version));
    bars($('models'), tally(rows, r => r.device_model));
    bars($('places'), tally(rows, r => [r.city, r.country].filter(Boolean).join(', ')));
    bars($('countries'), tally(rows, r => r.country));
    const band = a => a == null ? null : a < 18 ? 'Under 18' : a < 25 ? '18-24' : a < 35 ? '25-34' : a < 45 ? '35-44' : a < 60 ? '45-59' : '60+';
    bars($('ages'), tally(rows, r => band(r.age), 6));
    renderRecent();
    renderTable();
  }

  // ---- table ----------------------------------------------------------------------------
  const COLS = [['full_name', 'Name'], ['age', 'Age'], ['city', 'City'], ['country', 'Country'], ['device_model', 'Phone'], ['os_version', 'Android'],
    ['first_version', 'Installed on'], ['app_version', 'Version now'], ['updates', 'Updates'], ['first_seen', 'Installed'], ['last_seen', 'Last report']];

  function renderTable() {
    const q = $('q').value.trim().toLowerCase(), f = $('f').value;
    const list = rows.filter(r => (f === 'all' || (f === 'updated') === (r.updates > 0)) &&
      (!q || [r.full_name, r.city, r.region, r.country, r.device_model, r.os_version].join(' ').toLowerCase().includes(q)));
    const size = Number($('psize').value) || 25, pages = Math.max(1, Math.ceil(list.length / size));
    page = Math.min(Math.max(page, 0), pages - 1);
    list.sort((a, b) => ((a[sortKey] ?? '') > (b[sortKey] ?? '') ? 1 : -1) * sortDir);
    const cell = (r, k) => k === 'first_seen' ? new Date(r[k]).toLocaleDateString() : k === 'last_seen' ? ago(r[k])
      : (esc(r[k]) || (k === 'full_name' ? '<span class="muted">Unnamed</span>' : '<span class="muted">-</span>'));
    $('tbl').innerHTML = `<thead><tr>${COLS.map(([k, l]) => `<th data-k="${k}">${l}${sortKey === k ? (sortDir > 0 ? ' ▲' : ' ▼') : ''}</th>`).join('')}</tr></thead>` +
      `<tbody>${list.slice(page * size, page * size + size).map(r => `<tr>${COLS.map(([k, l]) => `<td data-l="${l}">${cell(r, k)}</td>`).join('')}</tr>`).join('')}</tbody>`;
    $('tbl').querySelectorAll('th').forEach(th => th.onclick = () => { const k = th.dataset.k; sortDir = sortKey === k ? -sortDir : -1; sortKey = k; page = 0; renderTable(); });
    const from = list.length ? page * size + 1 : 0, to = Math.min(list.length, page * size + size);
    $('count').textContent = `Showing ${from}-${to} of ${list.length}` + (list.length !== rows.length ? ` (${rows.length} total)` : '') + ' installs';
    $('pinfo').textContent = `Page ${page + 1} of ${pages}`;
    $('prev').disabled = page <= 0; $('next').disabled = page >= pages - 1;
    $('prev').parentElement.classList.toggle('hide', list.length <= 10 && rows.length <= 10);
  }

  $('csv').onclick = () => {
    const keys = ['device_id', 'full_name', 'age', 'city', 'region', 'country', 'device_model', 'os_version', 'first_version', 'app_version', 'updates', 'first_seen', 'last_seen'];
    // a cell starting with = + - @ would run as a formula in Excel; the leading ' keeps it text
    const q = v => { let s = String(v ?? ''); if (/^[=+\-@\t\r]/.test(s)) s = "'" + s; return '"' + s.replace(/"/g, '""') + '"'; };
    const csv = [keys.join(','), ...rows.map(r => keys.map(k => q(r[k])).join(','))].join('\n');
    const a = document.createElement('a');
    a.href = URL.createObjectURL(new Blob([csv], { type: 'text/csv' }));
    a.download = 'arthiq-installs-' + day(Date.now()) + '.csv';
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 4000);
  };

  sb.auth.onAuthStateChange(() => show());
  route();
  show();
})();
